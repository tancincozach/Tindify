import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/receipt_draft_store.dart';
import '../domain/ocr_result.dart';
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
  final _blockersKey = GlobalKey();

  /// The owner's choice of list; null shows the lines that need a look
  /// while there are any, and every line once there are none.
  _LineFilter? _filter;
  bool _dumping = false;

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

  /// Confirms every suggested product in one go. Undo puts back exactly the
  /// lines this changed, unless the owner has picked another product since.
  Future<void> _acceptSuggestions(List<DraftLine> lines) async {
    final l = AppLocalizations.of(context);
    final ids = {for (final line in lines) line.id: line.productId};
    final store = _store;
    final draftId = widget.draftId;
    await _edit(
      (s) => s.copyWith(
        lines: [
          for (final line in s.lines)
            ids.containsKey(line.id) &&
                    !line.productConfirmed &&
                    line.productId != null
                ? line.withChosenProduct(
                    productId: line.productId!,
                    productName: line.productName ?? '',
                  )
                : line,
        ],
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l.receiptSuggestionsAccepted(ids.length)),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () => store.updateState(
            draftId,
            (s) => s.copyWith(
              lines: [
                for (final line in s.lines)
                  ids.containsKey(line.id) &&
                          line.productConfirmed &&
                          line.newProduct == null &&
                          line.productId == ids[line.id]
                      ? line.copyWith(productConfirmed: false)
                      : line,
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openLine(ReceiptDraftState state, int lineNumber) {
    final index = lineNumber - 1;
    if (index < 0 || index >= state.lines.length) return;
    context.push(ReceiptScanRoutes.line(widget.draftId, state.lines[index].id));
  }

  void _revealBlockers() {
    final target = _blockersKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  /// Debug builds only: saves the raw OCR output as a parser test fixture.
  Future<void> _saveDump(String rawOcrJson) async {
    final l = AppLocalizations.of(context);
    if (_dumping) return;
    setState(() => _dumping = true);
    try {
      final path = await ref
          .read(receiptOcrDumpServiceProvider)
          .saveDump(
            OcrResult.fromJsonString(rawOcrJson),
            draftId: widget.draftId,
          );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.ocrDumpSaved(path))));
      }
    } catch (_) {
      if (mounted) {
        showErrorSnack(context, ValidationException(l.ocrDumpFailed));
      }
    } finally {
      if (mounted) setState(() => _dumping = false);
    }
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
    final blockedLines = {
      for (final issue in blocking)
        if (issue.lineNumber != null) issue.lineNumber!,
    };
    final numbered = [
      for (final (index, line) in state.lines.indexed) (index + 1, line),
    ];
    bool needsLook((int, DraftLine) entry) {
      final status = lineStatus(entry.$2);
      return blockedLines.contains(entry.$1) ||
          status == LineStatus.needsReview ||
          status == LineStatus.unmatched;
    }

    final attention = numbered.where(needsLook).toList();
    final filter =
        _filter ??
        (attention.isEmpty ? _LineFilter.all : _LineFilter.attention);
    final shown = filter == _LineFilter.attention ? attention : numbered;
    final suggestions = [
      for (final line in state.lines)
        if (!line.skipped &&
            !line.productConfirmed &&
            line.productId != null &&
            line.newProduct == null)
          line,
    ];
    final rawOcr = draft.rawOcrJson;
    return Scaffold(
      appBar: BrandAppBar(
        title: Text(l.receiptReviewTitle),
        actions: [
          if (kDebugMode && rawOcr != null)
            IconButton(
              tooltip: l.saveOcrDump,
              onPressed: _dumping ? null : () => _saveDump(rawOcr),
              icon: const Icon(Icons.bug_report_outlined),
            ),
        ],
      ),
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
          if (blocking.isNotEmpty) ...[
            const SizedBox(height: Spacing.md),
            BlockingIssuesCard(
              key: _blockersKey,
              issues: blocking,
              onOpenLine: (n) => _openLine(state, n),
            ),
          ],
          const SizedBox(height: Spacing.md),
          SectionHeader('${l.receiptItemsTitle} · ${state.lines.length}'),
          if (attention.isNotEmpty || _filter == _LineFilter.attention) ...[
            SegmentedButton<_LineFilter>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: _LineFilter.attention,
                  label: Text(l.receiptFilterAttention(attention.length)),
                ),
                ButtonSegment(
                  value: _LineFilter.all,
                  label: Text(l.receiptFilterAll(state.lines.length)),
                ),
              ],
              selected: {filter},
              onSelectionChanged: (value) =>
                  setState(() => _filter = value.single),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          if (suggestions.length > 1) ...[
            OutlinedButton.icon(
              onPressed: () => _acceptSuggestions(suggestions),
              icon: const Icon(Icons.done_all),
              label: Text(l.receiptAcceptSuggestions(suggestions.length)),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          if (state.lines.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Spacing.md),
              child: Text(l.receiptNoLines),
            )
          else if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Spacing.md),
              child: NoticeRow(
                tone: StatusTone.success,
                text: l.receiptAllChecked,
              ),
            ),
          for (final (number, line) in shown) ...[
            _LineCard(
              key: ValueKey(line.id),
              number: number,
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
        // While something blocks saving, the button leads to the list of
        // what to fix instead of a Confirm screen that cannot confirm.
        child: PrimaryButton(
          label: blocking.isEmpty
              ? l.receiptReviewAndConfirm
              : l.receiptFixToContinue(blocking.length),
          onPressed: blocking.isEmpty
              ? () => context.push(ReceiptScanRoutes.confirm(widget.draftId))
              : _revealBlockers,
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

enum _LineFilter { attention, all }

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

  Future<void> _editSupplier(BuildContext context) async {
    final choice = await showModalBottomSheet<_SupplierChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SupplierSheet(
        suppliers: suppliers,
        initial: state.supplierName.value ?? '',
      ),
    );
    if (choice == null) return;
    // The saved supplier's name is stored with its id, so the two always
    // describe the same supplier; a typed name drops the link.
    await onEdit(
      (s) => s.copyWith(
        supplierId: () => choice.id,
        supplierName: ReceiptValue.entered(choice.name),
      ),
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
                      badge: state.supplierId == null
                          ? null
                          : StatusBadge(
                              label: l.receiptSupplierSavedBadge,
                              tone: StatusTone.info,
                              showIcon: false,
                            ),
                      onTap: () => _editSupplier(context),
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
                      display: formatReceiptDate(
                        context,
                        state.receiptDate.value,
                      ),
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
        ],
      ),
    );
  }
}

/// The owner's supplier: a saved supplier (linked by id) or a typed name.
class _SupplierChoice {
  const _SupplierChoice({this.id, this.name});
  final String? id;
  final String? name;
}

/// One place to set the supplier: type a name, or pick a saved supplier
/// from the matches below the field.
class _SupplierSheet extends StatefulWidget {
  const _SupplierSheet({required this.suppliers, required this.initial});
  final Stream<List<Supplier>> suppliers;
  final String initial;

  @override
  State<_SupplierSheet> createState() => _SupplierSheetState();
}

class _SupplierSheetState extends State<_SupplierSheet> {
  late final _query = TextEditingController(text: widget.initial);

  /// Saved suppliers are filtered by what the owner types, not by the name
  /// the field opened with (that may be an OCR spelling of the same shop).
  bool _typed = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _useTyped(List<Supplier> saved) {
    final typed = _query.text.trim();
    // A typed name that is exactly a saved supplier links to it.
    final same = saved
        .where((s) => s.name.trim().toLowerCase() == typed.toLowerCase())
        .firstOrNull;
    Navigator.pop(
      context,
      same == null
          ? _SupplierChoice(name: typed.isEmpty ? null : typed)
          : _SupplierChoice(id: same.id, name: same.name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: StreamBuilder<List<Supplier>>(
          stream: widget.suppliers,
          builder: (context, snapshot) {
            final saved = snapshot.data ?? const <Supplier>[];
            final typed = _query.text.trim();
            final needle = _typed ? typed.toLowerCase() : '';
            final matches = [
              for (final s in saved)
                if (needle.isEmpty || s.name.toLowerCase().contains(needle)) s,
            ];
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.7,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
                    child: TextField(
                      controller: _query,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: l.receiptSupplierName,
                        hintText: l.receiptSupplierHint,
                      ),
                      onChanged: (_) => setState(() => _typed = true),
                      onSubmitted: (_) => _useTyped(saved),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.md,
                      Spacing.sm,
                      Spacing.md,
                      0,
                    ),
                    child: FilledButton(
                      onPressed: () => _useTyped(saved),
                      child: Text(
                        typed.isEmpty
                            ? l.receiptSupplierLeaveBlank
                            : l.receiptSupplierUseTyped(typed),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (matches.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.md,
                        Spacing.md,
                        Spacing.md,
                        Spacing.xxs,
                      ),
                      child: Text(
                        l.receiptSupplierSavedList,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: TindifyColors.textSecondary,
                        ),
                      ),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final s in matches)
                            ListTile(
                              leading: const Icon(Icons.storefront_outlined),
                              title: Text(s.name),
                              onTap: () => Navigator.pop(
                                context,
                                _SupplierChoice(id: s.id, name: s.name),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: Spacing.sm),
                ],
              ),
            );
          },
        ),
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
                  // The chip takes all the room the menu leaves, so its
                  // label is not cut short by an empty spacer.
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: LineStatusChip(
                        status: status,
                        onTap: onShowReasons,
                      ),
                    ),
                  ),
                  _LineMenu(line: line, number: number, onAction: onAction),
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
                    // Quantity on the left, the line's money on the right;
                    // unit price and cost per unit live in the line editor.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: line.skipped
                              ? const SizedBox.shrink()
                              : Text(
                                  l.lineStock(
                                    qty?.toString() ?? '?',
                                    line.packSize,
                                    stock?.toString() ?? '?',
                                  ),
                                  style: secondary,
                                ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        Text(
                          total == null
                              ? l.receiptValueMissing
                              : formatCentavos(total),
                          style: theme.textTheme.titleSmall,
                        ),
                      ],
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
  const _LineMenu({
    required this.line,
    required this.number,
    required this.onAction,
  });
  final DraftLine line;
  final int number;
  final ValueChanged<_LineAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopupMenuButton<_LineAction>(
      tooltip: l.lineActions(number),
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
    // Only the totals checks; dates and duplicates are not this card's job.
    final mismatches = [
      for (final warning in reviewWarnings(state, today: ''))
        if (warning.kind == WarningKind.subtotalMismatch ||
            warning.kind == WarningKind.totalMismatch)
          warning,
    ];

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
          for (final warning in mismatches)
            NoticeRow(
              tone: StatusTone.warning,
              text: reviewWarningText(l, warning),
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
    this.badge,
  });

  final String label;
  final ReceiptValue<Object> value;
  final String? display;
  final VoidCallback onTap;

  /// Shown after the value, e.g. "Saved" for a linked supplier.
  final Widget? badge;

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
                            Tooltip(
                              message: l.reasonDerivedValue,
                              triggerMode: TooltipTriggerMode.tap,
                              child: StatusBadge(
                                label: l.receiptValueComputed,
                                tone: StatusTone.neutral,
                                showIcon: false,
                              ),
                            ),
                          ],
                          if (badge != null) ...[
                            const SizedBox(width: Spacing.xs),
                            badge!,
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
