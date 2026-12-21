import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/features/products/data/catalog_service.dart';

import '../helpers/test_helpers.dart';

void main() {
  late TestHarness h;
  late AppDatabase db;

  setUp(() async {
    h = await TestHarness.create();
    db = h.db;
    await h.onboarded();
  });

  tearDown(() async {
    await db.close();
  });

  test('seeds are present after create', () async {
    expect((await db.select(db.units).get()).length, 9);
    final methods = await db.select(db.paymentMethods).get();
    expect(methods.map((m) => m.kind).toSet(), {'cash', 'ewallet', 'credit'});
    expect((await db.select(db.expenseCategories).get()).length, 7);
    expect((await db.select(db.documentSequences).get()).length, 3);
    expect(await db.setting('inventory.allow_negative_stock'), 'false');
    expect(await db.setting('pos.allow_order_discount'), 'true');
    expect(await db.setting('security.pin_enabled'), 'false');
    expect(await db.setting('pricing.default_profit_bp'), '300');
    final migrations = await db.select(db.schemaMigrations).get();
    // A fresh install is created directly at the current schema version.
    expect(migrations.single.version, db.schemaVersion);
    expect(db.schemaVersion, 3);
  });

  test('foreign keys are enforced', () async {
    final piece = await h.unitId('piece');
    await expectLater(
      db
          .into(db.productUnits)
          .insert(
            ProductUnitsCompanion.insert(
              id: 'bad-pu',
              productId: 'missing-product',
              unitId: piece,
              factor: 1,
              priceCentavos: 100,
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('CHECK constraints reject bad enums and negative values', () async {
    await expectLater(
      db
          .into(db.units)
          .insert(
            UnitsCompanion.insert(
              id: 'bad-unit',
              name: 'weird',
              symbol: 'w',
              kind: 'bogus',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      db
          .into(db.paymentMethods)
          .insert(
            PaymentMethodsCompanion.insert(
              id: 'bad-pm',
              name: 'Crypto',
              kind: 'bogus',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
    final productId = await h.createSimpleProduct();
    await expectLater(
      (db.update(db.products)..where((t) => t.id.equals(productId))).write(
        const ProductsCompanion(inventoryValueCentavos: Value(-1)),
      ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('INV-14: second open cash session is rejected', () async {
    await expectLater(
      db
          .into(db.cashSessions)
          .insert(
            CashSessionsCompanion.insert(
              id: 'second-open',
              openedAt: DateTime.utc(2026),
              openingCashCentavos: 0,
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('INV-05: append-only ledger tables reject update and delete', () async {
    await h.createSimpleProduct();
    final movements = await db.select(db.inventoryMovements).get();
    final movement = movements.single;
    await expectLater(
      (db.update(db.inventoryMovements)..where((t) => t.id.equals(movement.id)))
          .write(const InventoryMovementsCompanion(reason: Value('tamper'))),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      (db.delete(
        db.inventoryMovements,
      )..where((t) => t.id.equals(movement.id))).go(),
      throwsA(isA<SqliteException>()),
    );

    final customerId = await h.customers.createCustomer(
      name: 'Mang Jose',
      openingBalanceCentavos: 1000,
    );
    final ledger = (await db.select(db.customerLedger).get()).single;
    await expectLater(
      (db.update(db.customerLedger)..where((t) => t.id.equals(ledger.id)))
          .write(const CustomerLedgerCompanion(amountCentavos: Value(1))),
      throwsA(isA<SqliteException>()),
    );
    expect(customerId, isNotEmpty);
  });

  test('closed cash session is immutable (INV-14)', () async {
    final session = await h.cash.openSession();
    await h.cash.closeSession(countedCashCentavos: 50000);
    await expectLater(
      (db.update(db.cashSessions)..where((t) => t.id.equals(session!.id)))
          .write(const CashSessionsCompanion(openingCashCentavos: Value(1))),
      throwsA(isA<SqliteException>()),
    );
  });

  test('cash movement sign and note triggers enforce constraints', () async {
    final session = await h.cash.openSession();
    await expectLater(
      db
          .into(db.cashMovements)
          .insert(
            CashMovementsCompanion.insert(
              id: 'bad-sign',
              cashSessionId: session!.id,
              type: 'SALE',
              amountCentavos: -100,
              occurredAt: DateTime.utc(2026),
              createdAt: DateTime.utc(2026),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      db
          .into(db.cashMovements)
          .insert(
            CashMovementsCompanion.insert(
              id: 'bad-sign-2',
              cashSessionId: session.id,
              type: 'WITHDRAWAL',
              amountCentavos: 100,
              note: const Value('x'),
              occurredAt: DateTime.utc(2026),
              createdAt: DateTime.utc(2026),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      db
          .into(db.cashMovements)
          .insert(
            CashMovementsCompanion.insert(
              id: 'no-note',
              cashSessionId: session.id,
              type: 'WITHDRAWAL',
              amountCentavos: -100,
              occurredAt: DateTime.utc(2026),
              createdAt: DateTime.utc(2026),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('inventory adjustment requires a reason', () async {
    final productId = await h.createSimpleProduct();
    await expectLater(
      db
          .into(db.inventoryMovements)
          .insert(
            InventoryMovementsCompanion.insert(
              id: 'no-reason',
              productId: productId,
              type: 'DAMAGED',
              qtyDeltaBase: -1,
              valueDeltaCentavos: -200,
              onHandAfter: 9,
              valueAfterCentavos: 1800,
              occurredAt: DateTime.utc(2026),
              createdAt: DateTime.utc(2026),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('partial unique indexes: active category names and SKUs', () async {
    final c1 = await h.catalog.createCategory('Snacks');
    await expectLater(h.catalog.createCategory('Snacks'), throwsA(anything));
    await h.catalog.archiveCategory(c1);
    await h.catalog.createCategory('Snacks');

    final piece = await h.unitId('piece');
    await h.catalog.createProduct(
      ProductDraft(
        name: 'A',
        sku: 'SKU-1',
        referenceCostCentavos: 100,
        referenceCostBaseQty: 1,
        units: [
          ProductUnitDraft(
            unitId: piece,
            factor: 1,
            priceCentavos: 100,
            isBase: true,
            isDefaultSale: true,
          ),
        ],
      ),
    );
    await expectLater(
      h.catalog.createProduct(
        ProductDraft(
          name: 'B',
          sku: 'SKU-1',
          referenceCostCentavos: 100,
          referenceCostBaseQty: 1,
          units: [
            ProductUnitDraft(
              unitId: piece,
              factor: 1,
              priceCentavos: 100,
              isBase: true,
              isDefaultSale: true,
            ),
          ],
        ),
      ),
      throwsA(anything),
    );
  });
}
