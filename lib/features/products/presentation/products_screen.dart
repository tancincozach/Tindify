import 'package:material_ui/material_ui.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/barcode_scanner.dart';
import '../../../core/widgets/brand.dart';
import '../../pos/data/pos_queries.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/pin_gate.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/catalog_service.dart';
import '../domain/pricing.dart';
import 'pricing_widgets.dart';

enum _StockFilter { all, low, out }

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _search = TextEditingController();
  _StockFilter _filter = _StockFilter.all;
  late final _catalog = ref.read(catalogServiceProvider);
  late final Stream<List<Category>> _categories = _catalog.watchCategories();
  late final Stream<List<Unit>> _units = _catalog.watchUnits();
  late final Stream<List<Product>> _products = _catalog.watchProducts();
  late final Stream<List<SellableUnitView>> _prices = watchSellableUnits(
    ref.read(databaseProvider),
  );
  int _defaultLowStock = 0;

  @override
  void initState() {
    super.initState();
    ref.read(databaseProvider).currentStore().then((store) {
      if (mounted && store != null) {
        setState(() => _defaultLowStock = store.defaultLowStockBaseQty);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  _StockFilter _stockOf(Product p) {
    if (p.onHandBaseQty <= 0) return _StockFilter.out;
    if (p.onHandBaseQty <= (p.lowStockBaseQty ?? _defaultLowStock)) {
      return _StockFilter.low;
    }
    return _StockFilter.all;
  }

  Future<void> _addProduct() async {
    final categories = await _catalog.watchCategories().first;
    final units = await _catalog.watchUnits().first;
    if (!mounted || units.isEmpty) return;
    await showDialog<void>(
      useSafeArea: false,
      context: context,
      builder: (ctx) => _ProductDialog(categories: categories, units: units),
    );
  }

  Future<void> _editProduct(
    Product product,
    List<Category> categories,
    List<Unit> units,
  ) async {
    if (units.isEmpty) return;
    await showDialog<void>(
      useSafeArea: false,
      context: context,
      builder: (ctx) => _EditProductDialog(
        product: product,
        categories: categories,
        units: units,
      ),
    );
  }

  Future<void> _archive(Product p) async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.archiveProduct,
      message: p.name,
    );
    if (!mounted || !ok) return;
    if (await requirePinIfEnabled(context, ref)) {
      await _catalog.archiveProduct(p.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: BrandAppBar(
        title: Text(l.products),
        actions: [
          PopupMenuButton<String>(
            tooltip: l.more,
            onSelected: (v) => showDialog<void>(
              context: context,
              builder: (ctx) => v == 'categories'
                  ? const _CategoriesDialog()
                  : const _UnitsDialog(),
            ),
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'categories',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.category_outlined),
                  title: Text(l.categories),
                ),
              ),
              PopupMenuItem(
                value: 'units',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.straighten_rounded),
                  title: Text(l.units),
                ),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder<List<Category>>(
        stream: _categories,
        builder: (context, catSnap) {
          final categories = catSnap.data ?? const <Category>[];
          return StreamBuilder<List<Unit>>(
            stream: _units,
            builder: (context, unitSnap) {
              final units = unitSnap.data ?? const <Unit>[];
              return StreamBuilder<List<SellableUnitView>>(
                stream: _prices,
                builder: (context, priceSnap) {
                  // Base-unit price per product (factor 1), else its first unit.
                  final priceOf = <String, SellableUnitView>{};
                  for (final u
                      in priceSnap.data ?? const <SellableUnitView>[]) {
                    final seen = priceOf[u.productId];
                    if (seen == null || (u.factor == 1 && seen.factor != 1)) {
                      priceOf[u.productId] = u;
                    }
                  }
                  return StreamBuilder<List<Product>>(
                    stream: _products,
                    builder: (context, prodSnap) => _buildList(
                      context,
                      l,
                      theme,
                      prodSnap,
                      categories,
                      units,
                      priceOf,
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: PrimaryButton(
        expand: false,
        icon: Icons.add_rounded,
        onPressed: _addProduct,
        label: l.addProduct,
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
    AsyncSnapshot<List<Product>> snapshot,
    List<Category> categories,
    List<Unit> units,
    Map<String, SellableUnitView> priceOf,
  ) {
    final all = snapshot.data ?? const <Product>[];
    final categoryById = {for (final c in categories) c.id: c.name};
    final query = _search.text.trim().toLowerCase();
    final searched = query.isEmpty
        ? all
        : all
              .where(
                (p) =>
                    p.name.toLowerCase().contains(query) ||
                    (p.sku?.toLowerCase().contains(query) ?? false),
              )
              .toList();
    final low = searched.where((p) => _stockOf(p) == _StockFilter.low).length;
    final out = searched.where((p) => _stockOf(p) == _StockFilter.out).length;
    final visible = _filter == _StockFilter.all
        ? searched
        : searched.where((p) => _stockOf(p) == _filter).toList();
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            child: Row(
              children: [
                Expanded(
                  child: AppSearchField(
                    controller: _search,
                    hint: l.searchProduct,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.md,
              Spacing.md,
              Spacing.xs,
            ),
            child: Row(
              children: [
                for (final (f, label) in [
                  (_StockFilter.all, l.filterAll(searched.length)),
                  (_StockFilter.low, '${l.lowStock} ($low)'),
                  (_StockFilter.out, '${l.outOfStock} ($out)'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: Spacing.xs),
                    child: ChoiceChip(
                      label: Text(label),
                      showCheckmark: false,
                      selected: _filter == f,
                      selectedColor: TindifyColors.tealFill,
                      side: BorderSide(
                        color: _filter == f
                            ? TindifyColors.tealDark
                            : TindifyColors.border,
                      ),
                      labelStyle: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _filter == f
                            ? Colors.white
                            : TindifyColors.textPrimary,
                      ),
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (visible.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.inventory_2_outlined,
              message: all.isEmpty ? l.noProducts : l.noProductsMatch,
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.xs,
              Spacing.md,
              96,
            ),
            sliver: DecoratedSliver(
              decoration: BoxDecoration(
                color: TindifyColors.surface,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: TindifyColors.border),
              ),
              sliver: SliverList.separated(
                itemCount: visible.length,
                separatorBuilder: (_, _) =>
                    const Divider(indent: Spacing.md, endIndent: Spacing.md),
                itemBuilder: (context, i) {
                  final p = visible[i];
                  return _ProductRow(
                    product: p,
                    category: categoryById[p.categoryId],
                    price: priceOf[p.id],
                    stock: _stockOf(p),
                    onTap: () => _editProduct(p, categories, units),
                    onArchive: () => _archive(p),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.category,
    required this.price,
    required this.stock,
    required this.onTap,
    required this.onArchive,
  });

  final Product product;
  final String? category;
  final SellableUnitView? price;
  final _StockFilter stock;
  final VoidCallback onTap;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final p = product;
    final (stockColor, stockLabel) = switch (stock) {
      _StockFilter.out => (TindifyColors.dangerText, l.outOfStock),
      _StockFilter.low => (TindifyColors.warningText, l.lowStock),
      _StockFilter.all => (TindifyColors.successText, l.inStock),
    };
    final details = [?category, '${l.onHand}: ${p.onHandBaseQty}'].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(Radii.card),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.sm,
          Spacing.xxs,
          Spacing.sm,
        ),
        child: Row(
          children: [
            const ProductThumb(),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.xs),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (price != null)
                  MoneyText(
                    price!.priceCentavos,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text(
                  stockLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: stockColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            PopupMenuButton<int>(
              tooltip: l.more,
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (v) => v == 0 ? onTap() : onArchive(),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 0,
                  child: ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(l.edit),
                  ),
                ),
                PopupMenuItem(
                  value: 1,
                  child: ListTile(
                    leading: const Icon(Icons.archive_outlined),
                    title: Text(l.archiveProduct),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Prefill for the product form when the product is created later, inside
/// another feature's transaction (receipt purchase import).
class DeferredProductRequest {
  const DeferredProductRequest({
    required this.name,
    this.referenceCostCentavos,
    this.referenceCostBaseQty = 1,
  });

  final String name;

  /// Cost per [referenceCostBaseQty] base units, e.g. the purchase unit cost.
  final int? referenceCostCentavos;
  final int referenceCostBaseQty;
}

/// Shows the standard Add product form in deferred mode: same fields and
/// validation, without opening stock (the purchase adds the stock), and
/// returns the validated draft instead of saving it. Returns null when the
/// owner cancels.
Future<ProductDraft?> showDeferredProductForm(
  BuildContext context,
  WidgetRef ref,
  DeferredProductRequest request,
) async {
  final catalog = ref.read(catalogServiceProvider);
  final categories = await catalog.watchCategories().first;
  final units = await catalog.watchUnits().first;
  if (!context.mounted || units.isEmpty) return null;
  return showDialog<ProductDraft>(
    useSafeArea: false,
    context: context,
    builder: (ctx) =>
        _ProductDialog(categories: categories, units: units, deferred: request),
  );
}

class _ProductDialog extends ConsumerStatefulWidget {
  const _ProductDialog({
    required this.categories,
    required this.units,
    this.deferred,
  });
  final List<Category> categories;
  final List<Unit> units;

  /// When set, the form is prefilled from it and returns the draft instead
  /// of creating the product.
  final DeferredProductRequest? deferred;

  @override
  ConsumerState<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends ConsumerState<_ProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _moreKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _sku = TextEditingController();
  final _barcode = TextEditingController();
  final _price = TextEditingController();
  final _refCost = TextEditingController();
  final _refQty = TextEditingController(text: '1');
  final _lowStock = TextEditingController();
  final _openingQty = TextEditingController(text: '0');
  final _openingCost = TextEditingController();
  final _extraUnitName = TextEditingController();
  final _extraBarcode = TextEditingController();
  final _extraFactor = TextEditingController();
  final _extraPrice = TextEditingController();
  final _profit = TextEditingController();
  String? _categoryId;
  late String _baseUnitId;
  Unit? _extraUnit;
  bool _extraFraction = false;
  bool _busy = false;
  bool _dirty = false;

  /// The price follows the suggestion until the owner types their own;
  /// clearing the field hands it back to the suggestion.
  bool _priceEdited = false;
  bool _moreOpen = false;

  @override
  void initState() {
    super.initState();
    _baseUnitId = widget.units.first.id;
    final deferred = widget.deferred;
    if (deferred != null) {
      _name.text = deferred.name;
      if (deferred.referenceCostCentavos != null) {
        _refCost.text = Money(deferred.referenceCostCentavos!).formatPlain();
      }
      _refQty.text = '${deferred.referenceCostBaseQty}';
    }
    // Inputs that change the suggested price.
    for (final c in [_refCost, _refQty, _profit, _extraFactor]) {
      c.addListener(_onPricingInput);
    }
  }

  void _onPricingInput() {
    if (!_priceEdited) _syncSuggestedPrice();
    setState(() {});
  }

  void _syncSuggestedPrice() {
    final s = _suggest(ref.read(defaultProfitBpProvider).value);
    final text = s == null ? '' : Money(s.suggestedPriceCentavos).formatPlain();
    if (_price.text != text) _price.text = text;
  }

  PriceSuggestion? _suggest(int? storeBp, {int factor = 1}) =>
      suggestionFromInputs(
        costText: _refCost.text,
        costQtyText: _refQty.text,
        productProfitText: _profit.text,
        storeBp: storeBp,
        factor: factor,
      );

  String get _baseUnitName =>
      widget.units.firstWhere((u) => u.id == _baseUnitId).name;

  @override
  void dispose() {
    for (final c in [
      _name,
      _sku,
      _barcode,
      _price,
      _refCost,
      _refQty,
      _lowStock,
      _openingQty,
      _openingCost,
      _extraUnitName,
      _extraBarcode,
      _extraFactor,
      _extraPrice,
      _profit,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Opening stock value: what the owner typed, or stock × unit cost.
  int _openingCostCentavos(int openingQty) {
    final typed = _openingCost.text.trim();
    if (typed.isNotEmpty) return parsePeso(typed).centavos;
    final refQty = int.tryParse(_refQty.text.trim()) ?? 1;
    final cost = parsePeso(_refCost.text).centavos;
    return (cost * openingQty / (refQty <= 0 ? 1 : refQty)).round();
  }

  Future<void> _save() async {
    final mainOk = _formKey.currentState!.validate();
    final moreOk = _moreKey.currentState!.validate();
    if (!mainOk || !moreOk) {
      if (!moreOk && !_moreOpen) setState(() => _moreOpen = true);
      revealFirstFormError(context);
      return;
    }
    setState(() => _busy = true);
    try {
      final units = <ProductUnitDraft>[
        ProductUnitDraft(
          unitId: _baseUnitId,
          factor: 1,
          priceCentavos: parsePeso(_price.text).centavos,
          barcode: _barcode.text.trim().isEmpty ? null : _barcode.text.trim(),
          isBase: true,
          isDefaultSale: _extraUnit == null,
        ),
        if (_extraUnit != null)
          ProductUnitDraft(
            unitId: _extraUnit!.id,
            factor: int.parse(_extraFactor.text.trim()),
            priceCentavos: parsePeso(_extraPrice.text).centavos,
            barcode: _extraBarcode.text.trim().isEmpty
                ? null
                : _extraBarcode.text.trim(),
            allowsFraction: _extraFraction,
            isDefaultSale: true,
          ),
      ];
      final deferred = widget.deferred != null;
      final openingText = _openingQty.text.trim();
      final openingQty = deferred || openingText.isEmpty
          ? 0
          : int.parse(openingText);
      final lowStockText = _lowStock.text.trim();
      final draft = ProductDraft(
        name: _name.text,
        categoryId: _categoryId,
        sku: _sku.text,
        referenceCostCentavos: parsePeso(_refCost.text).centavos,
        referenceCostBaseQty: int.parse(_refQty.text.trim()),
        lowStockBaseQty: lowStockText.isEmpty ? null : int.parse(lowStockText),
        units: units,
        openingStockBaseQty: openingQty,
        openingStockTotalCostCentavos: deferred
            ? 0
            : _openingCostCentavos(openingQty),
        profitPercentBp: _profit.text.trim().isEmpty
            ? null
            : parseProfitPercent(_profit.text).bp,
      );
      final catalog = ref.read(catalogServiceProvider);
      if (deferred) {
        // Same validation as saving; the product itself is created later,
        // inside the purchase confirmation transaction.
        catalog.validateProductDraft(draft);
        if (mounted) Navigator.pop(context, draft);
        return;
      }
      await catalog.createProduct(draft);
      if (mounted) Navigator.pop(context, true);
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } on FormatException {
      if (mounted) {
        showErrorSnack(context, const ValidationException('Invalid input.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final storeBp = ref.watch(defaultProfitBpProvider).value;
    final extraFactor = int.tryParse(_extraFactor.text.trim());
    final unit = _baseUnitName;
    const moneyKeyboard = TextInputType.numberWithOptions(decimal: true);

    final essentials = Form(
      key: _formKey,
      onChanged: _markDirty,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            l.productName,
            requiredMark: true,
            requiredLabel: l.required,
            child: TextFormField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? l.requiredField : null,
            ),
          ),
          FieldLabel(
            l.barcode,
            child: TextFormField(
              controller: _barcode,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                suffixIcon: IconButton(
                  tooltip: l.scanBarcode,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: () async {
                    final code = await scanBarcode(context);
                    if (code != null) {
                      _barcode.text = code;
                      _markDirty();
                    }
                  },
                ),
              ),
            ),
          ),
          FieldLabel(
            l.referenceCost(unit),
            child: TextFormField(
              controller: _refCost,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                prefixIcon: PesoPrefix(),
                prefixIconConstraints: PesoPrefix.constraints,
              ),
              keyboardType: moneyKeyboard,
              validator: _amountValidator,
            ),
          ),
          FieldLabel(
            l.basePrice(unit),
            child: TextFormField(
              controller: _price,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                prefixIcon: PesoPrefix(),
                prefixIconConstraints: PesoPrefix.constraints,
              ),
              keyboardType: moneyKeyboard,
              validator: _amountValidator,
              onChanged: (v) => _priceEdited = v.trim().isNotEmpty,
            ),
          ),
          SuggestedPriceHint(
            suggestion: _suggest(storeBp),
            onApply: (c) {
              _price.text = Money(c).formatPlain();
              _priceEdited = false;
            },
          ),
          if (widget.deferred == null)
            FieldLabel(
              l.openingStockQty(unit),
              child: TextFormField(
                controller: _openingQty,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(),
                keyboardType: TextInputType.number,
                validator: (v) => _optionalIntValidator(v, l),
              ),
            ),
        ],
      ),
    );

    final more = Form(
      key: _moreKey,
      onChanged: _markDirty,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            l.category,
            child: DropdownButtonFormField<String?>(
              initialValue: _categoryId,
              decoration: const InputDecoration(),
              items: [
                DropdownMenuItem(value: null, child: Text(l.noCategory)),
                for (final c in widget.categories)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _categoryId = v),
            ),
          ),
          FieldLabel(
            l.sku,
            child: TextFormField(
              controller: _sku,
              decoration: const InputDecoration(),
            ),
          ),
          FieldLabel(
            l.baseUnit,
            child: DropdownButtonFormField<String>(
              initialValue: _baseUnitId,
              decoration: const InputDecoration(),
              items: [
                for (final u in widget.units)
                  DropdownMenuItem(
                    value: u.id,
                    child: Text('${u.name} (${u.symbol})'),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _baseUnitId = v);
              },
            ),
          ),
          FieldLabel(
            l.referenceCostQty(unit),
            child: TextFormField(
              controller: _refQty,
              decoration: InputDecoration(
                helperText: l.referenceCostQtyHint,
                helperMaxLines: 3,
              ),
              keyboardType: TextInputType.number,
              validator: _positiveIntValidator,
            ),
          ),
          FieldLabel(
            l.productProfitPercent,
            child: ProductProfitField(controller: _profit, storeBp: storeBp),
          ),
          FieldLabel(
            l.lowStockForProduct,
            child: TextFormField(
              controller: _lowStock,
              decoration: InputDecoration(suffixText: unit),
              keyboardType: TextInputType.number,
              validator: (v) => _optionalIntValidator(v, l),
            ),
          ),
          if (widget.deferred == null)
            FieldLabel(
              l.openingStockCost,
              child: TextFormField(
                controller: _openingCost,
                decoration: InputDecoration(
                  prefixIcon: const PesoPrefix(),
                  prefixIconConstraints: PesoPrefix.constraints,
                  helperText: l.openingStockCostHint,
                ),
                keyboardType: moneyKeyboard,
                validator: _optionalAmountValidator,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xl),
            child: Text(l.extraUnit, style: theme.textTheme.titleSmall),
          ),
          FieldLabel(
            l.extraUnitPick,
            child: DropdownButtonFormField<Unit?>(
              initialValue: _extraUnit,
              decoration: const InputDecoration(),
              items: [
                DropdownMenuItem(value: null, child: Text(l.unitNone)),
                for (final u in widget.units)
                  DropdownMenuItem(value: u, child: Text(u.name)),
              ],
              onChanged: (v) => setState(() => _extraUnit = v),
            ),
          ),
          if (_extraUnit != null) ...[
            FieldLabel(
              l.unitFactor(unit),
              child: TextFormField(
                controller: _extraFactor,
                decoration: const InputDecoration(),
                keyboardType: TextInputType.number,
                validator: _positiveIntValidator,
              ),
            ),
            FieldLabel(
              l.unitPrice,
              child: TextFormField(
                controller: _extraPrice,
                decoration: const InputDecoration(
                  prefixIcon: PesoPrefix(),
                  prefixIconConstraints: PesoPrefix.constraints,
                ),
                keyboardType: moneyKeyboard,
                validator: _amountValidator,
              ),
            ),
            SuggestedPriceHint(
              suggestion: extraFactor == null || extraFactor <= 0
                  ? null
                  : _suggest(storeBp, factor: extraFactor),
              onApply: (c) => _extraPrice.text = Money(c).formatPlain(),
            ),
            FieldLabel(
              l.barcode,
              child: TextFormField(
                controller: _extraBarcode,
                decoration: InputDecoration(
                  suffixIcon: IconButton(
                    tooltip: l.scanBarcode,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    onPressed: () async {
                      final code = await scanBarcode(context);
                      if (code != null) _extraBarcode.text = code;
                    },
                  ),
                ),
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.allowsFraction),
              value: _extraFraction,
              onChanged: (v) => setState(() => _extraFraction = v ?? false),
            ),
          ],
        ],
      ),
    );

    return _ProductFormPage(
      title: l.addProduct,
      busy: _busy,
      dirty: _dirty,
      onSave: _save,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          0,
          Spacing.md,
          Spacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            essentials,
            const SizedBox(height: Spacing.lg),
            MoreDetailsToggle(
              open: _moreOpen,
              title: l.moreDetails,
              subtitle: l.moreDetailsHint,
              onTap: () => setState(() => _moreOpen = !_moreOpen),
            ),
            Visibility(visible: _moreOpen, maintainState: true, child: more),
          ],
        ),
      ),
    );
  }

  String? _optionalAmountValidator(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    return _amountValidator(v);
  }

  String? _amountValidator(String? v) {
    final l = AppLocalizations.of(context);
    if (v == null || v.trim().isEmpty) return l.requiredField;
    try {
      final m = parsePeso(v);
      if (m.isNegative) return l.invalidAmount;
      return null;
    } on FormatException {
      return l.invalidAmount;
    }
  }

  String? _positiveIntValidator(String? v) {
    final l = AppLocalizations.of(context);
    final n = int.tryParse(v?.trim() ?? '');
    if (n == null || n <= 0) return l.invalidNumber;
    return null;
  }

  String? _optionalIntValidator(String? v, AppLocalizations l) {
    final text = v?.trim() ?? '';
    if (text.isEmpty) return null;
    final n = int.tryParse(text);
    if (n == null || n < 0) return l.invalidNumber;
    return null;
  }
}

class _CategoriesDialog extends ConsumerStatefulWidget {
  const _CategoriesDialog();

  @override
  ConsumerState<_CategoriesDialog> createState() => _CategoriesDialogState();
}

class _CategoriesDialogState extends ConsumerState<_CategoriesDialog> {
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(catalogServiceProvider).createCategory(_name.text);
      _name.clear();
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.categories),
      content: SizedBox(
        width: 360,
        height: 320,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration: InputDecoration(labelText: l.category),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _add,
                  child: Text(l.add),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: StreamBuilder<List<Category>>(
                stream: ref
                    .read(catalogServiceProvider)
                    .watchCategories(includeArchived: true),
                builder: (context, snapshot) {
                  final categories = snapshot.data ?? [];
                  if (categories.isEmpty) return Center(child: Text(l.noData));
                  return ListView.builder(
                    itemCount: categories.length,
                    itemBuilder: (context, i) {
                      final c = categories[i];
                      final archived = c.archivedAt != null;
                      return ListTile(
                        dense: true,
                        title: Text(
                          c.name,
                          style: archived
                              ? const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                )
                              : null,
                        ),
                        trailing: archived
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.archive_outlined),
                                tooltip: l.archive,
                                onPressed: () async {
                                  if (!await requirePinIfEnabled(
                                    context,
                                    ref,
                                  )) {
                                    return;
                                  }
                                  await ref
                                      .read(catalogServiceProvider)
                                      .archiveCategory(c.id);
                                },
                              ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.close),
        ),
      ],
    );
  }
}

class _EditProductDialog extends ConsumerStatefulWidget {
  const _EditProductDialog({
    required this.product,
    required this.categories,
    required this.units,
  });
  final Product product;
  final List<Category> categories;
  final List<Unit> units;

  @override
  ConsumerState<_EditProductDialog> createState() => _EditProductDialogState();
}

class _EditProductDialogState extends ConsumerState<_EditProductDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _sku;
  late final TextEditingController _refCost;
  late final TextEditingController _refQty;
  late final TextEditingController _lowStock;
  late final TextEditingController _profit;
  String? _categoryId;
  List<ProductUnit> _productUnits = [];
  final _priceControllers = <String, TextEditingController>{};
  bool _busy = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p.name);
    _sku = TextEditingController(text: p.sku ?? '');
    _refCost = TextEditingController(
      text: Money(p.referenceCostCentavos).formatPlain(),
    );
    _refQty = TextEditingController(text: '${p.referenceCostBaseQty}');
    _lowStock = TextEditingController(
      text: p.lowStockBaseQty?.toString() ?? '',
    );
    _profit = TextEditingController(
      text: p.profitPercentBp == null
          ? ''
          : ProfitPercent.format(p.profitPercentBp!),
    );
    for (final c in [_refCost, _refQty, _profit]) {
      c.addListener(_onPricingInput);
    }
    _categoryId = p.categoryId;
    _loadUnits();
  }

  void _onPricingInput() => setState(() {});

  Future<void> _loadUnits() async {
    final units = await ref
        .read(catalogServiceProvider)
        .watchUnitsForProduct(widget.product.id)
        .first;
    if (!mounted) return;
    for (final u in units) {
      _priceControllers[u.id] = TextEditingController(
        text: Money(u.priceCentavos).formatPlain(),
      );
    }
    setState(() => _productUnits = units);
  }

  @override
  void dispose() {
    _name.dispose();
    _sku.dispose();
    _refCost.dispose();
    _refQty.dispose();
    _lowStock.dispose();
    _profit.dispose();
    for (final c in _priceControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      revealFirstFormError(context);
      return;
    }
    setState(() => _busy = true);
    try {
      final catalog = ref.read(catalogServiceProvider);
      final lowText = _lowStock.text.trim();
      await catalog.updateProductBasics(
        widget.product.id,
        name: _name.text,
        categoryId: _categoryId,
        sku: _sku.text,
        referenceCostCentavos: parsePeso(_refCost.text).centavos,
        referenceCostBaseQty: int.parse(_refQty.text.trim()),
        lowStockBaseQty: lowText.isEmpty ? null : int.parse(lowText),
        profitPercentBp: Value(
          _profit.text.trim().isEmpty
              ? null
              : parseProfitPercent(_profit.text).bp,
        ),
      );
      for (final u in _productUnits) {
        final price = parsePeso(_priceControllers[u.id]!.text).centavos;
        if (price != u.priceCentavos) {
          await catalog.updateUnitPrice(u.id, price);
        }
      }
      if (mounted) Navigator.pop(context);
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } on FormatException {
      if (mounted) {
        showErrorSnack(context, const ValidationException('Invalid input.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final unitName = {for (final u in widget.units) u.id: u.name};
    final storeBp = ref.watch(defaultProfitBpProvider).value;
    final baseUnit =
        unitName[_productUnits.where((u) => u.isBase).firstOrNull?.unitId] ??
        '';
    return _ProductFormPage(
      title: l.editProduct,
      busy: _busy,
      dirty: _dirty,
      onSave: _save,
      child: Form(
        key: _formKey,
        onChanged: () {
          if (!_dirty) setState(() => _dirty = true);
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Spacing.md,
            0,
            Spacing.md,
            Spacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FieldLabel(
                l.productName,
                requiredMark: true,
                requiredLabel: l.required,
                child: TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? l.requiredField : null,
                ),
              ),
              FieldLabel(
                l.category,
                child: DropdownButtonFormField<String?>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(),
                  items: [
                    DropdownMenuItem(value: null, child: Text(l.noCategory)),
                    for (final c in widget.categories)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
              ),
              FieldLabel(
                l.sku,
                child: TextFormField(
                  controller: _sku,
                  decoration: const InputDecoration(),
                ),
              ),
              FieldLabel(
                l.referenceCost(baseUnit),
                child: TextFormField(
                  controller: _refCost,
                  decoration: InputDecoration(
                    prefixIcon: const PesoPrefix(),
                    prefixIconConstraints: PesoPrefix.constraints,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return l.requiredField;
                    }
                    try {
                      if (parsePeso(v).isNegative) {
                        return l.invalidAmount;
                      }
                      return null;
                    } on FormatException {
                      return l.invalidAmount;
                    }
                  },
                ),
              ),
              FieldLabel(
                l.referenceCostQty(baseUnit),
                child: TextFormField(
                  controller: _refQty,
                  decoration: const InputDecoration(),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '');
                    return (n == null || n <= 0) ? l.invalidNumber : null;
                  },
                ),
              ),
              FieldLabel(
                l.productProfitPercent,
                child: ProductProfitField(
                  controller: _profit,
                  storeBp: storeBp,
                ),
              ),
              FieldLabel(
                l.lowStockForProduct,
                child: TextFormField(
                  controller: _lowStock,
                  decoration: const InputDecoration(),
                  keyboardType: TextInputType.number,
                ),
              ),
              for (final u in _productUnits) ...[
                FieldLabel(
                  '${l.unitPrice} (${unitName[u.unitId] ?? ''})',
                  child: TextFormField(
                    controller: _priceControllers[u.id],
                    decoration: InputDecoration(
                      prefixIcon: const PesoPrefix(),
                      prefixIconConstraints: PesoPrefix.constraints,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return l.requiredField;
                      }
                      try {
                        if (parsePeso(v).isNegative) return l.invalidAmount;
                        return null;
                      } on FormatException {
                        return l.invalidAmount;
                      }
                    },
                  ),
                ),
                SuggestedPriceHint(
                  suggestion: suggestionFromInputs(
                    costText: _refCost.text,
                    costQtyText: _refQty.text,
                    productProfitText: _profit.text,
                    storeBp: storeBp,
                    factor: u.factor,
                  ),
                  onApply: (c) =>
                      _priceControllers[u.id]!.text = Money(c).formatPlain(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UnitsDialog extends ConsumerStatefulWidget {
  const _UnitsDialog();

  @override
  ConsumerState<_UnitsDialog> createState() => _UnitsDialogState();
}

class _UnitsDialogState extends ConsumerState<_UnitsDialog> {
  final _name = TextEditingController();
  final _symbol = TextEditingController();
  String _kind = 'count';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _symbol.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_name.text.trim().isEmpty || _symbol.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(catalogServiceProvider)
          .createUnit(name: _name.text, symbol: _symbol.text, kind: _kind);
      _name.clear();
      _symbol.clear();
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.units),
      content: SizedBox(
        width: 380,
        height: 360,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration: InputDecoration(labelText: l.addUnit),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 80,
                  child: TextField(
                    controller: _symbol,
                    decoration: InputDecoration(labelText: l.unitSymbol),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _kind,
                    decoration: InputDecoration(labelText: l.baseUnit),
                    items: const [
                      DropdownMenuItem(value: 'count', child: Text('count')),
                      DropdownMenuItem(value: 'weight', child: Text('weight')),
                      DropdownMenuItem(value: 'volume', child: Text('volume')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _kind = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _add,
                  child: Text(l.add),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: StreamBuilder<List<Unit>>(
                stream: ref.read(catalogServiceProvider).watchAllUnits(),
                builder: (context, snapshot) {
                  final units = snapshot.data ?? [];
                  return ListView.builder(
                    itemCount: units.length,
                    itemBuilder: (context, i) {
                      final u = units[i];
                      final archived = u.archivedAt != null;
                      return ListTile(
                        dense: true,
                        title: Text(
                          '${u.name} (${u.symbol}) · ${u.kind}',
                          style: archived
                              ? const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                )
                              : null,
                        ),
                        trailing: (u.isSystem || archived)
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.archive_outlined),
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(catalogServiceProvider)
                                        .archiveUnit(u.id);
                                  } on AppException catch (e) {
                                    if (context.mounted) {
                                      showErrorSnack(context, e);
                                    }
                                  }
                                },
                              ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.close),
        ),
      ],
    );
  }
}

/// Full-screen product form in the board's form style: labels above the
/// fields and a Cancel / Save bar at the bottom.
class _ProductFormPage extends StatelessWidget {
  const _ProductFormPage({
    required this.title,
    required this.busy,
    required this.onSave,
    required this.child,
    this.dirty = false,
  });

  final String title;
  final bool busy;
  final VoidCallback onSave;
  final Widget child;

  /// Unsaved input: Back, close and Cancel ask before discarding it.
  final bool dirty;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Dialog.fullscreen(
      child: UnsavedChangesGuard(
        dirty: dirty && !busy,
        child: Scaffold(
          appBar: BrandAppBar(
            title: Text(title),
            leading: IconButton(
              tooltip: l.close,
              icon: const Icon(Icons.close_rounded),
              onPressed: busy ? null : () => Navigator.maybePop(context),
            ),
          ),
          body: child,
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.xs,
              Spacing.md,
              Spacing.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => Navigator.maybePop(context),
                      child: Text(l.cancel),
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: PrimaryButton(
                    onPressed: busy ? null : onSave,
                    label: l.save,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
