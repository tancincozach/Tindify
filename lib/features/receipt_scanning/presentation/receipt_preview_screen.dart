import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/widgets/brand.dart';
import '../data/receipt_draft_store.dart';
import 'receipt_scan_routes.dart';

class ReceiptPreviewScreen extends ConsumerStatefulWidget {
  const ReceiptPreviewScreen({super.key, required this.draftId});
  final String draftId;

  @override
  ConsumerState<ReceiptPreviewScreen> createState() =>
      _ReceiptPreviewScreenState();
}

class _ReceiptPreviewScreenState extends ConsumerState<ReceiptPreviewScreen> {
  late final Stream<ReceiptDraft?> _draftStream;

  @override
  void initState() {
    super.initState();
    _draftStream = ref
        .read(receiptDraftStoreProvider)
        .watchDraft(widget.draftId);
  }

  /// Discards this photo and tells the capture screen to take another.
  Future<void> _retake(ReceiptDraftStore store) async {
    await store.abandonDraft(widget.draftId);
    if (mounted) context.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = ref.read(receiptDraftStoreProvider);
    final imageStore = ref.read(receiptImageStoreProvider);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.receiptPreviewTitle)),
      body: StreamBuilder<ReceiptDraft?>(
        stream: _draftStream,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final draft = snapshot.data;
          final file = imageStore.fileFor(draft?.imagePath);
          if (draft == null || file == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(Spacing.md),
                child: Text(l.receiptImageMissing, textAlign: TextAlign.center),
              ),
            );
          }
          return Column(
            children: [
              Expanded(
                child: InteractiveViewer(
                  maxScale: 4,
                  child: Center(
                    child: Image.file(
                      file,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Padding(
                        padding: const EdgeInsets.all(Spacing.md),
                        child: Text(
                          l.receiptImageLoadFailed,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(Spacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _retake(store),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: Text(l.retake),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => context.push(
                            ReceiptScanRoutes.processing(widget.draftId),
                          ),
                          icon: const Icon(Icons.check),
                          label: Text(l.continueLabel),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
