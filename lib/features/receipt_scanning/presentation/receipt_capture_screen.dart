import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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
import '../data/receipt_draft_store.dart';
import '../domain/receipt_review.dart';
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

  /// Where the last photo came from, so Retake goes back to the same place.
  ReceiptImageSource _lastSource = ReceiptImageSource.camera;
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
    _lastSource = source;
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
      await _openPreview(draftId);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = l.cropReceiptFailed;
        });
      }
    }
  }

  /// Opens the photo preview. Retake there discards the scan and comes back
  /// here to take the next photo straight away.
  Future<void> _openPreview(String draftId) async {
    final retake = await context.push<bool>(ReceiptScanRoutes.preview(draftId));
    if (retake == true && mounted) await _capture(_lastSource);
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
    if (draft.rawOcrJson != null) {
      await context.push(ReceiptScanRoutes.processing(draft.id));
    } else {
      await _openPreview(draft.id);
    }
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
                          _DraftTile(
                            draft: draft,
                            enabled: !_busy,
                            onResume: () => _resume(draft),
                            onDiscard: () => _discard(draft),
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

/// An unfinished scan, named by what the owner will recognise: the supplier
/// and amount once read, the photo always. Tap to resume; the bin discards
/// (after asking), kept apart from the tap target.
class _DraftTile extends ConsumerWidget {
  const _DraftTile({
    required this.draft,
    required this.enabled,
    required this.onResume,
    required this.onDiscard,
  });

  final ReceiptDraft draft;
  final bool enabled;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final file = ref.read(receiptImageStoreProvider).fileFor(draft.imagePath);
    String title = l.receiptDraftNotRead;
    String? summary;
    try {
      final state = ReceiptDraftStore.decodeState(draft);
      if (state != null) {
        final supplier = state.supplierName.value?.trim() ?? '';
        title = supplier.isEmpty ? l.receiptDraftNoSupplier : supplier;
        summary = l.receiptDraftSummary(
          state.lines.length,
          formatCentavos(computeTotals(state).purchaseCentavos),
        );
      }
    } on FormatException {
      // Unreadable saved state: the tile still offers resume and discard.
    }
    final when = formatDraftLabel(context, draft);
    return ListTile(
      enabled: enabled,
      onTap: onResume,
      contentPadding: const EdgeInsets.only(
        left: Spacing.md,
        right: Spacing.xxs,
      ),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.input),
        child: file == null
            ? const SizedBox(
                width: 40,
                height: 48,
                child: Icon(Icons.receipt_long_outlined),
              )
            : Image.file(
                file,
                width: 40,
                height: 48,
                fit: BoxFit.cover,
                cacheWidth: 120,
                errorBuilder: (_, _, _) => const SizedBox(
                  width: 40,
                  height: 48,
                  child: Icon(Icons.receipt_long_outlined),
                ),
              ),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(summary == null ? when : '$summary · $when'),
      trailing: IconButton(
        tooltip: l.discard,
        onPressed: enabled ? onDiscard : null,
        icon: const Icon(Icons.delete_outline),
      ),
    );
  }
}

/// When the scan was last worked on, in the app's language, e.g.
/// "Dec 21, 2026 2:03 PM".
String formatDraftLabel(BuildContext context, ReceiptDraft draft) {
  final locale = Localizations.localeOf(context).toString();
  return DateFormat.yMMMd(locale).add_jm().format(draft.updatedAt.toLocal());
}
