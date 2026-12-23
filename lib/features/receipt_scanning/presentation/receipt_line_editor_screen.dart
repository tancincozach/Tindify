import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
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

/// Edits one receipt line, or adds one when [lineId] is
/// [ReceiptScanRoutes.newLineId]. Changes are saved to the draft on Save;
/// leaving with unsaved input asks first.
class ReceiptLineEditorScreen extends ConsumerStatefulWidget {
  const ReceiptLineEditorScreen({
    super.key,
    required this.draftId,
    required this.lineId,
  });

  final String draftId;
  final String lineId;

  @override
  ConsumerState<ReceiptLineEditorScreen> createState() =>
      _ReceiptLineEditorScreenState();
}

class _ReceiptLineEditorScreenState
    extends ConsumerState<ReceiptLineEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _quantity = TextEditingController();
  final _packSize = TextEditingController(text: '1');
  final _unitPrice = TextEditingController();
  final _lineTotal = TextEditingController();

  ReceiptDraftState? _state;
  DraftLine? _original;
  bool _loading = true;
  bool _closed = false;

  /// The draft is still open but the edited line was removed meanwhile.
  bool _lineGone = false;
  bool _dirty = false;
  bool _saving = false;

  /// Product chosen in this editor; null keeps the line's current product.
  ProductPick? _pick;

  late final String _newLineId = ref.read(idGeneratorProvider).next();

  bool get _isNew => widget.lineId == ReceiptScanRoutes.newLineId;

  @override
  void initState() {
    super.initState();
    _load();
    for (final c in [_quantity, _packSize, _unitPrice, _lineTotal]) {
      c.addListener(_onNumbersChanged);
    }
  }

  void _onNumbersChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final draft = await ref
        .read(receiptDraftStoreProvider)
        .getDraft(widget.draftId);
    ReceiptDraftState? state;
    try {
      state = ReceiptDraftStore.decodeState(draft);
    } on FormatException {
      state = null;
    }
    final line = _isNew ? null : state?.lineById(widget.lineId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _closed =
          draft == null ||
          draft.status != 'draft' ||
          state == null ||
          (!_isNew && line == null);
      _lineGone =
          draft?.status == 'draft' && state != null && !_isNew && line == null;
      _state = state;
      _original = line;
      if (line != null) {
        _description.text = line.description.value ?? '';
        _quantity.text = line.quantity.value?.toString() ?? '';
        _packSize.text = '${line.packSize}';
        _unitPrice.text = _plain(line.unitPriceCentavos.value);
        _lineTotal.text = _plain(line.lineTotalCentavos.value);
      }
    });
  }

  @override
  void dispose() {
    for (final c in [
      _description,
      _quantity,
      _packSize,
      _unitPrice,
      _lineTotal,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _plain(int? centavos) =>
      centavos == null ? '' : Money(centavos).formatPlain();

  /// Peso text straight to centavos (never a double); null when empty or
  /// invalid or negative.
  static int? _parseMoney(String text) {
    if (text.trim().isEmpty) return null;
    try {
      final money = parsePeso(text);
      return money.isNegative ? null : money.centavos;
    } on FormatException {
      return null;
    }
  }

  static int? _parseWhole(String text) {
    final value = int.tryParse(text.trim());
    return value != null && value > 0 ? value : null;
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  /// Sets a field from the arithmetic panel; the owner picked the value.
  void _useValue(TextEditingController controller, int centavos) {
    controller.text = Money(centavos).formatPlain();
    _markDirty();
  }

  void _setPick(ProductPick? pick) {
    if (pick == null || !mounted) return;
    setState(() {
      _pick = pick;
      _dirty = true;
    });
  }

  Future<void> _chooseProduct() async {
    final state = _state;
    if (state == null) return;
    _setPick(
      await pickProductForLine(context, ref, state: state, line: _buildLine()),
    );
  }

  void _useSuggestion() {
    final line = _buildLine();
    final id = line.productId;
    if (id == null) return;
    _setPick(ExistingProductPick(productId: id, name: line.productName ?? ''));
  }

  Future<void> _createProduct() async {
    _setPick(await createProductForLine(context, ref, line: _buildLine()));
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      revealFirstFormError(context);
      return;
    }
    setState(() => _saving = true);
    try {
      // Applied to the line as it is now in SQLite, so fields changed
      // elsewhere since this screen opened are kept; a line removed in the
      // meantime is reported instead of silently dropping the edit.
      final saved = await ref.read(receiptDraftStoreProvider).updateState(
        widget.draftId,
        (s) {
          if (_isNew) return s.addLine(_buildLine());
          final current = s.lineById(widget.lineId);
          return current == null
              ? null
              : s.replaceLine(_buildLine(current: current));
        },
      );
      if (!mounted) return;
      if (!saved) {
        final draft = await ref
            .read(receiptDraftStoreProvider)
            .getDraft(widget.draftId);
        if (!mounted) return;
        setState(() {
          _saving = false;
          _closed = true;
          _lineGone = draft?.status == 'draft';
        });
        return;
      }
      setState(() => _dirty = false);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showErrorSnack(context, e);
      }
    }
  }

  /// The line as currently typed. Only values the owner actually changed
  /// become "entered"; untouched values keep their read/derived provenance.
  ///
  /// [current] is the line as saved now (defaults to the snapshot taken when
  /// the screen opened); only fields the owner changed here are applied.
  DraftLine _buildLine({DraftLine? current}) {
    final original = _original;
    final base =
        current ??
        original ??
        DraftLine(
          id: _newLineId,
          description: const ReceiptValue.missing(),
          userAdded: true,
        );
    final description = _description.text.trim();
    final quantity = _parseWhole(_quantity.text);
    final unit = _parseMoney(_unitPrice.text);
    final total = _parseMoney(_lineTotal.text);
    final pack = _parseWhole(_packSize.text) ?? base.packSize;

    // A field the owner did not change here keeps the saved value (and its
    // read/derived provenance); a changed field becomes "entered".
    ReceiptValue<T> apply<T extends Object>(
      ReceiptValue<T>? before,
      ReceiptValue<T> saved,
      T? value,
    ) => before != null && before.value == value
        ? saved
        : ReceiptValue<T>.entered(value);

    final packChanged = original == null || original.packSize != pack;
    final changed =
        original == null ||
        original.description.value != description ||
        original.quantity.value != quantity ||
        original.unitPriceCentavos.value != unit ||
        original.lineTotalCentavos.value != total ||
        packChanged;
    var line = base.copyWith(
      description: apply(original?.description, base.description, description),
      quantity: apply(original?.quantity, base.quantity, quantity),
      unitPriceCentavos: apply(
        original?.unitPriceCentavos,
        base.unitPriceCentavos,
        unit,
      ),
      lineTotalCentavos: apply(
        original?.lineTotalCentavos,
        base.lineTotalCentavos,
        total,
      ),
      packSize: packChanged ? pack : base.packSize,
      packSizeFromAlias: packChanged ? false : base.packSizeFromAlias,
      userEdited: base.userEdited || changed,
    );
    switch (_pick) {
      case ExistingProductPick(:final productId, :final name):
        line = line.withChosenProduct(productId: productId, productName: name);
      case NewProductPick(:final input):
        line = line.withNewProduct(input);
      case null:
        break;
    }
    return line;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final title = _isNew ? l.lineEditorAddTitle : l.lineEdit;
    if (_loading || _closed) {
      return Scaffold(
        appBar: BrandAppBar(title: Text(title)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(
                icon: Icons.receipt_long_outlined,
                message: _lineGone ? l.lineEditorGone : l.receiptScanClosed,
              ),
      );
    }
    const moneyKeyboard = TextInputType.numberWithOptions(decimal: true);
    final pesoDecoration = const InputDecoration(
      prefixIcon: PesoPrefix(),
      prefixIconConstraints: PesoPrefix.constraints,
    );
    final stock = _parseWhole(_quantity.text) == null
        ? null
        : _parseWhole(_quantity.text)! * (_parseWhole(_packSize.text) ?? 1);
    final total = _parseMoney(_lineTotal.text);
    final fromAlias =
        _original?.packSizeFromAlias == true &&
        _packSize.text.trim() == '${_original!.packSize}';
    return UnsavedChangesGuard(
      dirty: _dirty && !_saving,
      child: Scaffold(
        appBar: BrandAppBar(title: Text(title)),
        body: Form(
          key: _formKey,
          onChanged: _markDirty,
          child: ListView(
            padding: const EdgeInsets.all(Spacing.md),
            children: [
              FieldLabel(
                l.lineDescription,
                requiredMark: true,
                requiredLabel: l.required,
                child: TextFormField(
                  controller: _description,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? l.requiredField : null,
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: FieldLabel(
                      l.quantity,
                      child: TextFormField(
                        controller: _quantity,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        validator: (v) =>
                            v != null &&
                                v.trim().isNotEmpty &&
                                _parseWhole(v) == null
                            ? l.lineWholeNumber
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: FieldLabel(
                      l.linePackSize,
                      requiredMark: true,
                      requiredLabel: l.required,
                      child: TextFormField(
                        controller: _packSize,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        validator: (v) => _parseWhole(v ?? '') == null
                            ? l.lineWholeNumber
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                fromAlias
                    ? '${l.linePackSizeHint} ${l.linePackSizeFromAlias}'
                    : l.linePackSizeHint,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: TindifyColors.textSecondary),
              ),
              const SizedBox(height: Spacing.sm),
              FieldLabel(
                l.unitPrice,
                child: TextFormField(
                  controller: _unitPrice,
                  keyboardType: moneyKeyboard,
                  textInputAction: TextInputAction.next,
                  decoration: pesoDecoration,
                  validator: (v) => _moneyError(v, l),
                ),
              ),
              FieldLabel(
                l.lineTotalLabel,
                child: TextFormField(
                  controller: _lineTotal,
                  keyboardType: moneyKeyboard,
                  textInputAction: TextInputAction.done,
                  decoration: pesoDecoration,
                  validator: (v) => _moneyError(v, l),
                ),
              ),
              _ArithmeticPanel(
                quantity: _parseWhole(_quantity.text),
                unitPrice: _parseMoney(_unitPrice.text),
                lineTotal: _parseMoney(_lineTotal.text),
                onUseTotal: (c) => _useValue(_lineTotal, c),
                onUseUnitPrice: (c) => _useValue(_unitPrice, c),
              ),
              if (stock != null && stock > 0 && total != null)
                Padding(
                  padding: const EdgeInsets.only(top: Spacing.xs),
                  child: Text(
                    '${l.lineStock(_quantity.text.trim(), _parseWhole(_packSize.text) ?? 1, '$stock')}'
                    ' · '
                    '${l.lineCostPerUnit(formatCentavos(roundHalfAwayFromZero(total, stock)))}',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: TindifyColors.textSecondary),
                  ),
                ),
              const SizedBox(height: Spacing.md),
              _ProductSection(
                line: _buildLine(),
                onChoose: _chooseProduct,
                onCreate: _createProduct,
                onUseSuggestion: _useSuggestion,
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(
            Spacing.md,
            Spacing.xs,
            Spacing.md,
            Spacing.md,
          ),
          child: PrimaryButton(
            label: l.save,
            onPressed: _saving ? null : _save,
          ),
        ),
      ),
    );
  }

  String? _moneyError(String? value, AppLocalizations l) {
    if (value == null || value.trim().isEmpty) return null;
    return _parseMoney(value) == null ? l.invalidAmount : null;
  }
}

/// Shows quantity × unit price next to the line total. When they disagree
/// nothing is recalculated silently: the owner picks which value to correct.
class _ArithmeticPanel extends StatelessWidget {
  const _ArithmeticPanel({
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    required this.onUseTotal,
    required this.onUseUnitPrice,
  });

  final int? quantity;
  final int? unitPrice;
  final int? lineTotal;
  final ValueChanged<int> onUseTotal;
  final ValueChanged<int> onUseUnitPrice;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final qty = quantity;
    final unit = unitPrice;
    if (qty == null || unit == null) return const SizedBox.shrink();
    final product = qty * unit;
    final total = lineTotal;
    final equation = l.lineArithmetic(
      '$qty',
      formatCentavos(unit),
      formatCentavos(product),
    );
    if (total == null) {
      return NoticeCard(
        tone: StatusTone.info,
        messages: [equation],
        action: OutlinedButton(
          onPressed: () => onUseTotal(product),
          child: Text(l.lineUseComputedTotal(formatCentavos(product))),
        ),
      );
    }
    if ((product - total).abs() <= receiptToleranceCentavos) {
      return NoticeCard(
        tone: StatusTone.success,
        messages: ['$equation · ${l.lineArithmeticOk}'],
      );
    }
    final derivedUnit = roundHalfAwayFromZero(total, qty);
    return NoticeCard(
      tone: StatusTone.warning,
      messages: [equation, l.lineArithmeticMismatch(formatCentavos(total))],
      action: Wrap(
        spacing: Spacing.sm,
        runSpacing: Spacing.xs,
        children: [
          OutlinedButton(
            onPressed: () => onUseTotal(product),
            child: Text(l.lineUseComputedTotal(formatCentavos(product))),
          ),
          OutlinedButton(
            onPressed: () => onUseUnitPrice(derivedUnit),
            child: Text(
              l.lineUseComputedUnitPrice(formatCentavos(derivedUnit)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductSection extends StatelessWidget {
  const _ProductSection({
    required this.line,
    required this.onChoose,
    required this.onCreate,
    required this.onUseSuggestion,
  });

  final DraftLine line;
  final VoidCallback onChoose;
  final VoidCallback onCreate;
  final VoidCallback onUseSuggestion;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final created = line.newProduct;
    final suggestion =
        !line.skipped && !line.productConfirmed && line.productId != null;
    final name = !line.hasProduct
        ? l.lineNoProduct
        : created != null
        ? l.lineNewProduct(created.name)
        : line.productConfirmed
        ? (line.productName ?? '')
        : l.lineSuggestedProduct(line.productName ?? '');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(l.product, style: theme.textTheme.titleSmall),
              ),
              LineStatusChip(status: lineStatus(line)),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          Text(name, style: theme.textTheme.bodyLarge),
          if (!line.hasProduct)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.xxs),
              child: Text(
                l.lineProductRequired,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: TindifyColors.textSecondary,
                ),
              ),
            ),
          const SizedBox(height: Spacing.sm),
          // One filled action: the suggestion when there is one, otherwise
          // choosing a product. The rest are outlined, full width, stacked.
          if (suggestion) ...[
            FilledButton.icon(
              onPressed: onUseSuggestion,
              icon: const Icon(Icons.check),
              label: Text(l.lineConfirmSuggestion),
            ),
            const SizedBox(height: Spacing.xs),
            OutlinedButton.icon(
              onPressed: onChoose,
              icon: const Icon(Icons.search),
              label: Text(l.lineChooseProduct),
            ),
          ] else
            FilledButton.tonalIcon(
              onPressed: onChoose,
              icon: const Icon(Icons.search),
              label: Text(l.lineChooseProduct),
            ),
          const SizedBox(height: Spacing.xs),
          OutlinedButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: Text(l.lineCreateProduct),
          ),
        ],
      ),
    );
  }
}
