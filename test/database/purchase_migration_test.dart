import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/features/inventory/data/inventory_service.dart';
import 'package:tindify/features/pos/data/sales_service.dart';

import '../helpers/test_helpers.dart';

// Exact schema-v2 DDL for the two tables changed by schema v3 (also exported
// in drift_schemas/drift_schema_v2.json).
const _v2StockPurchasesDdl =
    'CREATE TABLE IF NOT EXISTS "stock_purchases" ("id" TEXT NOT NULL, '
    '"purchase_no" TEXT NOT NULL UNIQUE, "supplier_id" TEXT NULL REFERENCES '
    'suppliers (id) ON DELETE RESTRICT, "reference_no" TEXT NULL, '
    '"payment_method_id" TEXT NOT NULL REFERENCES payment_methods (id) '
    'ON DELETE RESTRICT, "total_cost_centavos" INTEGER NOT NULL, '
    '"occurred_at" INTEGER NOT NULL, "note" TEXT NULL, "created_at" INTEGER '
    'NOT NULL, "updated_at" INTEGER NOT NULL, PRIMARY KEY ("id"));';

const _v2StockPurchaseItemsDdl =
    'CREATE TABLE IF NOT EXISTS "stock_purchase_items" ("id" TEXT NOT NULL, '
    '"stock_purchase_id" TEXT NOT NULL REFERENCES stock_purchases (id) '
    'ON DELETE RESTRICT, "product_id" TEXT NOT NULL REFERENCES products (id) '
    'ON DELETE RESTRICT, "product_unit_id" TEXT NOT NULL REFERENCES '
    'product_units (id) ON DELETE RESTRICT, "base_qty" INTEGER NOT NULL CHECK '
    '(base_qty > 0), "total_cost_centavos" INTEGER NOT NULL CHECK '
    '(total_cost_centavos >= 0), "created_at" INTEGER NOT NULL, '
    'PRIMARY KEY ("id"));';

void main() {
  test(
    'v2 database migrates in place to v3 preserving all existing data',
    () async {
      final dir = await Directory.systemTemp.createTemp('tindify_mig_');
      final file = File(p.join(dir.path, 'store.sqlite'));
      var db = AppDatabase(NativeDatabase(file), debugChecks: true);
      var h = await TestHarness.create(db: db);
      await h.onboarded();
      final productId = await h.createSimpleProduct(
        name: 'Kopiko',
        priceCentavos: 1000,
        openingQty: 20,
        openingCostCentavos: 10000,
      );
      final m = await h.methods();
      final pu = await h.onlyUnitId(productId);
      await h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
          confirmedTotalCentavos: 2000,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: m.cashId,
              amountCentavos: 2000,
            ),
          ],
        ),
      );
      final supplierId = await h.inventory.createSupplier(
        name: 'Old Supplier',
        contact: '0917',
      );
      final purchaseId = await h.inventory.recordPurchase(
        supplierId: supplierId,
        referenceNo: 'OLD-REF',
        paymentMethodId: m.cashId,
        items: [
          PurchaseItemDraft(
            productId: productId,
            productUnitId: pu,
            baseQty: 5,
            totalCostCentavos: 3000,
          ),
        ],
      );

      final productBefore = await (db.select(
        db.products,
      )..where((t) => t.id.equals(productId))).getSingle();
      final saleBefore = await db.select(db.sales).getSingle();
      final saleItemBefore = await db.select(db.saleItems).getSingle();
      final movementsBefore = await (db.select(
        db.inventoryMovements,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      final purchaseBefore = await db.select(db.stockPurchases).getSingle();
      final itemBefore = await db.select(db.stockPurchaseItems).getSingle();
      final storeBefore = await db.currentStore();
      await db.close();

      // Downgrade the file to schema v2 with the same rows, then let Drift
      // migrate it back to v3.
      final raw = sqlite.sqlite3.open(file.path);
      raw.execute('PRAGMA foreign_keys = OFF');
      raw.execute('PRAGMA legacy_alter_table = ON');
      raw.execute('BEGIN');
      raw.execute('DROP TRIGGER IF EXISTS schema_migrations_no_update');
      raw.execute('DROP TRIGGER IF EXISTS schema_migrations_no_delete');
      raw.execute('UPDATE schema_migrations SET version = 2');
      raw.execute('DROP TABLE IF EXISTS supplier_product_aliases');
      raw.execute('DROP TABLE IF EXISTS receipt_drafts');
      raw.execute('DROP INDEX IF EXISTS stock_purchases_scan_session_unique');
      raw.execute('ALTER TABLE stock_purchases RENAME TO stock_purchases_v3');
      raw.execute(_v2StockPurchasesDdl);
      raw.execute(
        'INSERT INTO stock_purchases (id, purchase_no, supplier_id, '
        'reference_no, payment_method_id, total_cost_centavos, occurred_at, '
        'note, created_at, updated_at) SELECT id, purchase_no, supplier_id, '
        'reference_no, payment_method_id, total_cost_centavos, occurred_at, '
        'note, created_at, updated_at FROM stock_purchases_v3',
      );
      raw.execute('DROP TABLE stock_purchases_v3');
      raw.execute(
        'ALTER TABLE stock_purchase_items RENAME TO stock_purchase_items_v3',
      );
      raw.execute(_v2StockPurchaseItemsDdl);
      raw.execute(
        'INSERT INTO stock_purchase_items (id, stock_purchase_id, product_id, '
        'product_unit_id, base_qty, total_cost_centavos, created_at) SELECT '
        'id, stock_purchase_id, product_id, product_unit_id, base_qty, '
        'total_cost_centavos, created_at FROM stock_purchase_items_v3',
      );
      raw.execute('DROP TABLE stock_purchase_items_v3');
      raw.execute('COMMIT');
      raw.execute('PRAGMA legacy_alter_table = OFF');
      raw.execute('PRAGMA user_version = 2');
      raw.close();

      db = AppDatabase(NativeDatabase(file), debugChecks: true);
      h = await TestHarness.create(db: db);
      final storeAfter = await db.currentStore();
      expect(storeAfter!.id, storeBefore!.id);
      expect(storeAfter.name, storeBefore.name);

      final productAfter = await (db.select(
        db.products,
      )..where((t) => t.id.equals(productId))).getSingle();
      expect(productAfter.name, productBefore.name);
      expect(productAfter.onHandBaseQty, productBefore.onHandBaseQty);
      expect(
        productAfter.inventoryValueCentavos,
        productBefore.inventoryValueCentavos,
      );
      expect(
        productAfter.referenceCostCentavos,
        productBefore.referenceCostCentavos,
      );
      expect(
        productAfter.referenceCostBaseQty,
        productBefore.referenceCostBaseQty,
      );
      expect(productAfter.profitPercentBp, productBefore.profitPercentBp);

      final saleAfter = await (db.select(
        db.sales,
      )..where((t) => t.id.equals(saleBefore.id))).getSingle();
      expect(saleAfter.receiptNo, saleBefore.receiptNo);
      expect(saleAfter.totalCentavos, saleBefore.totalCentavos);
      expect(saleAfter.costCentavos, saleBefore.costCentavos);
      final saleItemAfter = await (db.select(
        db.saleItems,
      )..where((t) => t.id.equals(saleItemBefore.id))).getSingle();
      expect(saleItemAfter.netCentavos, saleItemBefore.netCentavos);
      expect(saleItemAfter.costCentavos, saleItemBefore.costCentavos);

      final movementsAfter = await (db.select(
        db.inventoryMovements,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      expect(movementsAfter.length, movementsBefore.length);
      for (var i = 0; i < movementsBefore.length; i++) {
        expect(movementsAfter[i].id, movementsBefore[i].id);
        expect(movementsAfter[i].type, movementsBefore[i].type);
        expect(movementsAfter[i].qtyDeltaBase, movementsBefore[i].qtyDeltaBase);
        expect(
          movementsAfter[i].valueDeltaCentavos,
          movementsBefore[i].valueDeltaCentavos,
        );
        expect(movementsAfter[i].onHandAfter, movementsBefore[i].onHandAfter);
      }

      final purchaseAfter = await db.select(db.stockPurchases).getSingle();
      expect(purchaseAfter.id, purchaseBefore.id);
      expect(purchaseAfter.purchaseNo, purchaseBefore.purchaseNo);
      expect(purchaseAfter.referenceNo, purchaseBefore.referenceNo);
      expect(purchaseAfter.supplierId, supplierId);
      expect(purchaseAfter.paymentMethodId, purchaseBefore.paymentMethodId);
      expect(purchaseAfter.totalCostCentavos, purchaseBefore.totalCostCentavos);
      expect(purchaseAfter.note, purchaseBefore.note);
      expect(purchaseAfter.scanSessionId, isNull);
      expect(purchaseAfter.supplierName, isNull);
      expect(purchaseAfter.receiptDate, isNull);
      expect(purchaseAfter.printedTotalCentavos, isNull);
      expect(purchaseAfter.imagePath, isNull);

      final itemAfter = await db.select(db.stockPurchaseItems).getSingle();
      expect(itemAfter.id, itemBefore.id);
      expect(itemAfter.stockPurchaseId, purchaseId);
      expect(itemAfter.productId, productId);
      expect(itemAfter.productUnitId, pu);
      expect(itemAfter.baseQty, 5);
      expect(itemAfter.totalCostCentavos, 3000);
      expect(itemAfter.createdAt, itemBefore.createdAt);
      expect(itemAfter.description, isNull);
      expect(itemAfter.receiptQuantity, isNull);
      expect(itemAfter.packSize, 1);
      expect(itemAfter.allocatedAdjustmentCentavos, 0);
      expect(itemAfter.netLineCostCentavos, isNull);
      expect(itemAfter.purchaseUnitCostCentavos, isNull);
      expect(itemAfter.skipped, isFalse);

      final migrations =
          (await db.select(db.schemaMigrations).get())
              .map((m) => m.version)
              .toList()
            ..sort();
      expect(migrations, [2, 3]);
      final userVersion = await db
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(userVersion.data.values.single, 3);

      // New tables exist and are usable after the migration.
      expect(await db.select(db.receiptDrafts).get(), isEmpty);
      expect(await db.select(db.supplierProductAliases).get(), isEmpty);

      await db.close();
      await dir.delete(recursive: true);
    },
  );
}
