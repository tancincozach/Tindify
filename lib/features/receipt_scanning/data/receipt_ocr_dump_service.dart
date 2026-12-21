import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/ocr_result.dart';

/// Debug-only OCR dump export to the app's external files directory.
class ReceiptOcrDumpService {
  ReceiptOcrDumpService(this.directoryProvider);

  final Future<Directory?> Function() directoryProvider;

  Future<String> saveDump(OcrResult result, {required String draftId}) async {
    final base = await directoryProvider();
    if (base == null) {
      throw StateError('External files directory is unavailable.');
    }
    final dir = Directory(p.join(base.path, 'ocr_dumps'));
    await dir.create(recursive: true);
    final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    final file = File(p.join(dir.path, 'ocr_${draftId}_$stamp.json'));
    await file.writeAsString(result.toJsonString(pretty: true), flush: true);
    return file.path;
  }
}
