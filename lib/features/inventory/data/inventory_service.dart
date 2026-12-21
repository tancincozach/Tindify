import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';
import '../../cash/data/cash_service.dart';
import '../domain/cost_pool.dart';

class PurchaseItemDraft {
  const PurchaseItemDraft({
    required this.productId,
    required this.productUnitId,
    required this.baseQty,
    required this.totalCostCentavos,
  });
  final String productId;
  final String productUnitId;
  final int baseQty;
  final int totalCostCentavos;
}

class InventoryService {
  InventoryService(this.db, this.ids, this.clock, this.cash);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;
  final CashService cash;

  Future<CostPool> _poolFor(Product p) async => CostPool(
    onHandBaseQty: p.onHandBaseQty,
    valueCentavos: p.inventoryValueCentavos,
  );

  Future<void> _writeCache(
    String productId,
    CostPool pool,
    DateTime now,
  ) async {
    await (db.update(db.products)..where((t) => t.id.equals(productId))).write(
      ProductsCompanion(
        onHandBaseQty: Value(pool.onHandBaseQty),
        inventoryValueCentavos: Value(pool.valueCentavos),
        updatedAt: Value(now),
      ),
    );
  }

  Stream<List<Supplier>> watchSuppliers() {
    return (db.select(db.suppliers)
          ..where((t) => t.archivedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<String> createSupplier({
    required String name,
    String? contact,
    String? notes,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Supplier name is required.');
    }
    final now = clock.now().toUtc();
    final id = ids.next();
    await db
        .into(db.suppliers)
        .insert(
          SuppliersCompanion.insert(
            id: id,
            name: trimmed,
            contact: Value(
              contact?.trim().isEmpty ?? true ? null : contact!.trim(),
            ),
            notes: Value(notes),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> archiveSupplier(String id) async {
    final now = clock.now().toUtc();
    await (db.update(db.suppliers)..where((t) => t.id.equals(id))).write(
      SuppliersCompanion(archivedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<String> _nextDoc(String name, String prefix) async {
    final row = await (db.select(
      db.documentSequences,
    )..where((t) => t.name.equals(name))).getSingleOrNull();
    final value = row?.nextValue ?? 1;
    if (row == null) {
      await db
          .into(db.documentSequences)
          .insert(
            DocumentSequencesCompanion.insert(name: name, nextValue: value + 1),
          );
    } else {
      await (db.update(db.documentSequences)..where((t) => t.name.equals(name)))
          .write(DocumentSequencesCompanion(nextValue: Value(value + 1)));
    }
    return '$prefix-${value.toString().padLeft(6, '0')}';
  }

  /// Restock (pamimili ng paninda). Not an expense.
  Future<String> recordPurchase({
    String? supplierId,
    String? referenceNo,
    required String paymentMethodId,
    required List<PurchaseItemDraft> items,
    String? note,
    DateTime? occurredAt,
  }) async {
    if (items.isEmpty) {
      throw const ValidationException('Add at least one item.');
    }
    for (final item in items) {
      if (item.baseQty <= 0) {
        throw const ValidationException('Quantity must be greater than zero.');
      }
      if (item.totalCostCentavos < 0) {
        throw const ValidationException('Cost cannot be negative.');
      }
    }
    final method = await (db.select(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).getSingleOrNull();
    if (method == null) {
      throw const ValidationException('Payment method not found.');
    }
    if (method.kind == 'credit') {
      throw const ValidationException(
        'Stock purchases cannot be paid on credit.',
      );
    }
    final now = (occurredAt ?? clock.now()).toUtc();
    final purchaseId = ids.next();
    return db.transaction(() async {
      final purchaseNo = await _nextDoc('stock_purchase', 'P');
      final total = items.fold<int>(0, (a, i) => a + i.totalCostCentavos);
      await db
          .into(db.stockPurchases)
          .insert(
            StockPurchasesCompanion.insert(
              id: purchaseId,
              purchaseNo: purchaseNo,
              supplierId: Value(supplierId),
              referenceNo: Value(referenceNo),
              paymentMethodId: Value(paymentMethodId),
              totalCostCentavos: total,
              occurredAt: now,
              note: Value(note),
              createdAt: now,
              updatedAt: now,
            ),
          );
      // Update each product sequentially so multiple lines of the same product
      // see the running pool.
      final pools = <String, CostPool>{};
      final products = <String, Product>{};
      for (final item in items) {
        final itemId = ids.next();
        await db
            .into(db.stockPurchaseItems)
            .insert(
              StockPurchaseItemsCompanion.insert(
                id: itemId,
                stockPurchaseId: purchaseId,
                productId: Value(item.productId),
                productUnitId: Value(item.productUnitId),
                baseQty: item.baseQty,
                totalCostCentavos: Value(item.totalCostCentavos),
                createdAt: now,
              ),
            );
        var product = products[item.productId];
        if (product == null) {
          product = await (db.select(
            db.products,
          )..where((t) => t.id.equals(item.productId))).getSingle();
          products[item.productId] = product;
        }
        final oldPool =
            pools[item.productId] ??
            CostPool(
              onHandBaseQty: product.onHandBaseQty,
              valueCentavos: product.inventoryValueCentavos,
            );
        // Reference cost is the current (latest) purchase line's unit cost.
        final result = applyStockIn(
          pool: oldPool,
          qtyIn: item.baseQty,
          costInCentavos: item.totalCostCentavos,
          referenceCostCentavos: product.referenceCostCentavos,
          referenceCostBaseQty: product.referenceCostBaseQty,
        );
        await db
            .into(db.inventoryMovements)
            .insert(
              InventoryMovementsCompanion.insert(
                id: ids.next(),
                productId: item.productId,
                type: 'PURCHASE',
                qtyDeltaBase: item.baseQty,
                valueDeltaCentavos: result.valueDeltaCentavos,
                costVarianceCentavos: Value(result.costVarianceCentavos),
                onHandAfter: result.pool.onHandBaseQty,
                valueAfterCentavos: result.pool.valueCentavos,
                sourceType: const Value('stock_purchase_item'),
                sourceId: Value(itemId),
                occurredAt: now,
                createdAt: now,
              ),
            );
        pools[item.productId] = result.pool;
        await (db.update(
          db.products,
        )..where((t) => t.id.equals(item.productId))).write(
          ProductsCompanion(
            onHandBaseQty: Value(result.pool.onHandBaseQty),
            inventoryValueCentavos: Value(result.pool.valueCentavos),
            referenceCostCentavos: Value(item.totalCostCentavos),
            referenceCostBaseQty: Value(item.baseQty),
            updatedAt: Value(now),
          ),
        );
      }
      if (method.kind == 'cash' && total > 0) {
        await cash.addMovement(
          type: 'PURCHASE',
          amountCentavos: -total,
          sourceType: 'stock_purchase',
          sourceId: purchaseId,
          occurredAt: now,
        );
      }
      return purchaseId;
    });
  }

  /// Rebuilds product stock/value caches from inventory_movements (INV-04).
  Future<void> rebuildInventoryCaches() async {
    await db.transaction(() async {
      final products = await db.select(db.products).get();
      for (final product in products) {
        final movements = await (db.select(
          db.inventoryMovements,
        )..where((t) => t.productId.equals(product.id))).get();
        final qty = movements.fold<int>(0, (a, m) => a + m.qtyDeltaBase);
        final value = movements.fold<int>(
          0,
          (a, m) => a + m.valueDeltaCentavos,
        );
        if (product.onHandBaseQty != qty ||
            product.inventoryValueCentavos != value) {
          await (db.update(
            db.products,
          )..where((t) => t.id.equals(product.id))).write(
            ProductsCompanion(
              onHandBaseQty: Value(qty),
              inventoryValueCentavos: Value(value < 0 ? 0 : value),
              updatedAt: Value(clock.now().toUtc()),
            ),
          );
        }
      }
    });
  }

  Future<void> adjustStock({
    required String productId,
    required String type,
    required int baseQty,
    required String reason,
    DateTime? occurredAt,
  }) async {
    if (!const [
      'ADJUSTMENT_IN',
      'ADJUSTMENT_OUT',
      'DAMAGED',
      'EXPIRED',
    ].contains(type)) {
      throw const ValidationException('Invalid adjustment type.');
    }
    if (baseQty <= 0) {
      throw const ValidationException('Quantity must be greater than zero.');
    }
    if (reason.trim().isEmpty) {
      throw const ValidationException('A reason is required.');
    }
    final now = (occurredAt ?? clock.now()).toUtc();
    try {
      await db.transaction(() async {
        final product = await (db.select(
          db.products,
        )..where((t) => t.id.equals(productId))).getSingle();
        final pool = await _poolFor(product);
        final isIn = type == 'ADJUSTMENT_IN';
        if (!isIn && pool.onHandBaseQty - baseQty < 0) {
          final allow = await db.boolSetting('inventory.allow_negative_stock');
          if (!allow) {
            throw const BusinessRuleException(
              'INV-06',
              'Not enough stock for this adjustment.',
            );
          }
        }
        final StockInResult inResult;
        final StockOutResult? outResult;
        if (isIn) {
          inResult = applyPositiveAdjustment(
            pool: pool,
            qtyIn: baseQty,
            referenceCostCentavos: product.referenceCostCentavos,
            referenceCostBaseQty: product.referenceCostBaseQty,
          );
          outResult = null;
        } else {
          outResult = applyStockOut(
            pool: pool,
            qtyOut: baseQty,
            referenceCostCentavos: product.referenceCostCentavos,
            referenceCostBaseQty: product.referenceCostBaseQty,
          );
          inResult = StockInResult(
            costInCentavos: 0,
            valueDeltaCentavos: 0,
            costVarianceCentavos: 0,
            pool: outResult.pool,
          );
        }
        await db
            .into(db.inventoryMovements)
            .insert(
              InventoryMovementsCompanion.insert(
                id: ids.next(),
                productId: productId,
                type: type,
                qtyDeltaBase: isIn ? baseQty : -baseQty,
                valueDeltaCentavos: isIn
                    ? inResult.valueDeltaCentavos
                    : outResult!.valueDeltaCentavos,
                onHandAfter: isIn
                    ? inResult.pool.onHandBaseQty
                    : outResult!.pool.onHandBaseQty,
                valueAfterCentavos: isIn
                    ? inResult.pool.valueCentavos
                    : outResult!.pool.valueCentavos,
                reason: Value(reason.trim()),
                occurredAt: now,
                createdAt: now,
              ),
            );
        await _writeCache(
          productId,
          isIn ? inResult.pool : outResult!.pool,
          now,
        );
      });
    } on AppException {
      rethrow;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  Future<void> countStock({
    required String productId,
    required int countedBaseQty,
    String reason = 'Stock count',
    DateTime? occurredAt,
  }) async {
    if (countedBaseQty < 0) {
      throw const ValidationException('Counted quantity cannot be negative.');
    }
    final product = await (db.select(
      db.products,
    )..where((t) => t.id.equals(productId))).getSingleOrNull();
    if (product == null) {
      throw const ValidationException('Product not found.');
    }
    final delta = countedBaseQty - product.onHandBaseQty;
    if (delta == 0) return;
    await adjustStock(
      productId: productId,
      type: delta > 0 ? 'ADJUSTMENT_IN' : 'ADJUSTMENT_OUT',
      baseQty: delta.abs(),
      reason: reason,
      occurredAt: occurredAt,
    );
  }

  /// Reverses a manual movement exactly (INV-05).
  Future<void> reverseMovement({
    required String movementId,
    required String reason,
  }) async {
    if (reason.trim().isEmpty) {
      throw const ValidationException('A reason is required.');
    }
    final now = clock.now().toUtc();
    try {
      await db.transaction(() async {
        final original = await (db.select(
          db.inventoryMovements,
        )..where((t) => t.id.equals(movementId))).getSingle();
        if (!const [
          'OPENING',
          'ADJUSTMENT_IN',
          'ADJUSTMENT_OUT',
          'DAMAGED',
          'EXPIRED',
        ].contains(original.type)) {
          throw const BusinessRuleException(
            'INV-05',
            'Only manual stock movements can be reversed.',
          );
        }
        final already = await (db.select(
          db.inventoryMovements,
        )..where((t) => t.reversesMovementId.equals(movementId))).get();
        if (already.isNotEmpty) {
          throw const ConflictException('This movement was already reversed.');
        }
        final product = await (db.select(
          db.products,
        )..where((t) => t.id.equals(original.productId))).getSingle();
        final newOnHand = product.onHandBaseQty - original.qtyDeltaBase;
        final newValue =
            product.inventoryValueCentavos - original.valueDeltaCentavos;
        if (newValue < 0) {
          throw const BusinessRuleException(
            'INV-04',
            'Cannot reverse: inventory value would be negative.',
          );
        }
        await db
            .into(db.inventoryMovements)
            .insert(
              InventoryMovementsCompanion.insert(
                id: ids.next(),
                productId: original.productId,
                type: 'REVERSAL',
                qtyDeltaBase: -original.qtyDeltaBase,
                valueDeltaCentavos: -original.valueDeltaCentavos,
                onHandAfter: newOnHand,
                valueAfterCentavos: newValue,
                reversesMovementId: Value(original.id),
                reason: Value(reason.trim()),
                occurredAt: now,
                createdAt: now,
              ),
            );
        await _writeCache(
          original.productId,
          CostPool(onHandBaseQty: newOnHand, valueCentavos: newValue),
          now,
        );
      });
    } on AppException {
      rethrow;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }
}
