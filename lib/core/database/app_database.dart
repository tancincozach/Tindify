import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'converters/utc_date_time_converter.dart';

import 'tables/foundation_tables.dart';
import 'tables/catalog_tables.dart';
import 'tables/sales_tables.dart';
import 'tables/receipt_scanning_tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Stores,
    AppSettings,
    Units,
    PaymentMethods,
    ExpenseCategories,
    CashSessions,
    CashMovements,
    DocumentSequences,
    AuditEvents,
    SchemaMigrations,
    Categories,
    Products,
    ProductUnits,
    InventoryMovements,
    Suppliers,
    StockPurchases,
    StockPurchaseItems,
    ReceiptDrafts,
    SupplierProductAliases,
    Customers,
    Sales,
    SaleItems,
    Payments,
    SaleReturns,
    SaleReturnItems,
    CustomerLedger,
    Expenses,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e, {this.debugChecks = false});

  final bool debugChecks;

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seed();
    },
    onUpgrade: (m, from, to) async {
      // Each step is additive and keeps existing rows untouched.
      if (from < 2) {
        await transaction(() async {
          await m.addColumn(products, products.profitPercentBp);
          final now = DateTime.now().toUtc();
          await into(appSettings).insert(
            AppSettingsCompanion.insert(
              key: 'pricing.default_profit_bp',
              value: '300',
              updatedAt: now,
            ),
            mode: InsertMode.insertOrIgnore,
          );
          await into(schemaMigrations).insert(
            SchemaMigrationsCompanion.insert(
              version: const Value(2),
              appliedAt: now,
              appVersion: '1.0.0',
            ),
            mode: InsertMode.insertOrIgnore,
          );
        });
      }
      if (from < 3) {
        await transaction(() async {
          await m.alterTable(
            TableMigration(
              stockPurchases,
              newColumns: [
                stockPurchases.scanSessionId,
                stockPurchases.supplierName,
                stockPurchases.receiptDate,
                stockPurchases.printedSubtotalCentavos,
                stockPurchases.printedDiscountCentavos,
                stockPurchases.printedTaxCentavos,
                stockPurchases.printedTotalCentavos,
                stockPurchases.imagePath,
              ],
            ),
          );
          await m.alterTable(
            TableMigration(
              stockPurchaseItems,
              newColumns: [
                stockPurchaseItems.description,
                stockPurchaseItems.receiptQuantity,
                stockPurchaseItems.packSize,
                stockPurchaseItems.allocatedAdjustmentCentavos,
                stockPurchaseItems.netLineCostCentavos,
                stockPurchaseItems.purchaseUnitCostCentavos,
                stockPurchaseItems.skipped,
              ],
            ),
          );
          await m.createTable(receiptDrafts);
          await m.createTable(supplierProductAliases);
          final now = DateTime.now().toUtc();
          await into(schemaMigrations).insert(
            SchemaMigrationsCompanion.insert(
              version: const Value(3),
              appliedAt: now,
              appVersion: '1.0.0',
            ),
            mode: InsertMode.insertOrIgnore,
          );
        });
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      if (!debugChecks) {
        // WAL is unsupported for in-memory databases; ignore failure.
        try {
          await customStatement('PRAGMA journal_mode = WAL');
        } catch (_) {}
      }
      await _ensureIndexesAndTriggers();
      if (debugChecks) {
        final rows = await customSelect('PRAGMA foreign_key_check').get();
        if (rows.isNotEmpty) {
          throw StateError('foreign_key_check failed: ${rows.length} rows');
        }
      }
    },
  );

  Future<void> _seed() async {
    final now = DateTime.now().toUtc();
    final uuid = const Uuid();

    String id() => uuid.v7();

    const unitList = [
      ('piece', 'pc', 'count'),
      ('pack', 'pk', 'count'),
      ('sachet', 'sachet', 'count'),
      ('bottle', 'btl', 'count'),
      ('can', 'can', 'count'),
      ('kilogram', 'kg', 'weight'),
      ('gram', 'g', 'weight'),
      ('liter', 'L', 'volume'),
      ('millilitre', 'mL', 'volume'),
    ];
    await batch((b) {
      for (final u in unitList) {
        b.insert(
          units,
          UnitsCompanion.insert(
            id: id(),
            name: u.$1,
            symbol: u.$2,
            kind: u.$3,
            isSystem: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      b.insert(
        paymentMethods,
        PaymentMethodsCompanion.insert(
          id: id(),
          name: 'Cash',
          kind: 'cash',
          isSystem: const Value(true),
          sortOrder: const Value(1),
          createdAt: now,
          updatedAt: now,
        ),
      );
      b.insert(
        paymentMethods,
        PaymentMethodsCompanion.insert(
          id: id(),
          name: 'GCash',
          kind: 'ewallet',
          sortOrder: const Value(2),
          createdAt: now,
          updatedAt: now,
        ),
      );
      b.insert(
        paymentMethods,
        PaymentMethodsCompanion.insert(
          id: id(),
          name: 'Utang',
          kind: 'credit',
          isSystem: const Value(true),
          sortOrder: const Value(99),
          createdAt: now,
          updatedAt: now,
        ),
      );
      const categoryNames = [
        'Electricity',
        'Water',
        'Rent',
        'Transportation',
        'Store supplies',
        'Maintenance',
        'Other',
      ];
      var order = 1;
      for (final name in categoryNames) {
        b.insert(
          expenseCategories,
          ExpenseCategoriesCompanion.insert(
            id: id(),
            name: name,
            isSystem: const Value(true),
            sortOrder: Value(order++),
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      for (final seq in ['sale', 'sale_return', 'stock_purchase']) {
        b.insert(
          documentSequences,
          DocumentSequencesCompanion.insert(name: seq, nextValue: 1),
        );
      }
      const defaults = {
        'inventory.allow_negative_stock': 'false',
        'pos.allow_order_discount': 'true',
        'security.pin_enabled': 'false',
        'pricing.default_profit_bp': '300',
      };
      for (final entry in defaults.entries) {
        b.insert(
          appSettings,
          AppSettingsCompanion.insert(
            key: entry.key,
            value: entry.value,
            updatedAt: now,
          ),
        );
      }
      b.insert(
        schemaMigrations,
        SchemaMigrationsCompanion.insert(
          version: Value(schemaVersion),
          appliedAt: now,
          appVersion: '1.0.0',
        ),
      );
    });
  }

  Future<void> _ensureIndexesAndTriggers() async {
    final statements = [
      'CREATE UNIQUE INDEX IF NOT EXISTS categories_name_active ON categories(name) WHERE archived_at IS NULL',
      'CREATE UNIQUE INDEX IF NOT EXISTS products_sku_active ON products(sku) WHERE archived_at IS NULL AND sku IS NOT NULL',
      'CREATE INDEX IF NOT EXISTS products_name ON products(name)',
      'CREATE INDEX IF NOT EXISTS products_category ON products(category_id)',
      'CREATE INDEX IF NOT EXISTS products_archived ON products(archived_at)',
      'CREATE UNIQUE INDEX IF NOT EXISTS product_units_product_unit ON product_units(product_id, unit_id)',
      'CREATE UNIQUE INDEX IF NOT EXISTS product_units_one_base ON product_units(product_id) WHERE is_base = 1 AND archived_at IS NULL',
      'CREATE UNIQUE INDEX IF NOT EXISTS product_units_one_default ON product_units(product_id) WHERE is_default_sale = 1 AND archived_at IS NULL',
      'CREATE UNIQUE INDEX IF NOT EXISTS product_units_barcode_active ON product_units(barcode) WHERE archived_at IS NULL AND barcode IS NOT NULL',
      'CREATE UNIQUE INDEX IF NOT EXISTS payment_methods_one_cash ON payment_methods(kind) WHERE archived_at IS NULL AND kind = \'cash\'',
      'CREATE UNIQUE INDEX IF NOT EXISTS payment_methods_one_credit ON payment_methods(kind) WHERE archived_at IS NULL AND kind = \'credit\'',
      'CREATE UNIQUE INDEX IF NOT EXISTS cash_sessions_one_open ON cash_sessions((closed_at IS NULL)) WHERE closed_at IS NULL',
      'CREATE INDEX IF NOT EXISTS inventory_movements_product_time ON inventory_movements(product_id, occurred_at)',
      'CREATE INDEX IF NOT EXISTS inventory_movements_source ON inventory_movements(source_type, source_id)',
      'CREATE INDEX IF NOT EXISTS inventory_movements_type_time ON inventory_movements(type, occurred_at)',
      'CREATE INDEX IF NOT EXISTS sale_items_product ON sale_items(product_id)',
      'CREATE INDEX IF NOT EXISTS sale_items_sale_line ON sale_items(sale_id, line_no)',
      'CREATE UNIQUE INDEX IF NOT EXISTS sale_items_unique_line ON sale_items(sale_id, line_no)',
      'CREATE INDEX IF NOT EXISTS payments_sale ON payments(sale_id)',
      'CREATE INDEX IF NOT EXISTS customer_ledger_customer_time ON customer_ledger(customer_id, occurred_at)',
      'CREATE INDEX IF NOT EXISTS cash_movements_session_time ON cash_movements(cash_session_id, occurred_at)',
      'CREATE INDEX IF NOT EXISTS sales_time ON sales(occurred_at)',
      'CREATE INDEX IF NOT EXISTS sales_customer_time ON sales(customer_id, occurred_at)',
      'CREATE INDEX IF NOT EXISTS expenses_time ON expenses(occurred_at)',
      'CREATE INDEX IF NOT EXISTS sale_returns_time ON sale_returns(occurred_at)',
      'CREATE INDEX IF NOT EXISTS sale_returns_sale ON sale_returns(sale_id)',
      'CREATE INDEX IF NOT EXISTS sale_return_items_return ON sale_return_items(sale_return_id)',
      'CREATE INDEX IF NOT EXISTS sale_return_items_sale_item ON sale_return_items(sale_item_id)',
      'CREATE INDEX IF NOT EXISTS stock_purchase_items_purchase ON stock_purchase_items(stock_purchase_id)',
      'CREATE UNIQUE INDEX IF NOT EXISTS stock_purchases_scan_session_unique ON stock_purchases(scan_session_id) WHERE scan_session_id IS NOT NULL',
      'CREATE UNIQUE INDEX IF NOT EXISTS supplier_product_aliases_unique ON supplier_product_aliases(supplier_name_normalized, description_normalized)',
      'CREATE INDEX IF NOT EXISTS supplier_product_aliases_product ON supplier_product_aliases(product_id)',
      'CREATE INDEX IF NOT EXISTS receipt_drafts_status ON receipt_drafts(status, updated_at)',
      'CREATE INDEX IF NOT EXISTS audit_events_time ON audit_events(occurred_at)',
      'CREATE INDEX IF NOT EXISTS customers_name ON customers(name)',
      'CREATE UNIQUE INDEX IF NOT EXISTS expense_categories_name_active ON expense_categories(name) WHERE archived_at IS NULL',
      // Append-only ledger triggers (INV-05)
      _appendOnly('inventory_movements'),
      _appendOnly('customer_ledger'),
      _appendOnly('cash_movements'),
      _appendOnly('sales'),
      _appendOnly('sale_items'),
      _appendOnly('payments'),
      _appendOnly('sale_returns'),
      _appendOnly('sale_return_items'),
      _appendOnly('audit_events'),
      _appendOnly('schema_migrations'),
      // Closed sessions are immutable (INV-14)
      '''CREATE TRIGGER IF NOT EXISTS cash_sessions_closed_immutable
         BEFORE UPDATE ON cash_sessions
         WHEN OLD.closed_at IS NOT NULL
         BEGIN SELECT RAISE(ABORT, 'closed cash session is immutable'); END''',
      '''CREATE TRIGGER IF NOT EXISTS cash_sessions_no_delete
         BEFORE DELETE ON cash_sessions
         BEGIN SELECT RAISE(ABORT, 'cash sessions cannot be deleted'); END''',
      // Cash movement sign must match type
      '''CREATE TRIGGER IF NOT EXISTS cash_movements_sign_check
         BEFORE INSERT ON cash_movements
         WHEN (
           (NEW.type IN ('SALE','COLLECTION','CASH_IN','EXPENSE_VOID') AND NEW.amount_centavos <= 0)
           OR (NEW.type IN ('REFUND','EXPENSE','PURCHASE','WITHDRAWAL') AND NEW.amount_centavos >= 0)
         )
         BEGIN SELECT RAISE(ABORT, 'cash movement sign does not match type'); END''',
      // Notes required for withdrawals and adjustments
      '''CREATE TRIGGER IF NOT EXISTS cash_movements_note_required
         BEFORE INSERT ON cash_movements
         WHEN NEW.type IN ('ADJUSTMENT','WITHDRAWAL')
           AND (NEW.note IS NULL OR trim(NEW.note) = '')
         BEGIN SELECT RAISE(ABORT, 'note is required'); END''',
      // Reasons required for adjustments, damage, expiry, reversals
      '''CREATE TRIGGER IF NOT EXISTS inventory_movements_reason_required
         BEFORE INSERT ON inventory_movements
         WHEN NEW.type IN ('ADJUSTMENT_IN','ADJUSTMENT_OUT','DAMAGED','EXPIRED','REVERSAL')
           AND (NEW.reason IS NULL OR trim(NEW.reason) = '')
         BEGIN SELECT RAISE(ABORT, 'reason is required'); END''',
    ];
    for (final s in statements) {
      await customStatement(s);
    }
  }

  static String _appendOnly(String table) =>
      '''
CREATE TRIGGER IF NOT EXISTS ${table}_no_update
BEFORE UPDATE ON $table
BEGIN SELECT RAISE(ABORT, '$table is append-only'); END;
CREATE TRIGGER IF NOT EXISTS ${table}_no_delete
BEFORE DELETE ON $table
BEGIN SELECT RAISE(ABORT, '$table is append-only'); END;
''';

  Future<Store?> currentStore() => (select(stores)..limit(1)).getSingleOrNull();

  Stream<Store?> watchStore() => (select(stores)..limit(1)).watchSingleOrNull();

  Future<String?> setting(String key) async {
    final row = await (select(
      appSettings,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<bool> boolSetting(String key, {bool defaultValue = false}) async {
    final raw = await setting(key);
    if (raw == null) return defaultValue;
    return raw == 'true';
  }

  Future<void> setSetting(String key, String value) async {
    final now = DateTime.now().toUtc();
    await into(appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: key, value: value, updatedAt: now),
    );
  }
}
