import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';

class ReportSummary {
  const ReportSummary({
    required this.grossSalesCentavos,
    required this.discountsCentavos,
    required this.returnsCentavos,
    required this.netSalesCentavos,
    required this.cogsCentavos,
    required this.grossProfitCentavos,
    required this.operatingExpensesCentavos,
    required this.inventoryLossesCentavos,
    required this.estimatedNetProfitCentavos,
    required this.transactionCount,
    required this.cashCollectedCentavos,
    required this.receivablesCentavos,
    required this.inventoryValueCentavos,
  });

  final int grossSalesCentavos;
  final int discountsCentavos;
  final int returnsCentavos;
  final int netSalesCentavos;
  final int cogsCentavos;
  final int grossProfitCentavos;
  final int operatingExpensesCentavos;
  final int inventoryLossesCentavos;
  final int estimatedNetProfitCentavos;
  final int transactionCount;
  final int cashCollectedCentavos;
  final int receivablesCentavos;
  final int inventoryValueCentavos;
}

class BestSeller {
  const BestSeller({
    required this.productId,
    required this.productName,
    required this.netSalesCentavos,
    required this.netBaseQty,
  });
  final String productId;
  final String productName;
  final int netSalesCentavos;
  final int netBaseQty;
}

class ReportsService {
  ReportsService(this.db);

  final AppDatabase db;

  /// Implements financial-calculations §7 for a UTC period [start, end).
  Future<ReportSummary> summary({
    required DateTime startUtc,
    required DateTime endUtc,
  }) async {
    final start = startUtc.toUtc();
    final end = endUtc.toUtc();

    final sales =
        await (db.select(db.sales)..where(
              (t) =>
                  t.occurredAt.isBiggerOrEqualValue(
                    start.millisecondsSinceEpoch,
                  ) &
                  t.occurredAt.isSmallerThanValue(end.millisecondsSinceEpoch),
            ))
            .get();
    final saleIds = sales.map((s) => s.id).toList();
    var grossSales = 0;
    var discounts = 0;
    var salesCogs = 0;
    final saleItemById = <String, SaleItem>{};
    if (saleIds.isNotEmpty) {
      final items = await (db.select(
        db.saleItems,
      )..where((t) => t.saleId.isIn(saleIds))).get();
      for (final item in items) {
        saleItemById[item.id] = item;
        grossSales += item.grossCentavos;
        discounts +=
            item.lineDiscountCentavos + item.orderDiscountAllocCentavos;
        salesCogs += item.costCentavos;
      }
    }

    final returnsInPeriod =
        await (db.select(db.saleReturns)..where(
              (t) =>
                  t.occurredAt.isBiggerOrEqualValue(
                    start.millisecondsSinceEpoch,
                  ) &
                  t.occurredAt.isSmallerThanValue(end.millisecondsSinceEpoch),
            ))
            .get();
    final returnIds = returnsInPeriod.map((r) => r.id).toList();
    var returnsTotal = 0;
    for (final r in returnsInPeriod) {
      returnsTotal += r.refundTotalCentavos;
    }
    var resellableCostBack = 0;
    var discardedCostBack = 0;
    if (returnIds.isNotEmpty) {
      final returnItems = await (db.select(
        db.saleReturnItems,
      )..where((t) => t.saleReturnId.isIn(returnIds))).get();
      for (final item in returnItems) {
        if (item.disposition == 'RESTOCK') {
          resellableCostBack += item.costBackCentavos;
        } else {
          discardedCostBack += item.costBackCentavos;
        }
      }
    }

    final expensesInPeriod =
        await (db.select(db.expenses)..where(
              (t) =>
                  t.occurredAt.isBiggerOrEqualValue(
                    start.millisecondsSinceEpoch,
                  ) &
                  t.occurredAt.isSmallerThanValue(end.millisecondsSinceEpoch) &
                  t.voidedAt.isNull(),
            ))
            .get();
    final operatingExpenses = expensesInPeriod.fold<int>(
      0,
      (a, e) => a + e.amountCentavos,
    );

    final movementsInPeriod =
        await (db.select(db.inventoryMovements)..where(
              (t) =>
                  t.occurredAt.isBiggerOrEqualValue(
                    start.millisecondsSinceEpoch,
                  ) &
                  t.occurredAt.isSmallerThanValue(end.millisecondsSinceEpoch),
            ))
            .get();
    var inventoryLosses = 0;
    for (final m in movementsInPeriod) {
      if (m.type == 'DAMAGED' ||
          m.type == 'EXPIRED' ||
          m.type == 'ADJUSTMENT_OUT') {
        inventoryLosses += -m.valueDeltaCentavos;
      } else if (m.type == 'ADJUSTMENT_IN') {
        inventoryLosses -= m.valueDeltaCentavos;
      }
    }
    inventoryLosses += discardedCostBack;

    final netSales = grossSales - discounts - returnsTotal;
    final cogs = salesCogs - resellableCostBack;
    final grossProfit = netSales - cogs;
    final netProfit = grossProfit - operatingExpenses - inventoryLosses;

    final cashMovements =
        await (db.select(db.cashMovements)..where(
              (t) =>
                  t.occurredAt.isBiggerOrEqualValue(
                    start.millisecondsSinceEpoch,
                  ) &
                  t.occurredAt.isSmallerThanValue(end.millisecondsSinceEpoch) &
                  t.type.isIn(const ['SALE', 'COLLECTION']),
            ))
            .get();
    final cashCollected = cashMovements.fold<int>(
      0,
      (a, m) => a + m.amountCentavos,
    );

    final customers = await (db.select(
      db.customers,
    )..where((t) => t.archivedAt.isNull())).get();
    final receivables = customers.fold<int>(
      0,
      (a, c) => a + (c.balanceCentavos > 0 ? c.balanceCentavos : 0),
    );

    final products = await (db.select(
      db.products,
    )..where((t) => t.archivedAt.isNull())).get();
    final inventoryValue = products
        .where((p) => p.onHandBaseQty > 0)
        .fold<int>(0, (a, p) => a + p.inventoryValueCentavos);

    return ReportSummary(
      grossSalesCentavos: grossSales,
      discountsCentavos: discounts,
      returnsCentavos: returnsTotal,
      netSalesCentavos: netSales,
      cogsCentavos: cogs,
      grossProfitCentavos: grossProfit,
      operatingExpensesCentavos: operatingExpenses,
      inventoryLossesCentavos: inventoryLosses,
      estimatedNetProfitCentavos: netProfit,
      transactionCount: sales.length,
      cashCollectedCentavos: cashCollected,
      receivablesCentavos: receivables,
      inventoryValueCentavos: inventoryValue,
    );
  }

  /// Best sellers ranked by net sales in [startUtc, endUtc), net of returns (§7.2).
  Future<List<BestSeller>> bestSellers({
    required DateTime startUtc,
    required DateTime endUtc,
  }) async {
    final start = startUtc.toUtc();
    final end = endUtc.toUtc();
    final sales =
        await (db.select(db.sales)..where(
              (t) =>
                  t.occurredAt.isBiggerOrEqualValue(
                    start.millisecondsSinceEpoch,
                  ) &
                  t.occurredAt.isSmallerThanValue(end.millisecondsSinceEpoch),
            ))
            .get();
    final saleIds = sales.map((s) => s.id).toList();
    final names = <String, String>{};
    final netSales = <String, int>{};
    final netQty = <String, int>{};
    final itemById = <String, SaleItem>{};
    if (saleIds.isNotEmpty) {
      final items = await (db.select(
        db.saleItems,
      )..where((t) => t.saleId.isIn(saleIds))).get();
      for (final item in items) {
        itemById[item.id] = item;
        names[item.productId] = item.productName;
        netSales[item.productId] =
            (netSales[item.productId] ?? 0) + item.netCentavos;
        netQty[item.productId] = (netQty[item.productId] ?? 0) + item.baseQty;
      }
    }
    final returnsInPeriod =
        await (db.select(db.saleReturns)..where(
              (t) =>
                  t.occurredAt.isBiggerOrEqualValue(
                    start.millisecondsSinceEpoch,
                  ) &
                  t.occurredAt.isSmallerThanValue(end.millisecondsSinceEpoch),
            ))
            .get();
    final returnIds = returnsInPeriod.map((r) => r.id).toList();
    if (returnIds.isNotEmpty) {
      final returnItems = await (db.select(
        db.saleReturnItems,
      )..where((t) => t.saleReturnId.isIn(returnIds))).get();
      for (final r in returnItems) {
        final item = itemById[r.saleItemId];
        if (item == null) continue;
        netSales[item.productId] =
            (netSales[item.productId] ?? 0) - r.refundCentavos;
        netQty[item.productId] = (netQty[item.productId] ?? 0) - r.baseQty;
      }
    }
    final list =
        netSales.entries
            .map(
              (e) => BestSeller(
                productId: e.key,
                productName: names[e.key] ?? '',
                netSalesCentavos: e.value,
                netBaseQty: netQty[e.key] ?? 0,
              ),
            )
            .toList()
          ..sort((a, b) => b.netSalesCentavos.compareTo(a.netSalesCentavos));
    return list;
  }

  /// Low stock: 0 < on_hand <= threshold (product or store default).
  Future<List<Product>> lowStockProducts() async {
    final store = await db.currentStore();
    final defaultThreshold = store?.defaultLowStockBaseQty ?? 0;
    final products = await (db.select(
      db.products,
    )..where((t) => t.archivedAt.isNull())).get();
    return products.where((p) {
      final threshold = p.lowStockBaseQty ?? defaultThreshold;
      return p.onHandBaseQty > 0 && p.onHandBaseQty <= threshold;
    }).toList();
  }

  /// Emits whenever data behind the summaries may have changed, so screens can
  /// reload without querying the database themselves.
  Stream<void> watchChanges() {
    return db
        .customSelect(
          'SELECT 1',
          readsFrom: {
            db.sales,
            db.saleItems,
            db.saleReturns,
            db.saleReturnItems,
            db.expenses,
            db.products,
            db.customers,
            db.cashMovements,
            db.inventoryMovements,
          },
        )
        .watch();
  }

  Future<List<Product>> outOfStockProducts() async {
    return (db.select(db.products)..where(
          (t) =>
              t.archivedAt.isNull() & t.onHandBaseQty.isSmallerOrEqualValue(0),
        ))
        .get();
  }
}
