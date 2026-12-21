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

  /// Receipt scanning idempotency ID (unique when present). Manual restocks
  /// leave this null.
  TextColumn get scanSessionId => text().nullable()();
  TextColumn get supplierId => text().nullable().references(
    Suppliers,
    #id,
    onDelete: KeyAction.restrict,
  )();

  /// Supplier name text as printed on the receipt. Existing manual restocks
  /// may leave this null.
  TextColumn get supplierName => text().nullable()();

  /// Existing field reused as the supplier's receipt/invoice number.
  TextColumn get referenceNo => text().nullable()();
  TextColumn get receiptDate => text().nullable()();

  /// Nullable for receipt-scanned purchases where payment method is not known.
  TextColumn get paymentMethodId => text().nullable().references(
    PaymentMethods,
    #id,
    onDelete: KeyAction.restrict,
  )();
  IntColumn get printedSubtotalCentavos =>
      integer().nullable().customConstraint(
        'CHECK (printed_subtotal_centavos IS NULL OR printed_subtotal_centavos >= 0)',
      )();
  IntColumn get printedDiscountCentavos =>
      integer().nullable().customConstraint(
        'CHECK (printed_discount_centavos IS NULL OR printed_discount_centavos >= 0)',
      )();
  IntColumn get printedTaxCentavos => integer().nullable().customConstraint(
    'CHECK (printed_tax_centavos IS NULL OR printed_tax_centavos >= 0)',
  )();
  IntColumn get printedTotalCentavos => integer().nullable().customConstraint(
    'CHECK (printed_total_centavos IS NULL OR printed_total_centavos >= 0)',
  )();

  /// Computed purchase total (sum of saved line totals).
  IntColumn get totalCostCentavos => integer()();
  TextColumn get imagePath => text().nullable()();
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

  /// Nullable so skipped receipt lines and legacy rows stay valid.
  TextColumn get productId => text().nullable().references(
    Products,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get productUnitId => text().nullable().references(
    ProductUnits,
    #id,
    onDelete: KeyAction.restrict,
  )();

  /// Stock quantity in base units (receipt quantity × pack size). Zero is
  /// allowed for skipped receipt lines (no stock movement).
  IntColumn get baseQty =>
      integer().customConstraint('NOT NULL CHECK (base_qty >= 0)')();

  /// Printed/confirmed line total. Nullable for skipped lines without a
  /// readable total; existing manual rows have values.
  IntColumn get totalCostCentavos => integer().nullable().customConstraint(
    'CHECK (total_cost_centavos IS NULL OR total_cost_centavos >= 0)',
  )();
  TextColumn get description => text().nullable()();
  IntColumn get receiptQuantity => integer().nullable().customConstraint(
    'CHECK (receipt_quantity IS NULL OR receipt_quantity >= 0)',
  )();
  IntColumn get packSize => integer()
      .withDefault(const Constant(1))
      .customConstraint('NOT NULL DEFAULT 1 CHECK (pack_size >= 1)')();
  IntColumn get allocatedAdjustmentCentavos =>
      integer().withDefault(const Constant(0))();
  IntColumn get netLineCostCentavos => integer().nullable().customConstraint(
    'CHECK (net_line_cost_centavos IS NULL OR net_line_cost_centavos >= 0)',
  )();
  IntColumn get purchaseUnitCostCentavos =>
      integer().nullable().customConstraint(
        'CHECK (purchase_unit_cost_centavos IS NULL OR '
        'purchase_unit_cost_centavos >= 0)',
      )();
  BoolColumn get skipped => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}
