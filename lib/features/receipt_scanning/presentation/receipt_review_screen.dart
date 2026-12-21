import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/receipt_draft_store.dart';
import '../domain/parsed_receipt.dart';
import '../domain/receipt_draft_state.dart';
import '../domain/receipt_review.dart';
import 'receipt_product_picker.dart';
import 'receipt_review_widgets.dart';
import 'receipt_scan_routes.dart';

/// Review screen: every field is editable and every edit is saved to the
/// draft in SQLite immediately. Loads by draft id only.
class ReceiptReviewScreen extends ConsumerStatefulWidget {
  const ReceiptReviewScreen({super.key, required this.draftId});
  final String draftId;

  @override
  ConsumerState<ReceiptReviewScreen> createState() =>
      _ReceiptReviewScreenState();
}

class _ReceiptReviewScreenState extends ConsumerState<ReceiptReviewScreen> {
  late final Stream<ReceiptDraft?> _draftStream;
  late final Stream<List<Supplier>> _suppliers;

  ReceiptDraftStore get _store => ref.read(receiptDraftStoreProvider);

  @override
  void initState() {
    super.initState();
    _draftStream = _store.watchDraft(widget.draftId);
    _suppliers = ref.read(inventoryServiceProvider).watchSuppliers();
  }

  Future<void> _edit(
    ReceiptDraftState Function(ReceiptDraftState state) change,
  ) async {
    try {
      await _store.updateState(widget.draftId, change);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  Future<void> _editLine(
    DraftLine line,
    DraftLine Function(DraftLine line) change,
  ) => _edit((state) {
    final current = state.lineById(line.id);
    return current == null ? state : state.replaceLine(change(current));
  });

  Future<void> _applyPick(DraftLine line, ProductPick? pick) async {
    if (pick == null) return;
    await _editLine(
      line,
      (current) => switch (pick) {
        ExistingProductPick(:final productId, :final name) =>
          current.withChosenProduct(productId: productId, productName: name),
        NewProductPick(:final input) => current.withNewProduct(input),
      },
    );
  }

  Future<void> _removeLine(ReceiptDraftState state, DraftLine line) async {
    final l = AppLocalizations.of(context);
    final index = state.lines.indexWhere((x) => x.id == line.id);
    // Captured now: the snackbar can outlive this screen (it is shown by the
    // app-wide messenger), and Undo must still work then.
    final store = _store;
    final draftId = widget.draftId;
    await _edit((s) => s.removeLine(line.id));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l.lineRemoved),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () => store.updateState(draftId, (s) {
            if (s.lineById(line.id) != null) return null;
            final lines = [...s.lines]
              ..insert(index.clamp(0, s.lines.length), line);
            return s.copyWith(lines: lines);
          }),
        ),
      ),
    );
  }

  Future<void> _discardUnreadable() async {
    await _store.abandonDraft(widget.draftId);
    if (mounted) popToReceiptCapture(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<ReceiptDraft?>(
      stream: _draftStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData &&
            snapshot.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: BrandAppBar(title: Text(l.receiptReviewTitle)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final draft = snapshot.data;
        ReceiptDraftState? state;
        var unreadable = false;
        try {
          state = ReceiptDraftStore.decodeState(draft);
        } on FormatException {
          unreadable = true;
        }
        if (draft == null || draft.status != 'draft' || state == null) {
          return Scaffold(
            appBar: BrandAppBar(title: Text(l.receiptReviewTitle)),
            body: EmptyState(
              icon: Icons.receipt_long_outlined,
              message: unreadable
                  ? l.receiptDraftUnreadable
                  : l.receiptScanClosed,
              action: unreadable
                  ? FilledButton(
                      onPressed: _discardUnreadable,
                      child: Text(l.discard),
                    )
                  : null,
            ),
          );
        }
        return _buildReview(context, draft, state);
      },
    );
  }

  Widget _buildReview(
    BuildContext context,
    ReceiptDraft draft,
    ReceiptDraftState state,
  ) {
    final l = AppLocalizations.of(context);
    final blocking = blockingIssues(state);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.receiptReviewTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.sm,
          Spacing.md,
          Spacing.xl,
        ),
        children: [
          _HeaderCard(
            state: state,
            imageFile: ref
                .read(receiptImageStoreProvider)
                .fileFor(draft.imagePath),
            suppliers: _suppliers,
            onEdit: _edit,
          ),
          const SizedBox(height: Spacing.md),
          SectionHeader('${l.receiptItemsTitle} · ${state.lines.length}'),
          if (state.lines.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Spacing.md),
              child: Text(l.receiptNoLines),
            ),
          for (final (index, line) in state.lines.indexed) ...[
            _LineCard(
              key: ValueKey(line.id),
              number: index + 1,
              line: line,
              onOpen: () =>
                  context.push(ReceiptScanRoutes.line(widget.draftId, line.id)),
              onShowReasons: () => _showReasons(state, line),
              onAction: (action) => _onLineAction(state, line, action),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          OutlinedButton.icon(
            onPressed: () => context.push(
              ReceiptScanRoutes.line(
                widget.draftId,
                ReceiptScanRoutes.newLineId,
              ),
            ),
            icon: const Icon(Icons.add),
            label: Text(l.receiptAddLine),
          ),
          const SizedBox(height: Spacing.md),
          _TotalsCard(state: state, onEdit: _edit),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.xs,
          Spacing.md,
          Spacing.md,
        ),
        child: PrimaryButton(
          label: blocking.isEmpty
              ? l.receiptReviewAndConfirm
              : '${l.receiptReviewAndConfirm} · ${blocking.length}',
          onPressed: () =>
              context.push(ReceiptScanRoutes.confirm(widget.draftId)),
        ),
      ),
    );
  }

  Future<void> _showReasons(ReceiptDraftState state, DraftLine line) {
    final l = AppLocalizations.of(context);
    final suggestion = !line.productConfirmed && line.productId != null;
    return showLineReasonsSheet(
      context,
      status: lineStatus(line),
      reasons: lineReasons(line),
      actions: [
        if (suggestion)
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _editLine(
                line,
                (c) => c.withChosenProduct(
                  productId: c.productId!,
                  productName: c.productName ?? '',
                ),
              );
            },
            icon: const Icon(Icons.check),
            label: Text(l.lineConfirmSuggestion),
          ),
        if (!line.skipped) ...[
          const SizedBox(height: Spacing.xs),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _onLineAction(state, line, _LineAction.chooseProduct);
            },
            icon: const Icon(Icons.inventory_2_outlined),
            label: Text(l.lineChooseProduct),
          ),
        ],
      ],
    );
  }

  Future<void> _onLineAction(
    ReceiptDraftState state,
    DraftLine line,
    _LineAction action,
  ) async {
    switch (action) {
      case _LineAction.edit:
        await context.push(ReceiptScanRoutes.line(widget.draftId, line.id));
      case _LineAction.chooseProduct:
        final pick = await pickProductForLine(
          context,
          ref,
          state: state,
          line: line,
        );
        await _applyPick(line, pick);
      case _LineAction.createProduct:
        final pick = await createProductForLine(context, ref, line: line);
        await _applyPick(line, pick);
      case _LineAction.toggleSkip:
        await _editLine(line, (c) => c.copyWith(skipped: !c.skipped));
      case _LineAction.remove:
        await _removeLine(state, line);
    }
  }
}

enum _LineAction { edit, chooseProduct, createProduct, toggleSkip, remove }

typedef _StateEdit = Future<void> Function(
  ReceiptDraftState Function(ReceiptDraftState),
);

/// Supplier, receipt number, date and photo.
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.state,
    required this.imageFile,
    required this.suppliers,
    required this.onEdit,
  });

  final ReceiptDraftState state;
  final File? imageFile;
  final Stream<List<Supplier>> suppliers;
  final _StateEdit onEdit;

  Future<void> _editText(
    BuildContext context,
    String title,
    ReceiptValue<String> current,
    ReceiptDraftState Function(ReceiptDraftState, ReceiptValue<String>) apply,
  ) async {
    final text = await promptReceiptText(
      context,
      title: title,
      initial: current.value,
    );
    if (text == null) return;
    await onEdit(
      (s) => apply(s, ReceiptValue.entered(text.isEmpty ? null : text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ReceiptValueRow(
                      label: l.receiptSupplierName,
                      value: state.supplierName,
                      display: state.supplierName.value,
                      onTap: () => _editText(
                        context,
                        l.receiptSupplierName,
                        state.supplierName,
                        // A typed name no longer matches a chosen saved
                        // supplier, so the link is dropped.
                        (s, v) =>
                            s.copyWith(supplierName: v, supplierId: () => null),
                      ),
                    ),
                    ReceiptValueRow(
                      label: l.receiptNumberLabel,
                      value: state.receiptNumber,
                      display: state.receiptNumber.value,
                      onTap: () => _editText(
                        context,
                        l.receiptNumberLabel,
                        state.receiptNumber,
                        (s, v) => s.copyWith(receiptNumber: v),
                      ),
                    ),
                    ReceiptValueRow(
                      label: l.receiptDateLabel,
                      value: state.receiptDate,
                      display: state.receiptDate.value,
                      onTap: () async {
                        final picked = await _pickDate(
                          context,
                          state.receiptDate.value,
                        );
                        if (picked == null) return;
                        await onEdit(
                          (s) => s.copyWith(
                            receiptDate: ReceiptValue.entered(picked),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (imageFile != null) ...[
                const SizedBox(width: Spacing.sm),
                _ReceiptThumbnail(file: imageFile!),
              ],
            ],
          ),
          StreamBuilder<List<Supplier>>(
            stream: suppliers,
            builder: (context, snapshot) {
              final list = snapshot.data ?? const <Supplier>[];
              if (list.isEmpty) return const SizedBox.shrink();
              final selected = list.any((s) => s.id == state.supplierId)
                  ? state.supplierId
                  : null;
              return Padding(
                padding: const EdgeInsets.only(top: Spacing.sm),
                child: DropdownButtonFormField<String?>(
                  // Rebuilt when the link changes elsewhere (e.g. cleared by
                  // typing a supplier name).
                  key: ValueKey(selected),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l.receiptSavedSupplier,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(l.receiptNoSavedSupplier),
                    ),
                    for (final s in list)
                      DropdownMenuItem(value: s.id, child: Text(s.name)),
                  ],
                  onChanged: (id) {
                    final supplier = list.where((s) => s.id == id).firstOrNull;
                    // The saved supplier's name is stored with its id, so
                    // the two always describe the same supplier.
                    onEdit(
                      (s) => s.copyWith(
                        supplierId: () => id,
                        supplierName: supplier == null
                            ? null
                            : ReceiptValue.entered(supplier.name),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ReceiptThumbnail extends StatelessWidget {
  const _ReceiptThumbnail({required this.file});
  final File file;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Semantics(
      button: true,
      label: '${l.receiptPhoto}. ${l.receiptTapToEnlarge}',
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.input),
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => Dialog.fullscreen(
            child: Scaffold(
              appBar: AppBar(
                title: Text(l.receiptPhoto),
                leading: IconButton(
                  tooltip: l.close,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
              body: InteractiveViewer(
                maxScale: 5,
                child: Center(child: Image.file(file, fit: BoxFit.contain)),
              ),
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.input),
          child: Image.file(
            file,
            width: 72,
            height: 96,
            fit: BoxFit.cover,
            // Decode a small thumbnail, not the full-resolution photo.
            cacheWidth: 216,
            errorBuilder: (_, _, _) => const SizedBox(width: 72, height: 96),
          ),
        ),
      ),
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({
    super.key,
    required this.number,
    required this.line,
    required this.onOpen,
    required this.onShowReasons,
    required this.onAction,
  });

  final int number;
  final DraftLine line;
  final VoidCallback onOpen;
  final VoidCallback onShowReasons;
  final ValueChanged<_LineAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final status = lineStatus(line);
    final qty = line.quantity.value;
    final stock = line.stockQuantity;
    final total = line.lineTotalCentavos.value;
    final unit = line.unitPriceCentavos.value;
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      color: TindifyColors.textSecondary,
    );
    final productText = !line.hasProduct
        ? l.lineNoProduct
        : line.newProduct != null
        ? l.lineNewProduct(line.newProduct!.name)
        : line.productConfirmed
        ? (line.productName ?? '')
        : l.lineSuggestedProduct(line.productName ?? '');
    final description = line.description.value ?? '';
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(Radii.card),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.md,
            Spacing.sm,
            Spacing.xxs,
            Spacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(l.lineNumber(number), style: secondary),
                  const SizedBox(width: Spacing.xs),
                  Flexible(
                    child: LineStatusChip(status: status, onTap: onShowReasons),
                  ),
                  const Spacer(),
                  _LineMenu(line: line, onAction: onAction),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: Spacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      description.isEmpty ? l.receiptValueMissing : description,
                      style: theme.textTheme.titleSmall,
                    ),
                    if (!line.skipped)
                      Padding(
                        padding: const EdgeInsets.only(top: Spacing.xxs),
                        child: Row(
                          children: [
                            Icon(
                              line.hasProduct
                                  ? Icons.inventory_2_outlined
                                  : Icons.help_outline,
                              size: 16,
                              color: TindifyColors.textSecondary,
                            ),
                            const SizedBox(width: Spacing.xxs),
                            Expanded(child: Text(productText)),
                          ],
                        ),
                      ),
                    const SizedBox(height: Spacing.xxs),
                    Wrap(
                      spacing: Spacing.md,
                      runSpacing: Spacing.xxs,
                      children: [
                        if (!line.skipped)
                          Text(
                            l.lineStock(
                              qty?.toString() ?? '?',
                              line.packSize,
                              stock?.toString() ?? '?',
                            ),
                            style: secondary,
                          ),
                        Text(
                          '${l.unitPrice}: ${unit == null ? l.receiptValueMissing : formatCentavos(unit)}',
                          style: secondary,
                        ),
                        if (!line.skipped &&
                            stock != null &&
                            stock > 0 &&
                            total != null)
                          Text(
                            l.lineCostPerUnit(
                              formatCentavos(
                                roundHalfAwayFromZero(total, stock),
                              ),
                            ),
                            style: secondary,
                          ),
                      ],
                    ),
                    const SizedBox(height: Spacing.xxs),
                    Text(
                      '${l.lineTotalLabel}: ${total == null ? l.receiptValueMissing : formatCentavos(total)}',
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LineMenu extends StatelessWidget {
  const _LineMenu({required this.line, required this.onAction});
  final DraftLine line;
  final ValueChanged<_LineAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopupMenuButton<_LineAction>(
      onSelected: onAction,
      itemBuilder: (context) => [
        PopupMenuItem(value: _LineAction.edit, child: Text(l.lineEdit)),
        if (!line.skipped) ...[
          PopupMenuItem(
            value: _LineAction.chooseProduct,
            child: Text(l.lineChooseProduct),
          ),
          PopupMenuItem(
            value: _LineAction.createProduct,
            child: Text(l.lineCreateProduct),
          ),
        ],
        PopupMenuItem(
          value: _LineAction.toggleSkip,
          child: Text(line.skipped ? l.lineUnskip : l.lineSkip),
        ),
        PopupMenuItem(value: _LineAction.remove, child: Text(l.lineRemove)),
      ],
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.state, required this.onEdit});

  final ReceiptDraftState state;
  final _StateEdit onEdit;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final totals = computeTotals(state);

    Widget money(
      String label,
      ReceiptValue<int> value,
      ReceiptDraftState Function(ReceiptDraftState, ReceiptValue<int>) apply,
    ) => ReceiptValueRow(
      label: label,
      value: value,
      display: value.value == null ? null : formatCentavos(value.value!),
      onTap: () async {
        final result = await promptReceiptMoney(
          context,
          title: label,
          initial: value.value,
        );
        if (result == null) return;
        await onEdit((s) => apply(s, ReceiptValue.entered(result.centavos)));
      },
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.receiptTotalsTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: Spacing.xs),
          money(
            l.receiptPrintedSubtotal,
            state.subtotalCentavos,
            (s, v) => s.copyWith(subtotalCentavos: v),
          ),
          money(
            l.receiptPrintedDiscount,
            state.discountCentavos,
            (s, v) => s.copyWith(discountCentavos: v),
          ),
          money(
            l.receiptPrintedTax,
            state.taxCentavos,
            (s, v) => s.copyWith(taxCentavos: v),
          ),
          money(
            l.receiptPrintedTotal,
            state.totalCentavos,
            (s, v) => s.copyWith(totalCentavos: v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: state.vatAddedOnTop,
            title: Text(l.receiptVatOnTop),
            subtitle: Text(l.receiptVatOnTopHint),
            onChanged: (v) => onEdit((s) => s.copyWith(vatAddedOnTop: v)),
          ),
          const Divider(),
          _TotalRow(
            label: l.receiptComputedTotal,
            value: formatCentavos(totals.linesCentavos),
          ),
          _TotalRow(
            label: l.receiptPurchaseAmount,
            value: formatCentavos(totals.purchaseCentavos),
            emphasize: true,
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });
  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final style = emphasize
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyLarge;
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

Future<String?> _pickDate(BuildContext context, String? current) async {
  final now = DateTime.now();
  final initial = DateTime.tryParse(current ?? '') ?? now;
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime(now.year + 1, 12, 31),
  );
  if (picked == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${picked.year}-${two(picked.month)}-${two(picked.day)}';
}

/// One labelled receipt value with its provenance; tap to edit.
class ReceiptValueRow extends StatelessWidget {
  const ReceiptValueRow({
    super.key,
    required this.label,
    required this.value,
    required this.display,
    required this.onTap,
  });

  final String label;
  final ReceiptValue<Object> value;
  final String? display;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final missing = display == null || display!.isEmpty;
    final attention =
        value.reasons.isNotEmpty && value.source != FieldSource.entered;
    return Semantics(
      button: true,
      label: l.receiptValueEdit(label),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: TindifyColors.textSecondary,
                        ),
                      ),
                      Row(
                        children: [
                          if (missing || attention) ...[
                            Icon(
                              StatusTone.warning.icon,
                              size: 16,
                              color: StatusTone.warning.foreground,
                            ),
                            const SizedBox(width: Spacing.xxs),
                          ],
                          Flexible(
                            child: Text(
                              missing ? l.receiptValueMissing : display!,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                          if (value.source == FieldSource.derived) ...[
                            const SizedBox(width: Spacing.xs),
                            StatusBadge(
                              label: l.receiptValueComputed,
                              tone: StatusTone.neutral,
                              showIcon: false,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: TindifyColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Prompts for text. Returns the trimmed text, or null when cancelled.
Future<String?> promptReceiptText(
  BuildContext context, {
  required String title,
  String? initial,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _TextValueDialog(title: title, initial: initial ?? ''),
  );
}

/// Prompts for a peso amount (parsed straight to centavos, never a double).
/// Returns null when cancelled; an empty entry clears the value.
Future<ClearedOrMoney?> promptReceiptMoney(
  BuildContext context, {
  required String title,
  int? initial,
}) async {
  final l = AppLocalizations.of(context);
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => _TextValueDialog(
      title: title,
      initial: initial == null ? '' : Money(initial).formatPlain(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (v) {
        if (v.trim().isEmpty) return null;
        try {
          return parsePeso(v).isNegative ? l.invalidAmount : null;
        } on FormatException {
          return l.invalidAmount;
        }
      },
    ),
  );
  if (text == null) return null;
  if (text.trim().isEmpty) return const ClearedOrMoney(null);
  return ClearedOrMoney(parsePeso(text).centavos);
}

/// A money prompt's answer: [centavos] is null when the owner cleared it.
class ClearedOrMoney {
  const ClearedOrMoney(this.centavos);
  final int? centavos;
}

class _TextValueDialog extends StatefulWidget {
  const _TextValueDialog({
    required this.title,
    required this.initial,
    this.keyboardType,
    this.validator,
  });

  final String title;
  final String initial;
  final TextInputType? keyboardType;
  final String? Function(String value)? validator;

  @override
  State<_TextValueDialog> createState() => _TextValueDialogState();
}

class _TextValueDialogState extends State<_TextValueDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final error = widget.validator?.call(_controller.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l.save)),
      ],
    );
  }
}
