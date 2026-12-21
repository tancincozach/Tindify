import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/receipt_capture_services.dart';
import 'receipt_review_widgets.dart';
import 'receipt_scan_routes.dart';

class ReceiptCaptureScreen extends ConsumerStatefulWidget {
  const ReceiptCaptureScreen({super.key});

  @override
  ConsumerState<ReceiptCaptureScreen> createState() =>
      _ReceiptCaptureScreenState();
}

class _ReceiptCaptureScreenState extends ConsumerState<ReceiptCaptureScreen> {
  bool _busy = false;
  String? _error;
  bool _permissionDenied = false;
  bool _recoveryChecked = false;
  late final Stream<List<ReceiptDraft>> _draftsStream;

  @override
  void initState() {
    super.initState();
    _draftsStream = ref.read(receiptDraftStoreProvider).watchUnfinishedDrafts();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recoverLostCapture());
  }

  Future<void> _recoverLostCapture() async {
    if (_recoveryChecked) return;
    _recoveryChecked = true;
    final l = AppLocalizations.of(context);
    try {
      final lostPath = await ref
          .read(receiptImagePickerProvider)
          .retrieveLostImage();
      final draftStore = ref.read(receiptDraftStoreProvider);
      String? recovered;
      String? recoveredPath;
      if (lostPath != null) {
        // Android killed the app while the camera was open: attach the
        // capture to the draft that was created before launching it.
        final existing = await draftStore.latestUnstartedDraft();
        recovered = existing?.id ?? await draftStore.createDraft();
        recoveredPath = await ref
            .read(receiptImageStoreProvider)
            .saveWorkingImage(
              draftId: recovered,
              sourcePath: lostPath,
              deleteSource: true,
            );
        await draftStore.setImagePath(recovered, recoveredPath);
      }
      await _cleanUp();
      if (recovered == null || recoveredPath == null || !mounted) return;
      await _cropAndPreview(recovered, recoveredPath);
    } catch (_) {
      if (mounted) setState(() => _error = l.receiptCaptureFailed);
    }
  }

  /// Drops scans that never received a photo and deletes image files no
  /// open scan or purchase uses (left behind if the app was killed).
  Future<void> _cleanUp() async {
    final draftStore = ref.read(receiptDraftStoreProvider);
    try {
      await draftStore.abandonDraftsWithoutImage();
      await draftStore.sweepOrphanImages();
    } catch (_) {
      // Housekeeping only; never block a new scan on it.
    }
  }

  Future<void> _capture(ReceiptImageSource source) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
      _permissionDenied = false;
    });
    String? draftId;
    try {
      if (source == ReceiptImageSource.camera) {
        final permission = ref.read(receiptCameraPermissionProvider);
        final granted =
            await permission.hasPermission() ||
            await permission.requestPermission();
        if (!granted) {
          if (mounted) {
            setState(() {
              _busy = false;
              _permissionDenied = true;
            });
          }
          return;
        }
      }
      final draftStore = ref.read(receiptDraftStoreProvider);
      final imageStore = ref.read(receiptImageStoreProvider);
      draftId = await draftStore.createDraft();
      final sourcePath = await ref
          .read(receiptImagePickerProvider)
          .pickReceiptImage(source);
      if (sourcePath == null) {
        await draftStore.abandonDraft(draftId);
        if (mounted) setState(() => _busy = false);
        return;
      }
      // The picker returns a temporary copy the app owns: move it so only
      // one working copy exists.
      final relativePath = await imageStore.saveWorkingImage(
        draftId: draftId,
        sourcePath: sourcePath,
        deleteSource: true,
      );
      await draftStore.setImagePath(draftId, relativePath);
      if (!mounted) return;
      await _cropAndPreview(draftId, relativePath);
    } catch (_) {
      if (draftId != null) {
        try {
          await ref.read(receiptDraftStoreProvider).abandonDraft(draftId);
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _error = source == ReceiptImageSource.camera
              ? l.cameraUnavailable
              : l.receiptCaptureFailed;
        });
      }
    }
  }

  Future<void> _cropAndPreview(String draftId, String relativePath) async {
    final l = AppLocalizations.of(context);
    try {
      final imageStore = ref.read(receiptImageStoreProvider);
      final croppedPath = await ref
          .read(receiptImageCropperProvider)
          .cropAndRotate(imageStore.absolutePath(relativePath));
      if (!mounted) return;
      if (croppedPath == null) {
        // User cancelled the cropper: keep the draft/image recoverable later.
        setState(() => _busy = false);
        return;
      }
      // The cropped file replaces the working copy (moved, not duplicated).
      final finalRelative = await imageStore.saveWorkingImage(
        draftId: draftId,
        sourcePath: croppedPath,
        deleteSource: true,
      );
      await ref
          .read(receiptDraftStoreProvider)
          .setImagePath(draftId, finalRelative);
      if (!mounted) return;
      setState(() => _busy = false);
      await context.push(ReceiptScanRoutes.preview(draftId));
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = l.cropReceiptFailed;
        });
      }
    }
  }

  /// Resumes a scan at the step it reached: review once parsed, processing
  /// once read, otherwise the photo preview.
  Future<void> _resume(ReceiptDraft draft) async {
    if (draft.draftStateJson != null) {
      await context.push(ReceiptScanRoutes.review(draft.id));
      return;
    }
    final imageStore = ref.read(receiptImageStoreProvider);
    if (!imageStore.exists(draft.imagePath)) {
      if (mounted) {
        showErrorSnack(
          context,
          ValidationException(AppLocalizations.of(context).receiptImageMissing),
        );
      }
      return;
    }
    await context.push(
      draft.rawOcrJson != null
          ? ReceiptScanRoutes.processing(draft.id)
          : ReceiptScanRoutes.preview(draft.id),
    );
  }

  Future<void> _discard(ReceiptDraft draft) async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.discardScanConfirmTitle,
      message: l.discardScanConfirmMessage,
    );
    if (!ok) return;
    await ref.read(receiptDraftStoreProvider).abandonDraft(draft.id);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tips = [
      (Icons.layers_outlined, l.receiptTipFlat),
      (Icons.wb_sunny_outlined, l.receiptTipLight),
      (Icons.crop_free, l.receiptTipFrame),
      (Icons.zoom_in, l.receiptTipFill),
    ];
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.scanReceipt)),
      body: ListView(
        padding: const EdgeInsets.all(Spacing.md),
        children: [
          SectionHeader(l.receiptTipsTitle),
          AppCard(
            child: Column(
              children: [
                for (final (i, tip) in tips.indexed) ...[
                  if (i > 0) const SizedBox(height: Spacing.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(tip.$1, color: TindifyColors.tealDark, size: 22),
                      const SizedBox(width: Spacing.sm),
                      Expanded(child: Text(tip.$2)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Spacing.md),
          FilledButton.icon(
            onPressed: _busy ? null : () => _capture(ReceiptImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(l.takeReceiptPhoto),
          ),
          const SizedBox(height: Spacing.sm),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _capture(ReceiptImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(l.chooseReceiptPhoto),
          ),
          if (_busy) ...[
            const SizedBox(height: Spacing.md),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_permissionDenied) ...[
            const SizedBox(height: Spacing.sm),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NoticeRow(
                    tone: StatusTone.danger,
                    text: l.cameraPermissionNeeded,
                  ),
                  const SizedBox(height: Spacing.sm),
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.xs,
                    children: [
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _capture(ReceiptImageSource.camera),
                        child: Text(l.retry),
                      ),
                      OutlinedButton(
                        onPressed: () => ref
                            .read(receiptCameraPermissionProvider)
                            .openAppSettings(),
                        child: Text(l.openSettings),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: Spacing.sm),
            NoticeCard(tone: StatusTone.danger, messages: [_error!]),
          ],
          const SizedBox(height: Spacing.lg),
          StreamBuilder<List<ReceiptDraft>>(
            stream: _draftsStream,
            builder: (context, snapshot) {
              final drafts = snapshot.data ?? [];
              if (drafts.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(l.unfinishedScans),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final draft in drafts)
                          ListTile(
                            title: Text(formatDraftLabel(draft)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _resume(draft),
                                  child: Text(l.resumeScan),
                                ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _discard(draft),
                                  child: Text(l.discard),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

String formatDraftLabel(ReceiptDraft draft) {
  final dt = draft.updatedAt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
}
