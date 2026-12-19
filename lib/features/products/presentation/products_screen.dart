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

  Future<void> _addCategory(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.addCategory),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: l.category),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(l.save),
          ),
        ],
      ),
    );
    disposeControllersLater([controller]);
    if (name == null || name.trim().isEmpty) return;
    try {
      await ref.read(catalogServiceProvider).createCategory(name);
    } on AppException catch (e) {
      if (context.mounted) showErrorSnack(context, e);
    }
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
            onPressed: () => _addCategory(context, ref),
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
  final _price = TextEditingController();
  final _refCost = TextEditingController();
  final _refQty = TextEditingController(text: '1');
  final _lowStock = TextEditingController();
  final _openingQty = TextEditingController(text: '0');
  final _openingCost = TextEditingController(text: '0');
  final _extraUnitName = TextEditingController();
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
      _price,
      _refCost,
      _refQty,
      _lowStock,
      _openingQty,
      _openingCost,
      _extraUnitName,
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
