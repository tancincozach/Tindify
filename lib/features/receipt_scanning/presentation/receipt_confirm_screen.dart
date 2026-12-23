import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/brand.dart';
import '../data/receipt_draft_store.dart';
import '../../purchases/domain/purchase_draft.dart';
import '../data/receipt_purchase_importer.dart';
import '../domain/receipt_draft_state.dart';
import '../domain/receipt_review.dart';
import 'receipt_review_widgets.dart';
import 'receipt_scan_routes.dart';

/// Today's date in the store's time zone, `YYYY-MM-DD`.
String manilaTodayIso(DateTime nowUtc) {
  final wall = toManilaWall(nowUtc);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${wall.year}-${two(wall.month)}-${two(wall.day)}';
}

/// A localized reason for a failed confirmation, or null when the app has
/// no specific reason to give (the generic failure notice is shown alone).
/// Exception messages are English log text and are never shown directly.
String? confirmFailureText(AppLocalizations l, AppException error) {
  return switch (error) {
    PurchaseLineException(
      :final problem,
      :final lineNumber,
      :final productName,
    ) =>
      switch (problem) {
        PurchaseLineProblem.noProduct => l.blockNoProduct(lineNumber),
        PurchaseLineProblem.productNotFound => l.confirmErrorProductMissing(
          lineNumber,
        ),
        PurchaseLineProblem.productArchived => l.confirmErrorProductArchived(
          lineNumber,
          productName ?? '',
        ),
        PurchaseLineProblem.unitMismatch => l.confirmErrorUnit(
          lineNumber,
          productName ?? '',
        ),
        PurchaseLineProblem.noBaseUnit => l.confirmErrorNoBaseUnit(
          productName ?? '',
        ),
      },
    ReceiptImportException(:final problem) => switch (problem) {
      ReceiptImportProblem.scanClosed => l.receiptScanClosed,
      ReceiptImportProblem.notRead => l.confirmErrorNotRead,
      ReceiptImportProblem.blocked => l.confirmBlockingTitle,
    },
    _ => null,
  };
}

/// Confirmation: what will be recorded, every warning, and the one action
/// that changes inventory. Disabled while blocking issues exist and while a
/// submission is in flight; idempotent by scan session id regardless.
class ReceiptConfirmScreen extends ConsumerStatefulWidget {
  const ReceiptConfirmScreen({super.key, required this.draftId});
  final String draftId;

  @override
  ConsumerState<ReceiptConfirmScreen> createState() =>
      _ReceiptConfirmScreenState();
}

class _ReceiptConfirmScreenState extends ConsumerState<ReceiptConfirmScreen> {
  late final Stream<ReceiptDraft?> _draftStream;
  bool _submitting = false;
  bool _failed = false;

  /// Why the last attempt failed, when the app knows (e.g. an archived
  /// product). Shown in the failure notice rather than a snackbar, which
  /// would cover the button the owner needs to retry.
  String? _failureReason;

  String? _duplicateKey;
  Future<List<String>>? _duplicates;

  @override
  void initState() {
    super.initState();
    _draftStream = ref
        .read(receiptDraftStoreProvider)
        .watchDraft(widget.draftId);
  }

  /// Re-runs the duplicate lookup only when the fields it uses change.
  Future<List<String>> _duplicatesFor(ReceiptDraftState state) {
    final key = [
      state.supplierName.value,
      state.receiptNumber.value,
      state.receiptDate.value,
      state.totalCentavos.value,
    ].join('|');
    if (key != _duplicateKey || _duplicates == null) {
      _duplicateKey = key;
      _duplicates = ref
          .read(receiptPurchaseImporterProvider)
          .findPossibleDuplicates(state, excludeScanSessionId: widget.draftId);
    }
    return _duplicates!;
  }

  Future<void> _confirm() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _failed = false;
      _failureReason = null;
    });
    try {
      final result = await ref
          .read(receiptPurchaseImporterProvider)
          .confirm(widget.draftId);
      if (!mounted) return;
      // Replace the whole scan flow with the saved purchase, so Back can
      // never return to this screen and submit again.
      replaceReceiptFlowWith(
        context,
        ReceiptScanRoutes.purchase(
          result.purchaseId,
          alreadySaved: result.alreadyConfirmed,
        ),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _failed = true;
        _failureReason = confirmFailureText(AppLocalizations.of(context), e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.confirmPurchaseTitle)),
      body: StreamBuilder<ReceiptDraft?>(
        stream: _draftStream,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final draft = snapshot.data;
          ReceiptDraftState? state;
          try {
            state = ReceiptDraftStore.decodeState(draft);
          } on FormatException {
            state = null;
          }
          if (draft == null || state == null || draft.status != 'draft') {
            // A finished scan cannot be submitted again from here.
            return EmptyState(
              icon: Icons.receipt_long_outlined,
              message: l.receiptScanClosed,
            );
          }
          return _buildBody(context, state);
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context, ReceiptDraftState state) {
    final l = AppLocalizations.of(context);
    final totals = computeTotals(state);
    final blocking = blockingIssues(state);
    final today = manilaTodayIso(ref.read(clockProvider).now());
    return FutureBuilder<List<String>>(
      future: _duplicatesFor(state),
      builder: (context, snapshot) {
        final warnings = reviewWarnings(
          state,
          today: today,
          duplicatePurchaseNumbers: snapshot.data ?? const [],
        );
        final checking = snapshot.connectionState != ConnectionState.done;
        final canConfirm = blocking.isEmpty && !_submitting && !checking;
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(Spacing.md),
                children: [
                  AppCard(
                    child: Column(
                      children: [
                        _SummaryRow(
                          label: l.confirmLines,
                          value: '${totals.itemLineCount}',
                        ),
                        // Required by the spec's confirmation screen.
                        _SummaryRow(
                          label: l.confirmStockUnits,
                          value: '${totals.stockUnits}',
                        ),
                        _SummaryRow(
                          label: l.confirmExistingProducts,
                          value: '${totals.matchedProductCount}',
                        ),
                        _SummaryRow(
                          label: l.confirmNewProducts,
                          value: '${totals.newProductCount}',
                        ),
                        _SummaryRow(
                          label: l.confirmSkippedLines,
                          value: '${totals.skippedLineCount}',
                        ),
                        const Divider(),
                        _SummaryRow(
                          label: l.receiptPurchaseAmount,
                          value: formatCentavos(totals.purchaseCentavos),
                          emphasize: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                  if (blocking.isNotEmpty) ...[
                    BlockingIssuesCard(
                      issues: blocking,
                      onOpenLine: (n) {
                        if (n < 1 || n > state.lines.length) return;
                        context.push(
                          ReceiptScanRoutes.line(
                            widget.draftId,
                            state.lines[n - 1].id,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: Spacing.md),
                  ],
                  if (warnings.isEmpty)
                    NoticeCard(
                      tone: StatusTone.success,
                      messages: [l.confirmNoWarnings],
                    )
                  else
                    NoticeCard(
                      tone: StatusTone.warning,
                      title: l.confirmWarningsTitle,
                      messages: [
                        for (final warning in warnings)
                          reviewWarningText(l, warning),
                      ],
                    ),
                  if (_failed) ...[
                    const SizedBox(height: Spacing.md),
                    NoticeCard(
                      tone: StatusTone.danger,
                      title: l.confirmFailed,
                      messages: [?_failureReason],
                    ),
                  ],
                ],
              ),
            ),
            SafeArea(
              minimum: const EdgeInsets.fromLTRB(
                Spacing.md,
                Spacing.xs,
                Spacing.md,
                Spacing.md,
              ),
              child: SizedBox(
                width: double.infinity,
                // A disabled button says why: still checking or saving.
                child: PrimaryButton(
                  label: _submitting
                      ? l.confirmSaving
                      : checking && blocking.isEmpty
                      ? l.confirmCheckingDuplicates
                      : l.confirmPurchaseAction,
                  onPressed: canConfirm ? _confirm : null,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = emphasize
        ? theme.textTheme.titleMedium
        : theme.textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// The saved purchase shown after confirmation. Reached by purchase id; it
/// replaces the scan flow, so Back leaves the feature instead of resubmitting.
class ReceiptPurchaseSavedScreen extends ConsumerStatefulWidget {
  const ReceiptPurchaseSavedScreen({
    super.key,
    required this.purchaseId,
    this.alreadySaved = false,
  });

  final String purchaseId;
  final bool alreadySaved;

  @override
  ConsumerState<ReceiptPurchaseSavedScreen> createState() =>
      _ReceiptPurchaseSavedScreenState();
}

class _ReceiptPurchaseSavedScreenState
    extends ConsumerState<ReceiptPurchaseSavedScreen> {
  late final Future<PurchaseSummary?> _summary = ref
      .read(receiptPurchaseImporterProvider)
      .loadSummary(widget.purchaseId);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.purchaseSavedTitle)),
      body: FutureBuilder<PurchaseSummary?>(
        future: _summary,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final summary = snapshot.data;
          if (summary == null) {
            return EmptyState(
              icon: Icons.receipt_long_outlined,
              message: l.receiptScanClosed,
            );
          }
          final purchase = summary.purchase;
          return ListView(
            padding: const EdgeInsets.all(Spacing.md),
            children: [
              NoticeCard(
                tone: StatusTone.success,
                title: l.purchaseSavedNumber(purchase.purchaseNo),
                messages: [if (widget.alreadySaved) l.purchaseAlreadySaved],
              ),
              const SizedBox(height: Spacing.md),
              AppCard(
                child: Column(
                  children: [
                    if (purchase.supplierName != null)
                      _SummaryRow(
                        label: l.receiptSupplierName,
                        value: purchase.supplierName!,
                      ),
                    if (purchase.referenceNo != null)
                      _SummaryRow(
                        label: l.receiptNumberLabel,
                        value: purchase.referenceNo!,
                      ),
                    if (purchase.receiptDate != null)
                      _SummaryRow(
                        label: l.receiptDateLabel,
                        value: formatReceiptDate(context, purchase.receiptDate),
                      ),
                    _SummaryRow(
                      label: l.receiptComputedTotal,
                      value: formatCentavos(purchase.totalCostCentavos),
                      emphasize: true,
                    ),
                  ],
                ),
              ),
              SectionHeader(l.purchaseSavedLines),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final line in summary.lines)
                      _savedLineTile(context, l, theme, line),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.xs,
          Spacing.md,
          Spacing.md,
        ),
        child: PrimaryButton(
          label: l.receiptDone,
          onPressed: () => leaveReceiptFlow(context),
        ),
      ),
    );
  }

  Widget _savedLineTile(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
    PurchaseSummaryLine line,
  ) {
    final description = line.item.description ?? '';
    final title = line.productName ?? description;
    // The receipt's wording is repeated only when it differs from the name.
    final detail = [
      line.item.skipped
          ? l.lineStatusSkipped
          : l.purchaseSavedLineAdded(line.item.baseQty),
      if (description.isNotEmpty && description != title) description,
    ].join(' · ');
    return ListTile(
      leading: Icon(
        line.item.skipped
            ? Icons.remove_circle_outline
            : Icons.inventory_2_outlined,
        color: TindifyColors.textSecondary,
      ),
      title: Text(title),
      subtitle: Text(detail),
      trailing: Text(
        formatCentavos(line.item.totalCostCentavos ?? 0),
        style: theme.textTheme.bodyLarge,
      ),
    );
  }
}
