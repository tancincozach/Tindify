import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/features/pos/data/pos_queries.dart';

import '../helpers/test_helpers.dart';

/// Sanity checks for the roadmap's performance targets: POS with 2,000+
/// products and reports over 12 months of data.
void main() {
  test('POS lists 2,000+ products and search stays fast', () async {
    final h = await TestHarness.create();
    await h.onboarded();
    final db = h.db;
    final piece = await h.unitId('piece');
    final now = DateTime.utc(2026, 1, 1);
    await db.batch((b) {
      for (var i = 0; i < 2000; i++) {
        b.insert(
          db.products,
          ProductsCompanion.insert(
            id: 'p$i',
            name: 'Product $i',
            referenceCostCentavos: const Value(100),
            referenceCostBaseQty: 1,
            createdAt: now,
            updatedAt: now,
          ),
        );
        b.insert(
          db.productUnits,
          ProductUnitsCompanion.insert(
            id: 'pu$i',
            productId: 'p$i',
            unitId: piece,
            factor: 1,
            priceCentavos: 100,
            isBase: const Value(true),
            isDefaultSale: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
    });
    final stopwatch = Stopwatch()..start();
    final units = await watchSellableUnits(db).first;
    final query = 'product 1999';
    final matches = units
        .where((u) => u.productName.toLowerCase().contains(query))
        .toList();
    stopwatch.stop();
    expect(units.length, 2000);
    expect(matches.single.productName, 'Product 1999');
    expect(
      stopwatch.elapsedMilliseconds,
      lessThan(5000),
      reason: 'POS query took ${stopwatch.elapsedMilliseconds}ms',
    );
    await db.close();
  });

  test('reports over 12 months stay fast and correct', () async {
    final h = await TestHarness.create();
    await h.onboarded();
    final db = h.db;
    final piece = await h.unitId('piece');
    final now = DateTime.utc(2026, 1, 1);
    await db.batch((b) {
      b.insert(
        db.products,
        ProductsCompanion.insert(
          id: 'p1',
          name: 'Product 1',
          referenceCostCentavos: const Value(100),
          referenceCostBaseQty: 1,
          createdAt: now,
          updatedAt: now,
        ),
      );
      b.insert(
        db.productUnits,
        ProductUnitsCompanion.insert(
          id: 'pu1',
          productId: 'p1',
          unitId: piece,
          factor: 1,
          priceCentavos: 1000,
          isBase: const Value(true),
          isDefaultSale: const Value(true),
          createdAt: now,
          updatedAt: now,
        ),
      );
    });
    final start = DateTime.utc(2025, 12, 1);
    await db.batch((b) {
      for (var i = 0; i < 1200; i++) {
        final occurred = start.add(Duration(hours: i * 7));
        final saleId = 'sale$i';
        b.insert(
          db.sales,
          SalesCompanion.insert(
            id: saleId,
            receiptNo: 'S-PERF-${i.toString().padLeft(5, '0')}',
            grossCentavos: 1000,
            lineDiscountCentavos: 0,
            orderDiscountCentavos: 0,
            totalCentavos: 1000,
            costCentavos: 600,
            occurredAt: occurred,
            createdAt: occurred,
          ),
        );
        b.insert(
          db.saleItems,
          SaleItemsCompanion.insert(
            id: 'item$i',
            saleId: saleId,
            lineNo: 1,
            productId: 'p1',
            productUnitId: 'pu1',
            productName: 'Product 1',
            unitName: 'piece',
            unitFactor: 1,
            baseQty: 1,
            unitPriceCentavos: 1000,
            grossCentavos: 1000,
            lineDiscountCentavos: 0,
            orderDiscountAllocCentavos: 0,
            netCentavos: 1000,
            costCentavos: 600,
            createdAt: occurred,
          ),
        );
      }
    });
    final stopwatch = Stopwatch()..start();
    final summary = await h.reports.summary(
      startUtc: start,
      endUtc: DateTime.utc(2027, 1, 1),
    );
    final best = await h.reports.bestSellers(
      startUtc: start,
      endUtc: DateTime.utc(2027, 1, 1),
    );
    stopwatch.stop();
    expect(summary.transactionCount, 1200);
    expect(summary.grossSalesCentavos, 1200000);
    expect(summary.cogsCentavos, 720000);
    expect(best.single.netSalesCentavos, 1200000);
    expect(
      stopwatch.elapsedMilliseconds,
      lessThan(5000),
      reason: 'Reports took ${stopwatch.elapsedMilliseconds}ms',
    );
    await db.close();
  });
}
