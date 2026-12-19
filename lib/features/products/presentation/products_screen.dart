import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/pin_gate.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/catalog_service.dart';

class ProductsScreen extends ConsumerWidget {
  const ProductsScreen({super.key});

  Future<void> _manageCategories(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => const _CategoriesDialog(),
    );
  }

  Future<void> _addProduct(
    BuildContext context,
    WidgetRef ref,
    List<Category> categories,
    List<Unit> units,
  ) async {
    if (units.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => _ProductDialog(categories: categories, units: units),
    );
  }

  Future<void> _editProduct(
    BuildContext context,
    Product product,
    List<Category> categories,
    List<Unit> units,
  ) async {
    if (units.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => _EditProductDialog(
        product: product,
        categories: categories,
        units: units,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final catalog = ref.read(catalogServiceProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.products),
        actions: [
          IconButton(
            tooltip: l.addCategory,
            icon: const Icon(Icons.category),
            onPressed: () => _manageCategories(context),
          ),
          IconButton(
            tooltip: l.units,
            icon: const Icon(Icons.straighten),
            onPressed: () async {
              await showDialog<void>(
                context: context,
                builder: (ctx) => const _UnitsDialog(),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<List<Category>>(
        stream: catalog.watchCategories(),
        builder: (context, catSnap) {
          final categories = catSnap.data ?? [];
          return StreamBuilder<List<Unit>>(
            stream: catalog.watchUnits(),
            builder: (context, unitSnap) {
              final units = unitSnap.data ?? [];
              return StreamBuilder<List<Product>>(
                stream: catalog.watchProducts(),
                builder: (context, prodSnap) {
                  final products = prodSnap.data ?? [];
                  final categoryById = {
                    for (final c in categories) c.id: c.name,
                  };
                  return Column(
                    children: [
                      Expanded(
                        child: products.isEmpty
                            ? Center(child: Text(l.noProducts))
                            : ListView.builder(
                                itemCount: products.length,
                                itemBuilder: (context, i) {
                                  final p = products[i];
                                  return ListTile(
                                    onTap: () => _editProduct(
                                      context,
                                      p,
                                      categories,
                                      units,
                                    ),
                                    title: Text(p.name),
                                    subtitle: Text(
                                      [
                                        if (p.categoryId != null)
                                          categoryById[p.categoryId] ?? '',
                                        if (p.sku != null) 'SKU ${p.sku}',
                                        '${l.onHand}: ${p.onHandBaseQty}',
                                      ].where((e) => e.isNotEmpty).join(' · '),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        MoneyText(p.inventoryValueCentavos),
                                        IconButton(
                                          tooltip: l.edit,
                                          icon: const Icon(Icons.edit_outlined),
                                          onPressed: () => _editProduct(
                                            context,
                                            p,
                                            categories,
                                            units,
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.archive_outlined,
                                          ),
                                          onPressed: () async {
                                            final ok = await showConfirmDialog(
                                              context,
                                              title: l.archiveProduct,
                                              message: p.name,
                                            );
                                            if (!context.mounted) return;
                                            if (ok &&
                                                await requirePinIfEnabled(
                                                  context,
                                                  ref,
                                                )) {
                                              await catalog.archiveProduct(
                                                p.id,
                                              );
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'products-fab',
        onPressed: () async {
          final categories = await catalog.watchCategories().first;
          final units = await catalog.watchUnits().first;
          if (context.mounted) {
            await _addProduct(context, ref, categories, units);
          }
        },
        icon: const Icon(Icons.add),
        label: Text(l.addProduct),
      ),
    );
  }
}

class _ProductDialog extends ConsumerStatefulWidget {
  const _ProductDialog({required this.categories, required this.units});
  final List<Category> categories;
  final List<Unit> units;

  @override
  ConsumerState<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends ConsumerState<_ProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _sku = TextEditingController();
  final _barcode = TextEditingController();
  final _price = TextEditingController();
  final _refCost = TextEditingController();
  final _refQty = TextEditingController(text: '1');
  final _lowStock = TextEditingController();
  final _openingQty = TextEditingController(text: '0');
  final _openingCost = TextEditingController(text: '0');
  final _extraUnitName = TextEditingController();
  final _extraBarcode = TextEditingController();
  final _extraFactor = TextEditingController();
  final _extraPrice = TextEditingController();
  String? _categoryId;
  late String _baseUnitId;
  Unit? _extraUnit;
  bool _extraFraction = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _baseUnitId = widget.units.first.id;
  }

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
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final units = <ProductUnitDraft>[
        ProductUnitDraft(
          unitId: _baseUnitId,
          factor: 1,
          priceCentavos: parsePeso(_price.text).centavos,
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
      final openingQty = int.parse(_openingQty.text.trim());
      final openingCost = parsePeso(_openingCost.text).centavos;
      final lowStockText = _lowStock.text.trim();
      await ref
          .read(catalogServiceProvider)
          .createProduct(
            ProductDraft(
              name: _name.text,
              categoryId: _categoryId,
              sku: _sku.text,
              referenceCostCentavos: parsePeso(_refCost.text).centavos,
              referenceCostBaseQty: int.parse(_refQty.text.trim()),
              lowStockBaseQty: lowStockText.isEmpty
                  ? null
                  : int.parse(lowStockText),
              units: units,
              openingStockBaseQty: openingQty,
              openingStockTotalCostCentavos: openingCost,
            ),
          );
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
    return AlertDialog(
      title: Text(l.addProduct),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(labelText: l.productName),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? l.requiredField : null,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: _categoryId,
                  decoration: InputDecoration(labelText: l.category),
                  items: [
                    DropdownMenuItem(value: null, child: Text(l.noCategory)),
                    for (final c in widget.categories)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _sku,
                  decoration: InputDecoration(labelText: l.sku),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _barcode,
                  decoration: InputDecoration(labelText: l.barcode),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _baseUnitId,
                  decoration: InputDecoration(labelText: l.baseUnit),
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
                const SizedBox(height: 8),
                TextFormField(
                  controller: _price,
                  decoration: InputDecoration(
                    labelText: l.basePrice,
                    prefixText: '₱ ',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: _amountValidator,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _refCost,
                        decoration: InputDecoration(
                          labelText: l.referenceCost,
                          prefixText: '₱ ',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: _amountValidator,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _refQty,
                        decoration: InputDecoration(
                          labelText: l.referenceCostQty,
                        ),
                        keyboardType: TextInputType.number,
                        validator: _positiveIntValidator,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _lowStock,
                  decoration: InputDecoration(labelText: l.lowStockForProduct),
                  keyboardType: TextInputType.number,
                  validator: (v) => _optionalIntValidator(v, l),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _openingQty,
                        decoration: InputDecoration(
                          labelText: l.openingStockQty,
                        ),
                        keyboardType: TextInputType.number,
                        validator: (v) => _optionalIntValidator(v, l),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _openingCost,
                        decoration: InputDecoration(
                          labelText: l.openingStockCost,
                          prefixText: '₱ ',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: _amountValidator,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l.extraUnit,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                DropdownButtonFormField<Unit?>(
                  initialValue: _extraUnit,
                  decoration: const InputDecoration(labelText: 'Unit'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('-')),
                    for (final u in widget.units)
                      DropdownMenuItem(value: u, child: Text(u.name)),
                  ],
                  onChanged: (v) => setState(() => _extraUnit = v),
                ),
                if (_extraUnit != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _extraFactor,
                          decoration: InputDecoration(labelText: l.unitFactor),
                          keyboardType: TextInputType.number,
                          validator: _positiveIntValidator,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _extraPrice,
                          decoration: InputDecoration(
                            labelText: l.unitPrice,
                            prefixText: '₱ ',
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: _amountValidator,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _extraBarcode,
                    decoration: InputDecoration(labelText: l.barcode),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.allowsFraction),
                    value: _extraFraction,
                    onChanged: (v) =>
                        setState(() => _extraFraction = v ?? false),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: Text(l.save)),
      ],
    );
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
  String? _categoryId;
  List<ProductUnit> _productUnits = [];
  final _priceControllers = <String, TextEditingController>{};
  bool _busy = false;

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
    _categoryId = p.categoryId;
    _loadUnits();
  }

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
    for (final c in _priceControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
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
    return AlertDialog(
      title: Text(l.editProduct),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(labelText: l.productName),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? l.requiredField : null,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: _categoryId,
                  decoration: InputDecoration(labelText: l.category),
                  items: [
                    DropdownMenuItem(value: null, child: Text(l.noCategory)),
                    for (final c in widget.categories)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _sku,
                  decoration: InputDecoration(labelText: l.sku),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _refCost,
                        decoration: InputDecoration(
                          labelText: l.referenceCost,
                          prefixText: '₱ ',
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
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _refQty,
                        decoration: InputDecoration(
                          labelText: l.referenceCostQty,
                        ),
                        keyboardType: TextInputType.number,
                        validator: (v) {
                          final n = int.tryParse(v?.trim() ?? '');
                          return (n == null || n <= 0) ? l.invalidNumber : null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _lowStock,
                  decoration: InputDecoration(labelText: l.lowStockForProduct),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                for (final u in _productUnits) ...[
                  TextFormField(
                    controller: _priceControllers[u.id],
                    decoration: InputDecoration(
                      labelText: '${l.unitPrice} (${unitName[u.unitId] ?? ''})',
                      prefixText: '₱ ',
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
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: Text(l.save)),
      ],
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
