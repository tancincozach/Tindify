import 'package:drift/drift.dart';

import '../converters/utc_date_time_converter.dart';

class Stores extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get ownerName => text().withLength(min: 1, max: 120)();
  TextColumn get address => text().nullable()();
  TextColumn get currencyCode => text().withDefault(const Constant('PHP'))();
  TextColumn get timezone =>
      text().withDefault(const Constant('Asia/Manila'))();
  IntColumn get defaultLowStockBaseQty => integer().customConstraint(
    'NOT NULL CHECK (default_low_stock_base_qty >= 0)',
  )();
  IntColumn get onboardedAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {key};
}

class Units extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().unique()();
  TextColumn get symbol => text()();
  TextColumn get kind => text().customConstraint(
    "NOT NULL CHECK (kind IN ('count','weight','volume'))",
  )();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  IntColumn get archivedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class PaymentMethods extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => text().customConstraint(
    "NOT NULL CHECK (kind IN ('cash','ewallet','other','credit'))",
  )();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get archivedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class ExpenseCategories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get archivedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class CashSessions extends Table {
  TextColumn get id => text()();
  IntColumn get openedAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get openingCashCentavos => integer().customConstraint(
    'NOT NULL CHECK (opening_cash_centavos >= 0)',
  )();
  IntColumn get closedAt =>
      integer().map(const UtcDateTimeConverter()).nullable()();
  IntColumn get expectedCashCentavos => integer().nullable()();
  IntColumn get countedCashCentavos => integer().nullable()();
  IntColumn get discrepancyCentavos => integer().nullable()();
  TextColumn get closeNote => text().nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class CashMovements extends Table {
  TextColumn get id => text()();
  TextColumn get cashSessionId =>
      text().references(CashSessions, #id, onDelete: KeyAction.restrict)();
  TextColumn get type => text().customConstraint(
    "NOT NULL CHECK (type IN ('SALE','COLLECTION','CASH_IN','REFUND','EXPENSE','EXPENSE_VOID','PURCHASE','WITHDRAWAL','ADJUSTMENT'))",
  )();
  IntColumn get amountCentavos =>
      integer().customConstraint('NOT NULL CHECK (amount_centavos != 0)')();
  TextColumn get sourceType => text().nullable()();
  TextColumn get sourceId => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get occurredAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class DocumentSequences extends Table {
  TextColumn get name => text()();
  IntColumn get nextValue => integer()();

  @override
  Set<Column> get primaryKey => {name};
}

class AuditEvents extends Table {
  TextColumn get id => text()();
  TextColumn get action => text()();
  TextColumn get entityType => text().nullable()();
  TextColumn get entityId => text().nullable()();
  TextColumn get details => text().nullable()();
  IntColumn get occurredAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

class SchemaMigrations extends Table {
  IntColumn get version => integer()();
  IntColumn get appliedAt => integer().map(const UtcDateTimeConverter())();
  TextColumn get appVersion => text()();

  @override
  Set<Column> get primaryKey => {version};
}
