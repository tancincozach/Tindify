import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/errors/app_exception.dart';
import 'package:tindify/features/pos/data/sales_service.dart';
import 'package:tindify/features/products/data/catalog_service.dart';
import 'package:tindify/features/settings/data/pricing_settings_service.dart';

import '../helpers/test_helpers.dart';

void main() {
  late TestHarness h;
  late PricingSettingsService pricing;

  setUp(() async {
    h = await (await TestHarness.create()).onboarded();
    pricing = PricingSettingsService(h.db, h.ids, h.clock);
  });

  tearDown(() => h.db.close());

  test('a new store defaults to 3%', () async {
    expect(await pricing.defaultProfitBp(), 300);
    expect(await pricing.watchDefaultProfitBp().first, 300);
  });

  test('saving validates, persists and is audited', () async {
    await pricing.setDefaultProfitBp(550);
    expect(await pricing.defaultProfitBp(), 550);
    expect(await h.db.setting('pricing.default_profit_bp'), '550');
    final audit = await h.db.select(h.db.auditEvents).get();
    expect(
      audit.where((a) => a.entityId == 'pricing.default_profit_bp'),
      hasLength(1),
    );

    for (final bad in [-1, 100001]) {
      await expectLater(
        pricing.setDefaultProfitBp(bad),
        throwsA(isA<ValidationException>()),
      );
    }
    expect(await pricing.defaultProfitBp(), 550, reason: 'not persisted');
  });

  test('a corrupt stored value falls back to the 3% default', () async {
    await h.db.setSetting('pricing.default_profit_bp', 'garbage');
    expect(await pricing.defaultProfitBp(), 300);
    await h.db.setSetting('pricing.default_profit_bp', '-5');
    expect(await pricing.defaultProfitBp(), 300);
  });

  test('product-specific percentage is stored, kept and clearable', () async {
    final piece = await h.unitId('piece');
    final id = await h.catalog.createProduct(
      ProductDraft(
        name: 'Soap',
        referenceCostCentavos: 2000,
        referenceCostBaseQty: 1,
        profitPercentBp: 1000,
        units: [
          ProductUnitDraft(
            unitId: piece,
            factor: 1,
            priceCentavos: 2200,
            isBase: true,
            isDefaultSale: true,
          ),
        ],
      ),
    );
    Future<int?> bp() async => (await (h.db.select(
      h.db.products,
    )..where((t) => t.id.equals(id))).getSingle()).profitPercentBp;

    expect(await bp(), 1000);

    // Changing the store default never rewrites the product's own value.
    await pricing.setDefaultProfitBp(700);
    expect(await bp(), 1000);

    // Editing other fields leaves it alone (absent), Value(null) clears it.
    await h.catalog.updateProductBasics(
      id,
      name: 'Soap bar',
      referenceCostCentavos: 2000,
      referenceCostBaseQty: 1,
    );
    expect(await bp(), 1000);
    await h.catalog.updateProductBasics(
      id,
      name: 'Soap bar',
      referenceCostCentavos: 2000,
      referenceCostBaseQty: 1,
      profitPercentBp: const Value(null),
    );
    expect(await bp(), isNull);

    await expectLater(
      h.catalog.updateProductBasics(
        id,
        name: 'Soap bar',
        referenceCostCentavos: 2000,
        referenceCostBaseQty: 1,
        profitPercentBp: const Value(-1),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test(
    'changing the default leaves prices and historical sales untouched',
    () async {
      final productId = await h.createSimpleProduct();
      final m = await h.methods();
      final pu = await h.onlyUnitId(productId);
      await h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
          confirmedTotalCentavos: 1000,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: m.cashId,
              amountCentavos: 1000,
            ),
          ],
        ),
      );
      final unitsBefore = await h.db.select(h.db.productUnits).get();
      final productsBefore = await h.db.select(h.db.products).get();
      final salesBefore = await h.db.select(h.db.sales).get();
      final itemsBefore = await h.db.select(h.db.saleItems).get();

      await pricing.setDefaultProfitBp(2500);
      await pricing.setDefaultProfitBp(0);

      expect(await h.db.select(h.db.productUnits).get(), unitsBefore);
      expect(await h.db.select(h.db.products).get(), productsBefore);
      expect(await h.db.select(h.db.sales).get(), salesBefore);
      expect(await h.db.select(h.db.saleItems).get(), itemsBefore);
      expect(itemsBefore.single.unitPriceCentavos, 500);
    },
  );

  group('persistence across restarts and upgrades', () {
    late Directory dir;
    late String path;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('tindify_pricing_');
      path = p.join(dir.path, 'tindify.sqlite');
    });

    tearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    test('the saved default survives closing and reopening', () async {
      final db1 = AppDatabase(NativeDatabase(File(path)), debugChecks: true);
      final h1 = await (await TestHarness.create(db: db1)).onboarded();
      await PricingSettingsService(
        h1.db,
        h1.ids,
        h1.clock,
      ).setDefaultProfitBp(425);
      await db1.close();

      final db2 = AppDatabase(NativeDatabase(File(path)), debugChecks: true);
      final h2 = await TestHarness.create(db: db2);
      expect(
        await PricingSettingsService(h2.db, h2.ids, h2.clock).defaultProfitBp(),
        425,
      );
      await db2.close();
    });

    test('v1 database upgrades in place and keeps its data', () async {
      // Build a store at the current schema, then rewind it to v1 exactly as
      // a v1 app would have left it: no column, no setting, user_version 1.
      final db1 = AppDatabase(NativeDatabase(File(path)), debugChecks: true);
      final h1 = await (await TestHarness.create(db: db1)).onboarded();
      final productId = await h1.createSimpleProduct(
        name: 'Kopiko',
        priceCentavos: 1000,
        referenceCostCentavos: 800,
      );
      await db1.close();

      final raw = sqlite.sqlite3.open(path);
      raw.execute('DROP TRIGGER schema_migrations_no_update');
      raw.execute('DROP TRIGGER schema_migrations_no_delete');
      raw.execute('UPDATE schema_migrations SET version = 1');
      raw.execute(
        "DELETE FROM app_settings WHERE key = 'pricing.default_profit_bp'",
      );
      raw.execute('ALTER TABLE products DROP COLUMN profit_percent_bp');
      raw.execute('PRAGMA user_version = 1');
      raw.close();

      final db2 = AppDatabase(NativeDatabase(File(path)), debugChecks: true);
      final product = await (db2.select(
        db2.products,
      )..where((t) => t.id.equals(productId))).getSingle();
      expect(product.name, 'Kopiko');
      expect(product.referenceCostCentavos, 800);
      expect(product.profitPercentBp, isNull, reason: 'uses store default');
      final unit = await (db2.select(
        db2.productUnits,
      )..where((t) => t.productId.equals(productId))).getSingle();
      expect(unit.priceCentavos, 1000, reason: 'prices untouched');
      expect(await db2.setting('pricing.default_profit_bp'), '300');
      final versions =
          (await db2.select(db2.schemaMigrations).get())
              .map((m) => m.version)
              .toList()
            ..sort();
      expect(versions, [1, 2, 3]);
      final userVersion = await db2
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(userVersion.data.values.single, 3);
      // The new column's range check is enforced after upgrading too.
      await expectLater(
        db2.customStatement('UPDATE products SET profit_percent_bp = 100001'),
        throwsA(anything),
      );
      await db2.close();
    });
  });
}
