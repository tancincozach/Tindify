import 'package:drift/drift.dart' hide Column;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/pin_gate.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/inventory_service.dart';

class _MovementRow {
  _MovementRow({
    required this.productName,
    required this.type,
    required this.qtyDeltaBase,
    required this.valueDeltaCentavos,
    required this.onHandAfter,
    required this.occurredAt,
  });
  final String productName;
  final String type;
  final int qtyDeltaBase;
  final int valueDeltaCentavos;
  final int onHandAfter;
  final DateTime occurredAt;
}

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  Future<void> _adjust(Product product, String type) async {
    final l = AppLocalizations.of(context);
    final qty = TextEditingController();
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          type == 'ADJUSTMENT_IN'
              ? '${l.adjustStock} (+)'
              : type == 'ADJUSTMENT_OUT'
              ? '${l.adjustStock} (-)'
              : type == 'DAMAGED'
              ? 'Damaged'
              : type == 'EXPIRED'
              ? 'Expired'
              : l.stockCount,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qty,
              autofocus: true,
              decoration: InputDecoration(labelText: l.quantity),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: reason,
              decoration: InputDecoration(labelText: l.reason),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.save),
          ),
        ],
      ),
    );
    final qtyText = qty.text.trim();
    final reasonText = reason.text.trim();
    disposeControllersLater([qty, reason]);
    if (ok != true || !mounted) return;
    try {
      final n = int.parse(qtyText);
      if (type == 'COUNT') {
        await ref
            .read(inventoryServiceProvider)
            .countStock(
              productId: product.id,
              countedBaseQty: n,
              reason: reasonText.isEmpty ? 'Stock count' : reasonText,
            );
      } else {
        await ref
            .read(inventoryServiceProvider)
            .adjustStock(
              productId: product.id,
              type: type,
              baseQty: n,
              reason: reasonText,
            );
      }
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } on FormatException {
      if (mounted) {
        showErrorSnack(context, const ValidationException('Invalid quantity.'));
      }
    }
  }

  Future<void> _restock() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => const _RestockDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final db = ref.watch(databaseProvider);
    final catalog = ref.read(catalogServiceProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: BrandAppBar(
          title: Text(l.inventory),
          actions: [
            IconButton(
              tooltip: l.scanReceipt,
              icon: const Icon(Icons.document_scanner_outlined),
              onPressed: () => context.push('/receipt-scan'),
            ),
            IconButton(
              tooltip: l.suppliers,
              icon: const Icon(Icons.local_shipping_outlined),
              onPressed: () async {
                await showDialog<void>(
                  context: context,
                  builder: (ctx) => const _SuppliersDialog(),
                );
              },
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: l.products),
              Tab(text: l.movements),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'inventory-fab',
          onPressed: _restock,
          icon: const Icon(Icons.add_shopping_cart),
          label: Text(l.restock),
        ),
        body: TabBarView(
          children: [
            StreamBuilder<List<Product>>(
              stream: catalog.watchProducts(),
              builder: (context, snapshot) {
                final products = snapshot.data ?? [];
                if (products.isEmpty) {
                  return Center(child: Text(l.noProducts));
                }
                return ListView.builder(
                  itemCount: products.length,
                  itemBuilder: (context, i) {
                    final p = products[i];
                    return ListTile(
                      title: Text(p.name),
                      subtitle: Text(
                        '${l.onHand}: ${p.onHandBaseQty} · ${Money(p.inventoryValueCentavos).format()}',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) => _adjust(p, v),
                        itemBuilder: (ctx) => [
                          PopupMenuItem(
                            value: 'ADJUSTMENT_IN',
                            child: Text('${l.adjustStock} (+)'),
                          ),
                          PopupMenuItem(
                            value: 'ADJUSTMENT_OUT',
                            child: Text('${l.adjustStock} (-)'),
                          ),
                          const PopupMenuItem(
                            value: 'DAMAGED',
                            child: Text('Damaged'),
                          ),
                          const PopupMenuItem(
                            value: 'EXPIRED',
                            child: Text('Expired'),
                          ),
                          PopupMenuItem(
                            value: 'COUNT',
                            child: Text(l.stockCount),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
            StreamBuilder<List<_MovementRow>>(
              stream: db
                  .customSelect(
                    '''
SELECT m.*, p.name AS product_name, u.name AS unit_name
FROM inventory_movements m
JOIN products p ON p.id = m.product_id
LEFT JOIN product_units pu ON pu.id = (
  SELECT id FROM product_units WHERE product_id = p.id AND is_base = 1 LIMIT 1
)
LEFT JOIN units u ON u.id = pu.unit_id
ORDER BY m.occurred_at DESC
LIMIT 200
''',
                    readsFrom: {db.inventoryMovements, db.products},
                  )
                  .watch()
                  .map(
                    (rows) => rows.map((r) {
                      return _MovementRow(
                        productName: r.read<String>('product_name'),
                        type: r.read<String>('type'),
                        qtyDeltaBase: r.read<int>('qty_delta_base'),
                        valueDeltaCentavos: r.read<int>('value_delta_centavos'),
                        onHandAfter: r.read<int>('on_hand_after'),
                        occurredAt: DateTime.fromMillisecondsSinceEpoch(
                          r.read<int>('occurred_at'),
                          isUtc: true,
                        ),
                      );
                    }).toList(),
                  ),
              builder: (context, snapshot) {
                final rows = snapshot.data ?? [];
                if (rows.isEmpty) return Center(child: Text(l.noData));
                return ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final r = rows[i];
                    return ListTile(
                      dense: true,
                      title: Text('${r.type} · ${r.productName}'),
                      subtitle: Text(
                        '${r.qtyDeltaBase > 0 ? '+' : ''}${r.qtyDeltaBase} → ${l.onHand} ${r.onHandAfter}',
                      ),
                      trailing: MoneyText(r.valueDeltaCentavos),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _RestockDialog extends ConsumerStatefulWidget {
  const _RestockDialog();

  @override
  ConsumerState<_RestockDialog> createState() => _RestockDialogState();
}

class _RestockDialogState extends ConsumerState<_RestockDialog> {
  final _qty = TextEditingController();
  final _cost = TextEditingController();
  final _ref = TextEditingController();
  String? _productId;
  String? _productUnitId;
  String? _methodId;
  List<Product> _products = [];
  List<PaymentMethod> _methods = [];
  final List<Supplier> _suppliers = [];
  String? _supplierId;
  List<({String id, String label})> _units = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    final products =
        await (db.select(db.products)
              ..where((t) => t.archivedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();
    final methods =
        await (db.select(db.paymentMethods)
              ..where(
                (t) => t.archivedAt.isNull() & t.kind.isNotValue('credit'),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();
    if (!mounted) return;
    setState(() {
      _products = products;
      _methods = methods;
      _methodId =
          methods.where((m) => m.kind == 'cash').firstOrNull?.id ??
          (methods.isEmpty ? null : methods.first.id);
      if (products.isNotEmpty) {
        _productId = products.first.id;
      }
    });
    if (_productId != null) await _loadUnits(_productId!);
  }

  Future<void> _loadUnits(String productId) async {
    final db = ref.read(databaseProvider);
    final rows = await db
        .customSelect(
          '''
SELECT pu.id AS id, u.name AS unit_name, pu.factor AS factor
FROM product_units pu JOIN units u ON u.id = pu.unit_id
WHERE pu.product_id = ? AND pu.archived_at IS NULL
ORDER BY pu.factor
''',
          variables: [Variable.withString(productId)],
          readsFrom: {db.productUnits, db.units},
        )
        .get();
    if (!mounted) return;
    final list = rows
        .map(
          (r) => (
            id: r.read<String>('id'),
            label: '${r.read<String>('unit_name')} (x${r.read<int>('factor')})',
          ),
        )
        .toList();
    setState(() {
      _units = list;
      _productUnitId = list.isEmpty ? null : list.first.id;
    });
  }

  String? _qtyError;
  String? _costError;

  @override
  void dispose() {
    _qty.dispose();
    _cost.dispose();
    _ref.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    if (_productId == null || _productUnitId == null || _methodId == null) {
      showErrorSnack(
        context,
        const ValidationException('Complete all fields.'),
      );
      return;
    }
    // Errors belong on the field: a snackbar would sit behind this dialog.
    final qty = int.tryParse(_qty.text.trim());
    int? cost;
    try {
      cost = parsePeso(_cost.text).centavos;
    } on FormatException {
      cost = null;
    }
    setState(() {
      _qtyError = qty == null || qty <= 0 ? l.invalidNumber : null;
      _costError = cost == null || cost < 0 ? l.invalidAmount : null;
    });
    if (_qtyError != null || _costError != null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(inventoryServiceProvider)
          .recordPurchase(
            paymentMethodId: _methodId!,
            supplierId: _supplierId,
            referenceNo: _ref.text.trim().isEmpty ? null : _ref.text.trim(),
            items: [
              PurchaseItemDraft(
                productId: _productId!,
                productUnitId: _productUnitId!,
                baseQty: qty!,
                totalCostCentavos: cost!,
              ),
            ],
          );
      if (mounted) Navigator.pop(context);
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } on FormatException {
      if (mounted) {
        showErrorSnack(context, ValidationException(l.invalidNumber));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ControllersGuard(
      controllers: [_qty, _cost],
      child: AlertDialog(
        title: Text(l.restock),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _productId,
                decoration: InputDecoration(labelText: l.product),
                items: [
                  for (final p in _products)
                    DropdownMenuItem(value: p.id, child: Text(p.name)),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _productId = v);
                    _loadUnits(v);
                  }
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _productUnitId,
                decoration: InputDecoration(labelText: l.baseUnit),
                items: [
                  for (final u in _units)
                    DropdownMenuItem(value: u.id, child: Text(u.label)),
                ],
                onChanged: (v) => setState(() => _productUnitId = v),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _qty,
                decoration: InputDecoration(
                  labelText: l.quantity,
                  errorText: _qtyError,
                ),
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_qtyError != null) setState(() => _qtyError = null);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _cost,
                decoration: InputDecoration(
                  labelText: l.totalCost,
                  errorText: _costError,
                  prefixIcon: const PesoPrefix(),
                  prefixIconConstraints: PesoPrefix.constraints,
                ),
                onChanged: (_) {
                  if (_costError != null) setState(() => _costError = null);
                },
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _methodId,
                decoration: InputDecoration(labelText: l.paymentMethod),
                items: [
                  for (final m in _methods)
                    DropdownMenuItem(value: m.id, child: Text(m.name)),
                ],
                onChanged: (v) => setState(() => _methodId = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _supplierId,
                decoration: InputDecoration(labelText: l.supplier),
                items: [
                  const DropdownMenuItem(value: null, child: Text('-')),
                  for (final s in _suppliers)
                    DropdownMenuItem(value: s.id, child: Text(s.name)),
                ],
                onChanged: (v) => setState(() => _supplierId = v),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _ref,
                decoration: InputDecoration(labelText: l.supplierRef),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(onPressed: _busy ? null : _save, child: Text(l.save)),
        ],
      ),
    );
  }
}

class _SuppliersDialog extends ConsumerStatefulWidget {
  const _SuppliersDialog();

  @override
  ConsumerState<_SuppliersDialog> createState() => _SuppliersDialogState();
}

class _SuppliersDialogState extends ConsumerState<_SuppliersDialog> {
  final _name = TextEditingController();
  final _contact = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(inventoryServiceProvider)
          .createSupplier(
            name: _name.text,
            contact: _contact.text.trim().isEmpty ? null : _contact.text,
          );
      _name.clear();
      _contact.clear();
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
      title: Text(l.suppliers),
      content: SizedBox(
        width: 360,
        height: 340,
        child: Column(
          children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: l.addSupplier),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _contact,
                    decoration: InputDecoration(labelText: l.contact),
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
              child: StreamBuilder<List<Supplier>>(
                stream: ref.read(inventoryServiceProvider).watchSuppliers(),
                builder: (context, snapshot) {
                  final suppliers = snapshot.data ?? [];
                  if (suppliers.isEmpty) return Center(child: Text(l.noData));
                  return ListView.builder(
                    itemCount: suppliers.length,
                    itemBuilder: (context, i) {
                      final s = suppliers[i];
                      return ListTile(
                        dense: true,
                        title: Text(s.name),
                        subtitle: s.contact == null ? null : Text(s.contact!),
                        trailing: IconButton(
                          icon: const Icon(Icons.archive_outlined),
                          onPressed: () async {
                            final ok = await showConfirmDialog(
                              context,
                              title: l.archive,
                              message: s.name,
                            );
                            if (!ok || !context.mounted) return;
                            if (!await requirePinIfEnabled(context, ref)) {
                              return;
                            }
                            await ref
                                .read(inventoryServiceProvider)
                                .archiveSupplier(s.id);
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
