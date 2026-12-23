import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/time/manila_time.dart';
import '../domain/ocr_result.dart';
import '../domain/receipt_review.dart';
import 'receipt_scan_routes.dart';

enum _ProcessingPhase { reading, matching, unreadable, failure }

class ReceiptProcessingScreen extends ConsumerStatefulWidget {
  const ReceiptProcessingScreen({super.key, required this.draftId});
  final String draftId;

  @override
  ConsumerState<ReceiptProcessingScreen> createState() =>
      _ReceiptProcessingScreenState();
}

class _ReceiptProcessingScreenState
    extends ConsumerState<ReceiptProcessingScreen> {
  _ProcessingPhase _phase = _ProcessingPhase.reading;
  OcrResult? _result;
  bool _preparing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// Resumes where the scan left off: an already-reviewed draft opens the
  /// review screen, saved OCR output is reused, otherwise OCR runs. A
  /// readable receipt goes straight on to the review; this screen only
  /// stays when there is something to say (unreadable or failed).
  Future<void> _start() async {
    if (mounted) setState(() => _phase = _ProcessingPhase.reading);
    try {
      final draft = await ref
          .read(receiptDraftStoreProvider)
          .getDraft(widget.draftId);
      if (!mounted) return;
      if (draft?.draftStateJson != null) {
        context.pushReplacement(ReceiptScanRoutes.review(widget.draftId));
        return;
      }
      final saved = draft?.rawOcrJson;
      if (saved != null) {
        await _onRead(OcrResult.fromJsonString(saved));
        return;
      }
    } catch (_) {
      // Unreadable saved state: fall through and read the photo again.
    }
    await _runOcr();
  }

  /// Parses the OCR result (background isolate), matches products and saves
  /// the first review state, then opens the review screen.
  Future<void> _reviewItems() async {
    final result = _result;
    if (result == null || _preparing) return;
    setState(() {
      _preparing = true;
      _phase = _ProcessingPhase.matching;
    });
    try {
      final now = toManilaWall(ref.read(clockProvider).now());
      final parsed = await ref.read(receiptParseRunnerProvider)(
        result,
        DateTime(now.year, now.month, now.day),
      );
      final matcher = await ref
          .read(productMatchingServiceProvider)
          .loadMatcher(supplierName: parsed.supplierName.value);
      final ids = ref.read(idGeneratorProvider);
      final state = buildInitialDraftState(
        parsed: parsed,
        matches: [
          for (final line in parsed.lines)
            matcher.match(description: line.description, code: line.code),
        ],
        newLineId: ids.next,
      );
      final store = ref.read(receiptDraftStoreProvider);
      final saved = await store.saveDraftState(
        widget.draftId,
        state.toJsonString(),
      );
      if (!mounted) return;
      if (!saved) {
        setState(() {
          _preparing = false;
          _phase = _ProcessingPhase.failure;
        });
        return;
      }
      context.pushReplacement(ReceiptScanRoutes.review(widget.draftId));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _preparing = false;
        _phase = _ProcessingPhase.failure;
      });
    }
  }

  Future<void> _onRead(OcrResult result) async {
    _result = result;
    if (OcrQuality.isUnreadable(result)) {
      if (mounted) setState(() => _phase = _ProcessingPhase.unreadable);
      return;
    }
    await _reviewItems();
  }

  Future<void> _runOcr() async {
    if (mounted) setState(() => _phase = _ProcessingPhase.reading);
    try {
      final draftStore = ref.read(receiptDraftStoreProvider);
      final imageStore = ref.read(receiptImageStoreProvider);
      final draft = await draftStore.getDraft(widget.draftId);
      final file = imageStore.fileFor(draft?.imagePath);
      if (file == null) {
        throw StateError('Receipt image is missing.');
      }
      final result = await ref
          .read(receiptOcrServiceProvider)
          .recognize(file.path);
      await draftStore.saveOcrJson(widget.draftId, result.toJsonString());
      if (!mounted) return;
      await _onRead(result);
    } catch (_) {
      if (!mounted) return;
      setState(() => _phase = _ProcessingPhase.failure);
    }
  }

  /// Abandons this scan (deleting its photo) and returns to the capture
  /// screen, keeping the screens beneath it in the back stack.
  Future<void> _retake() async {
    await ref.read(receiptDraftStoreProvider).abandonDraft(widget.draftId);
    if (mounted) popToReceiptCapture(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.receiptProcessingTitle)),
      body: Padding(
        padding: const EdgeInsets.all(Spacing.md),
        child: switch (_phase) {
          _ProcessingPhase.reading => _Progress(text: l.readingReceipt),
          _ProcessingPhase.matching => _Progress(
            text: l.receiptMatchingProducts,
          ),
          _ProcessingPhase.failure => _MessageState(
            icon: Icons.error_outline,
            title: l.receiptOcrFailedTitle,
            message: l.receiptOcrFailedMessage,
            actions: [
              FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.refresh),
                label: Text(l.retry),
              ),
              OutlinedButton.icon(
                onPressed: _retake,
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(l.retake),
              ),
            ],
          ),
          _ProcessingPhase.unreadable => _MessageState(
            icon: Icons.image_not_supported_outlined,
            title: l.receiptUnreadableTitle,
            message: l.receiptUnreadableMessage,
            actions: [
              FilledButton.icon(
                onPressed: _retake,
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(l.retake),
              ),
            ],
          ),
        },
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: Spacing.md),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.title,
    required this.message,
    required this.actions,
  });
  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          children: [
            Icon(icon, size: 56, color: TindifyColors.warningText),
            const SizedBox(height: Spacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: Spacing.lg),
            for (final action in actions) ...[
              action,
              const SizedBox(height: Spacing.sm),
            ],
          ],
        ),
      ),
    );
  }
}
