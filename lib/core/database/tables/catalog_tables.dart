import 'package:drift/drift.dart';

import '../converters/utc_date_time_converter.dart';
import 'foundation_tables.dart';

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get archivedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class Products extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get name => text()();
  TextColumn get sku => text().nullable()();
  TextColumn get imagePath => text().nullable()();
  IntColumn get onHandBaseQty => integer().withDefault(const Constant(0))();
  IntColumn get inventoryValueCentavos => integer()
      .withDefault(const Constant(0))
      .customConstraint(
        'NOT NULL DEFAULT 0 CHECK (inventory_value_centavos >= 0)',
      )();
  IntColumn get referenceCostCentavos =>
      integer().withDefault(const Constant(0))();
  IntColumn get referenceCostBaseQty => integer().customConstraint(
    'NOT NULL CHECK (reference_cost_base_qty > 0)',
  )();
  IntColumn get lowStockBaseQty => integer().nullable().customConstraint(
    'CHECK (low_stock_base_qty >= 0)',
  )();

  /// Product-specific profit percentage in basis points (300 = 3%), used only
  /// to suggest selling prices. NULL means "use the store default". Added in
  /// schema v2.
  IntColumn get profitPercentBp => integer().nullable().customConstraint(
    'CHECK (profit_percent_bp IS NULL OR '
    '(profit_percent_bp >= 0 AND profit_percent_bp <= 100000))',
  )();
  IntColumn get archivedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class ProductUnits extends Table {
  TextColumn get id => text()();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get unitId =>
      text().references(Units, #id, onDelete: KeyAction.restrict)();
  IntColumn get factor =>
      integer().customConstraint('NOT NULL CHECK (factor >= 1)')();
  IntColumn get priceCentavos =>
      integer().customConstraint('NOT NULL CHECK (price_centavos >= 0)')();
  TextColumn get barcode => text().nullable()();
  BoolColumn get isBase => boolean().withDefault(const Constant(false))();
  BoolColumn get isDefaultSale =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get allowsFraction =>
      boolean().withDefault(const Constant(false))();
  IntColumn get archivedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class InventoryMovements extends Table {
  TextColumn get id => text()();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get type => text().customConstraint(
    "NOT NULL CHECK (type IN ('OPENING','PURCHASE','SALE','SALE_RETURN','ADJUSTMENT_IN','ADJUSTMENT_OUT','DAMAGED','EXPIRED','REVERSAL'))",
  )();
  IntColumn get qtyDeltaBase =>
      integer().customConstraint('NOT NULL CHECK (qty_delta_base != 0)')();
  IntColumn get valueDeltaCentavos => integer()();
  IntColumn get costVarianceCentavos =>
      integer().withDefault(const Constant(0))();
  IntColumn get onHandAfter => integer()();
  IntColumn get valueAfterCentavos => integer()();
  TextColumn get sourceType => text().nullable()();
  TextColumn get sourceId => text().nullable()();
  TextColumn get reversesMovementId => text().nullable().references(
    InventoryMovements,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get reason => text().nullable()();
  IntColumn get occurredAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class Suppliers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get contact => text().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get archivedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class StockPurchases extends Table {
  TextColumn get id => text()();
  TextColumn get purchaseNo => text().unique()();
  TextColumn get supplierId => text().nullable().references(
    Suppliers,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get referenceNo => text().nullable()();
  TextColumn get paymentMethodId =>
      text().references(PaymentMethods, #id, onDelete: KeyAction.restrict)();
  IntColumn get totalCostCentavos => integer()();
  IntColumn get occurredAt => integer().map(const UtcDateTimeConverter())();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class StockPurchaseItems extends Table {
  TextColumn get id => text()();
  TextColumn get stockPurchaseId =>
      text().references(StockPurchases, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get productUnitId =>
      text().references(ProductUnits, #id, onDelete: KeyAction.restrict)();
  IntColumn get baseQty =>
      integer().customConstraint('NOT NULL CHECK (base_qty > 0)')();
  IntColumn get totalCostCentavos =>
      integer().customConstraint('NOT NULL CHECK (total_cost_centavos >= 0)')();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}
