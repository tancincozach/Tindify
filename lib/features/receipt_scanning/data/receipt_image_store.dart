import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// Long edge, in pixels, of the one image kept per confirmed purchase.
const int purchaseImageMaxLongEdge = 2000;

/// JPEG quality of the image kept per confirmed purchase.
const int purchaseImageJpegQuality = 85;

/// Stores receipt images under the app's private directory. Database rows hold
/// paths relative to [rootDirectory], never absolute paths or image bytes.
///
/// Layout:
/// - `<draftId>/working.jpg` — the single working copy while a scan is open.
/// - `purchases/<draftId>.jpg` — the one copy kept after confirmation.
class ReceiptImageStore {
  ReceiptImageStore(this.rootDirectory);

  final Directory rootDirectory;

  static const _purchasesDir = 'purchases';

  String workingPathFor(String draftId) => '$draftId/working.jpg';

  String purchasePathFor(String draftId) => '$_purchasesDir/$draftId.jpg';

  String absolutePath(String relativePath) =>
      p.join(rootDirectory.path, relativePath);

  /// Makes [sourcePath] the draft's working image.
  ///
  /// The file is streamed, never read into memory. When [deleteSource] is
  /// true (temporary picker or cropper output that the app owns) the source
  /// is moved, or copied then deleted, so no second copy lingers.
  Future<String> saveWorkingImage({
    required String draftId,
    required String sourcePath,
    bool deleteSource = false,
  }) async {
    final relativePath = workingPathFor(draftId);
    final destination = File(absolutePath(relativePath));
    await destination.parent.create(recursive: true);
    final source = File(sourcePath);
    if (p.equals(source.absolute.path, destination.absolute.path)) {
      return relativePath;
    }
    if (!await source.exists()) {
      throw FileSystemException('Receipt image not found', sourcePath);
    }
    if (deleteSource) {
      try {
        await source.rename(destination.path);
        return relativePath;
      } on FileSystemException {
        // Different filesystems: fall back to copy + delete below.
      }
    }
    await source.copy(destination.path);
    if (deleteSource) {
      await _deleteQuietly(source);
    }
    return relativePath;
  }

  bool exists(String? relativePath) {
    if (relativePath == null || relativePath.isEmpty) return false;
    return File(absolutePath(relativePath)).existsSync();
  }

  File? fileFor(String? relativePath) {
    if (!exists(relativePath)) return null;
    return File(absolutePath(relativePath!));
  }

  /// Writes the single image kept for a confirmed purchase: JPEG, long edge
  /// at most [purchaseImageMaxLongEdge] px, quality [purchaseImageJpegQuality].
  /// Decoding and encoding run in a background isolate. Idempotent: the
  /// output path depends only on [draftId].
  Future<String> writePurchaseImage({
    required String draftId,
    required String workingRelativePath,
  }) async {
    final relativePath = purchasePathFor(draftId);
    final destination = absolutePath(relativePath);
    await File(destination).parent.create(recursive: true);
    await compute(
      _downscaleToJpeg,
      _DownscaleRequest(
        sourcePath: absolutePath(workingRelativePath),
        destinationPath: destination,
      ),
    );
    return relativePath;
  }

  /// Deletes every working file for a draft/scan session.
  Future<void> deleteDraftImages(String draftId) async {
    final dir = Directory(p.join(rootDirectory.path, draftId));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  /// Deletes a kept purchase image (used when a confirmation fails after the
  /// image was written, so no orphan is left behind).
  Future<void> deletePurchaseImage(String draftId) =>
      _deleteQuietly(File(absolutePath(purchasePathFor(draftId))));

  /// Removes working folders of drafts that are no longer open and purchase
  /// images that no purchase references. Returns how many entries it removed.
  Future<int> sweepOrphans({
    required Set<String> openDraftIds,
    required Set<String> referencedPurchaseImages,
  }) async {
    if (!await rootDirectory.exists()) return 0;
    var removed = 0;
    await for (final entity in rootDirectory.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (entity is Directory && name == _purchasesDir) {
        await for (final image in entity.list(followLinks: false)) {
          final relative = '$_purchasesDir/${p.basename(image.path)}';
          if (image is File && !referencedPurchaseImages.contains(relative)) {
            await _deleteQuietly(image);
            removed++;
          }
        }
      } else if (entity is Directory && !openDraftIds.contains(name)) {
        await entity.delete(recursive: true);
        removed++;
      }
    }
    return removed;
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Best effort: a leftover temp file must not fail the user's action.
    }
  }
}

class _DownscaleRequest {
  const _DownscaleRequest({
    required this.sourcePath,
    required this.destinationPath,
  });
  final String sourcePath;
  final String destinationPath;
}

/// Runs in a background isolate.
void _downscaleToJpeg(_DownscaleRequest request) {
  final bytes = File(request.sourcePath).readAsBytesSync();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Could not decode receipt image.');
  }
  var image = img.bakeOrientation(decoded);
  final longEdge = image.width > image.height ? image.width : image.height;
  if (longEdge > purchaseImageMaxLongEdge) {
    image = image.width >= image.height
        ? img.copyResize(
            image,
            width: purchaseImageMaxLongEdge,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            image,
            height: purchaseImageMaxLongEdge,
            interpolation: img.Interpolation.average,
          );
  }
  final encoded = img.encodeJpg(image, quality: purchaseImageJpegQuality);
  final tmp = File('${request.destinationPath}.tmp');
  tmp.writeAsBytesSync(encoded, flush: true);
  tmp.renameSync(request.destinationPath);
}
