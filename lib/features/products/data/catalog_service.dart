import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/money/money.dart';
import '../../../core/time/clock.dart';
import '../../inventory/domain/cost_pool.dart';
import '../domain/pricing.dart';

class ProductUnitDraft {
  const ProductUnitDraft({
    required this.unitId,
    required this.factor,
    required this.priceCentavos,
    this.barcode,
    this.isBase = false,
    this.isDefaultSale = false,
    this.allowsFraction = false,
  });
  final String unitId;
  final int factor;
  final int priceCentavos;
  final String? barcode;
  final bool isBase;
  final bool isDefaultSale;
  final bool allowsFraction;
}

class ProductDraft {
  const ProductDraft({
    required this.name,
    required this.units,
    required this.referenceCostCentavos,
    required this.referenceCostBaseQty,
    this.categoryId,
    this.sku,
    this.lowStockBaseQty,
    this.openingStockBaseQty = 0,
    this.openingStockTotalCostCentavos = 0,
    this.profitPercentBp,
  });
  final String name;
  final String? categoryId;
  final String? sku;
  final int referenceCostCentavos;
  final int referenceCostBaseQty;
  final int? lowStockBaseQty;
  final List<ProductUnitDraft> units;
  final int openingStockBaseQty;
  final int openingStockTotalCostCentavos;

  /// Optional product-specific profit percentage (basis points); null uses
  /// the store default. Only drives price suggestions.
  final int? profitPercentBp;
}

class CatalogService {
  CatalogService(this.db, this.ids, this.clock);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;

  Stream<List<Category>> watchCategories({bool includeArchived = false}) {
    final q = db.select(db.categories)
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.name),
      ]);
    if (!includeArchived) q.where((t) => t.archivedAt.isNull());
    return q.watch();
  }

  Stream<List<Unit>> watchAllUnits() {
    return (db.select(
      db.units,
    )..orderBy([(t) => OrderingTerm.asc(t.name)])).watch();
  }

  Future<String> createUnit({
    required String name,
    required String symbol,
    required String kind,
  }) async {
    final trimmedName = name.trim();
    final trimmedSymbol = symbol.trim();
    if (trimmedName.isEmpty || trimmedSymbol.isEmpty) {
      throw const ValidationException('Unit name and symbol are required.');
    }
    if (!const ['count', 'weight', 'volume'].contains(kind)) {
      throw const ValidationException('Invalid unit kind.');
    }
    final now = clock.now().toUtc();
    final id = ids.next();
    try {
      await db
          .into(db.units)
          .insert(
            UnitsCompanion.insert(
              id: id,
              name: trimmedName,
              symbol: trimmedSymbol,
              kind: kind,
              createdAt: now,
              updatedAt: now,
            ),
          );
      return id;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  Future<void> archiveUnit(String id) async {
    final unit = await (db.select(
      db.units,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (unit == null) {
      throw const ValidationException('Unit not found.');
    }
    if (unit.isSystem) {
      throw const ValidationException('System units cannot be archived.');
    }
    final now = clock.now().toUtc();
    await (db.update(db.units)..where((t) => t.id.equals(id))).write(
      UnitsCompanion(archivedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<String> createCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Category name is required.');
    }
    final now = clock.now().toUtc();
    final id = ids.next();
    try {
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: id,
              name: trimmed,
              createdAt: now,
              updatedAt: now,
            ),
          );
      return id;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  Future<void> archiveCategory(String id) async {
    final now = clock.now().toUtc();
    await (db.update(db.categories)..where((t) => t.id.equals(id))).write(
      CategoriesCompanion(archivedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Stream<List<Product>> watchProducts({bool includeArchived = false}) {
    final q = db.select(db.products)
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    if (!includeArchived) q.where((t) => t.archivedAt.isNull());
    return q.watch();
  }

  Stream<List<ProductUnit>> watchUnitsForProduct(String productId) {
    return (db.select(db.productUnits)
          ..where((t) => t.productId.equals(productId) & t.archivedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.isBase)]))
        .watch();
  }

  Stream<List<Unit>> watchUnits() =>
      (db.select(db.units)..where((t) => t.archivedAt.isNull())).watch();

  Future<String> createProduct(ProductDraft draft) async {
    try {
      return await db.transaction(() => insertProduct(draft));
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  /// Throws [ValidationException] when [draft] cannot be saved. Pure: no
  /// database access, so a form can validate a product it creates later.
  void validateProductDraft(ProductDraft draft) {
    final name = draft.name.trim();
    if (name.isEmpty) {
      throw const ValidationException('Product name is required.');
    }
    if (name.length > 120) {
      throw const ValidationException('Product name is too long.');
    }
    if (draft.referenceCostCentavos < 0) {
      throw const ValidationException('Reference cost cannot be negative.');
    }
    _checkProfitBp(draft.profitPercentBp);
    if (draft.referenceCostBaseQty <= 0) {
      throw const ValidationException(
        'Reference cost quantity must be positive.',
      );
    }
    if (draft.lowStockBaseQty != null && draft.lowStockBaseQty! < 0) {
      throw const ValidationException(
        'Low-stock threshold cannot be negative.',
      );
    }
    if (draft.openingStockBaseQty < 0) {
      throw const ValidationException('Opening stock cannot be negative.');
    }
    if (draft.units.isEmpty) {
      throw const ValidationException('At least one unit is required.');
    }
    final baseUnits = draft.units.where((u) => u.isBase).toList();
    if (baseUnits.length != 1) {
      throw const ValidationException('Exactly one base unit is required.');
    }
    if (baseUnits.first.factor != 1) {
      throw const ValidationException('Base unit factor must be 1.');
    }
    final defaultUnits = draft.units.where((u) => u.isDefaultSale).toList();
    if (defaultUnits.length != 1) {
      throw const ValidationException(
        'Exactly one default sale unit is required.',
      );
    }
    for (final u in draft.units) {
      if (u.factor < 1 || u.priceCentavos < 0) {
        throw const ValidationException('Invalid unit factor or price.');
      }
      if (u.isBase && u.factor != 1) {
        throw const ValidationException('Base unit factor must be 1.');
      }
    }
  }

  /// Validates and inserts a product inside the caller's transaction.
  /// Used by normal product creation and by purchase confirmation so a new
  /// product can be created atomically with its stock movement.
  Future<String> insertProduct(ProductDraft draft) async {
    validateProductDraft(draft);
    final name = draft.name.trim();
    final now = clock.now().toUtc();
    final productId = ids.next();
    final sku = draft.sku?.trim().isEmpty ?? true ? null : draft.sku!.trim();
    var refCost = draft.referenceCostCentavos;
    var refQty = draft.referenceCostBaseQty;
    if (refCost == 0 &&
        draft.openingStockBaseQty > 0 &&
        draft.openingStockTotalCostCentavos > 0) {
      refCost = draft.openingStockTotalCostCentavos;
      refQty = draft.openingStockBaseQty;
    }
    await db
        .into(db.products)
        .insert(
          ProductsCompanion.insert(
            id: productId,
            categoryId: Value(draft.categoryId),
            name: name,
            sku: Value(sku),
            referenceCostCentavos: Value(refCost),
            referenceCostBaseQty: refQty,
            lowStockBaseQty: Value(draft.lowStockBaseQty),
            profitPercentBp: Value(draft.profitPercentBp),
            createdAt: now,
            updatedAt: now,
          ),
        );
    for (final u in draft.units) {
      await db
          .into(db.productUnits)
          .insert(
            ProductUnitsCompanion.insert(
              id: ids.next(),
              productId: productId,
              unitId: u.unitId,
              factor: u.factor,
              priceCentavos: u.priceCentavos,
              barcode: Value(u.barcode),
              isBase: Value(u.isBase),
              isDefaultSale: Value(u.isDefaultSale),
              allowsFraction: Value(u.allowsFraction),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
    if (draft.openingStockBaseQty > 0) {
      final qty = draft.openingStockBaseQty;
      final costIn = draft.openingStockTotalCostCentavos > 0
          ? draft.openingStockTotalCostCentavos
          : roundHalfAwayFromZero(refCost * qty, refQty);
      final result = applyStockIn(
        pool: CostPool.empty,
        qtyIn: qty,
        costInCentavos: costIn,
        referenceCostCentavos: refCost,
        referenceCostBaseQty: refQty,
      );
      await db
          .into(db.inventoryMovements)
          .insert(
            InventoryMovementsCompanion.insert(
              id: ids.next(),
              productId: productId,
              type: 'OPENING',
              qtyDeltaBase: qty,
              valueDeltaCentavos: result.valueDeltaCentavos,
              onHandAfter: result.pool.onHandBaseQty,
              valueAfterCentavos: result.pool.valueCentavos,
              occurredAt: now,
              createdAt: now,
            ),
          );
      await (db.update(
        db.products,
      )..where((t) => t.id.equals(productId))).write(
        ProductsCompanion(
          onHandBaseQty: Value(result.pool.onHandBaseQty),
          inventoryValueCentavos: Value(result.pool.valueCentavos),
          updatedAt: Value(now),
        ),
      );
    }
    return productId;
  }

  Future<void> updateProductBasics(
    String productId, {
    required String name,
    String? categoryId,
    String? sku,
    required int referenceCostCentavos,
    required int referenceCostBaseQty,
    int? lowStockBaseQty,
    // Absent leaves the product's percentage as is; Value(null) clears it
    // back to the store default.
    Value<int?> profitPercentBp = const Value.absent(),
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Product name is required.');
    }
    if (referenceCostCentavos < 0 || referenceCostBaseQty <= 0) {
      throw const ValidationException('Invalid reference cost.');
    }
    _checkProfitBp(profitPercentBp.present ? profitPercentBp.value : null);
    final now = clock.now().toUtc();
    try {
      await (db.update(
        db.products,
      )..where((t) => t.id.equals(productId))).write(
        ProductsCompanion(
          name: Value(trimmed),
          categoryId: Value(categoryId),
          sku: Value(sku?.trim().isEmpty ?? true ? null : sku!.trim()),
          referenceCostCentavos: Value(referenceCostCentavos),
          referenceCostBaseQty: Value(referenceCostBaseQty),
          lowStockBaseQty: Value(lowStockBaseQty),
          profitPercentBp: profitPercentBp,
          updatedAt: Value(now),
        ),
      );
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  static void _checkProfitBp(int? bp) {
    if (bp != null && !ProfitPercent.isValid(bp)) {
      throw const ValidationException(
        'Profit percentage must be between 0% and 1000%.',
      );
    }
  }

  Future<void> updateUnitPrice(String productUnitId, int priceCentavos) async {
    if (priceCentavos < 0) {
      throw const ValidationException('Price cannot be negative.');
    }
    final now = clock.now().toUtc();
    await (db.update(
      db.productUnits,
    )..where((t) => t.id.equals(productUnitId))).write(
      ProductUnitsCompanion(
        priceCentavos: Value(priceCentavos),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> archiveProduct(String productId) async {
    final now = clock.now().toUtc();
    await (db.update(db.products)..where((t) => t.id.equals(productId))).write(
      ProductsCompanion(archivedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> addProductUnit(String productId, ProductUnitDraft draft) async {
    if (draft.factor < 1 || draft.priceCentavos < 0) {
      throw const ValidationException('Invalid unit factor or price.');
    }
    if (draft.isBase) {
      throw const ValidationException('Base unit cannot be added twice.');
    }
    final now = clock.now().toUtc();
    try {
      await db
          .into(db.productUnits)
          .insert(
            ProductUnitsCompanion.insert(
              id: ids.next(),
              productId: productId,
              unitId: draft.unitId,
              factor: draft.factor,
              priceCentavos: draft.priceCentavos,
              barcode: Value(draft.barcode),
              isDefaultSale: Value(draft.isDefaultSale),
              allowsFraction: Value(draft.allowsFraction),
              createdAt: now,
              updatedAt: now,
            ),
          );
    } catch (e) {
      throw mapSqliteException(e);
    }
  }
}
