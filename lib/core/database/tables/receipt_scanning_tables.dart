import 'package:drift/drift.dart';

import '../converters/utc_date_time_converter.dart';
import 'catalog_tables.dart';

/// Persisted receipt scan sessions, editable from the moment capture starts.
class ReceiptDrafts extends Table {
  TextColumn get id => text()();
  TextColumn get status => text().customConstraint(
    "NOT NULL DEFAULT 'draft' "
    "CHECK (status IN ('draft','confirmed','abandoned'))",
  )();

  /// Relative to the app's private image directory.
  TextColumn get imagePath => text().nullable()();
  TextColumn get rawOcrJson => text().nullable()();

  /// Versioned parsed + user-edited draft state JSON.
  TextColumn get draftStateJson => text().nullable()();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Learned (supplier, receipt description) -> (product, pack size) aliases.
class SupplierProductAliases extends Table {
  TextColumn get id => text()();
  TextColumn get supplierNameNormalized => text()();
  TextColumn get descriptionNormalized => text()();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  IntColumn get packSize => integer()
      .withDefault(const Constant(1))
      .customConstraint('NOT NULL DEFAULT 1 CHECK (pack_size >= 1)')();
  IntColumn get lastUsedAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get createdAt => integer().map(const UtcDateTimeConverter())();
  IntColumn get updatedAt => integer().map(const UtcDateTimeConverter())();

  @override
  Set<Column> get primaryKey => {id};
}
