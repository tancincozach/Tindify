import 'package:drift/drift.dart';

import '../converters/utc_date_time_converter.dart';
import 'foundation_tables.dart';
import 'catalog_tables.dart';

class Customers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get contact => text().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get creditLimitCentavos => integer().nullable()();
  IntColumn get balanceCentavos => integer().withDefault(const Constant(0))();
  IntColumn get archivedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class Sales extends Table {
  TextColumn get id => text()();
  TextColumn get receiptNo => text().unique()();
  TextColumn get customerId => text().nullable().references(
    Customers,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get cashSessionId => text().nullable().references(
    CashSessions,
    #id,
    onDelete: KeyAction.restrict,
  )();
  IntColumn get grossCentavos => integer()();
  IntColumn get lineDiscountCentavos => integer()();
  IntColumn get orderDiscountCentavos => integer()();
  IntColumn get totalCentavos => integer()();
  IntColumn get costCentavos => integer()();
  IntColumn get cashTenderedCentavos => integer().nullable()();
  IntColumn get changeCentavos => integer().withDefault(const Constant(0))();
  TextColumn get note => text().nullable()();
  IntColumn get occurredAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class SaleItems extends Table {
  TextColumn get id => text()();
  TextColumn get saleId =>
      text().references(Sales, #id, onDelete: KeyAction.restrict)();
  IntColumn get lineNo => integer()();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get productUnitId =>
      text().references(ProductUnits, #id, onDelete: KeyAction.restrict)();
  TextColumn get productName => text()();
  TextColumn get unitName => text()();
  IntColumn get unitFactor => integer()();
  IntColumn get baseQty =>
      integer().customConstraint('NOT NULL CHECK (base_qty > 0)')();
  IntColumn get unitPriceCentavos => integer()();
  IntColumn get grossCentavos => integer()();
  IntColumn get lineDiscountCentavos => integer().customConstraint(
    'NOT NULL CHECK (line_discount_centavos >= 0)',
  )();
  IntColumn get orderDiscountAllocCentavos => integer()();
  IntColumn get netCentavos =>
      integer().customConstraint('NOT NULL CHECK (net_centavos >= 0)')();
  IntColumn get costCentavos => integer()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class Payments extends Table {
  TextColumn get id => text()();
  TextColumn get saleId =>
      text().references(Sales, #id, onDelete: KeyAction.restrict)();
  TextColumn get paymentMethodId =>
      text().references(PaymentMethods, #id, onDelete: KeyAction.restrict)();
  IntColumn get amountCentavos =>
      integer().customConstraint('NOT NULL CHECK (amount_centavos > 0)')();
  TextColumn get reference => text().nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class SaleReturns extends Table {
  TextColumn get id => text()();
  TextColumn get saleId =>
      text().references(Sales, #id, onDelete: KeyAction.restrict)();
  TextColumn get returnNo => text().unique()();
  IntColumn get refundTotalCentavos => integer()();
  IntColumn get creditAppliedCentavos => integer()();
  TextColumn get refundPaymentMethodId => text().nullable().references(
    PaymentMethods,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get cashSessionId => text().nullable().references(
    CashSessions,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get reason => text()();
  IntColumn get occurredAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class SaleReturnItems extends Table {
  TextColumn get id => text()();
  TextColumn get saleReturnId =>
      text().references(SaleReturns, #id, onDelete: KeyAction.restrict)();
  TextColumn get saleItemId =>
      text().references(SaleItems, #id, onDelete: KeyAction.restrict)();
  IntColumn get baseQty =>
      integer().customConstraint('NOT NULL CHECK (base_qty > 0)')();
  IntColumn get refundCentavos => integer()();
  IntColumn get costBackCentavos => integer()();
  TextColumn get disposition => text().customConstraint(
    "NOT NULL CHECK (disposition IN ('RESTOCK','DISCARD'))",
  )();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class CustomerLedger extends Table {
  TextColumn get id => text()();
  TextColumn get customerId =>
      text().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get type => text().customConstraint(
    "NOT NULL CHECK (type IN ('OPENING_BALANCE','CHARGE','PAYMENT','RETURN','ADJUSTMENT'))",
  )();
  IntColumn get amountCentavos =>
      integer().customConstraint('NOT NULL CHECK (amount_centavos != 0)')();
  IntColumn get balanceAfterCentavos => integer()();
  TextColumn get saleId =>
      text().nullable().references(Sales, #id, onDelete: KeyAction.restrict)();
  TextColumn get saleReturnId => text().nullable().references(
    SaleReturns,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get paymentMethodId => text().nullable().references(
    PaymentMethods,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get note => text().nullable()();
  IntColumn get occurredAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class Expenses extends Table {
  TextColumn get id => text()();
  TextColumn get expenseCategoryId =>
      text().references(ExpenseCategories, #id, onDelete: KeyAction.restrict)();
  TextColumn get description => text()();
  IntColumn get amountCentavos =>
      integer().customConstraint('NOT NULL CHECK (amount_centavos > 0)')();
  TextColumn get paymentMethodId =>
      text().references(PaymentMethods, #id, onDelete: KeyAction.restrict)();
  TextColumn get cashSessionId => text().nullable().references(
    CashSessions,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get note => text().nullable()();
  IntColumn get occurredAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get voidedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  TextColumn get voidReason => text().nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}
