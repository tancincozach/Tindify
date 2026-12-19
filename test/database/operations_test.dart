import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/errors/app_exception.dart';
import 'package:tindify/core/time/manila_time.dart';
import 'package:tindify/features/inventory/data/inventory_service.dart';
import 'package:tindify/features/pos/data/pos_queries.dart';
import 'package:tindify/features/products/data/catalog_service.dart';
import 'package:tindify/features/pos/data/sales_service.dart';
import 'package:tindify/features/sales/data/sales_return_service.dart';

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

  Future<CheckoutResult> sell({
    required String productId,
    required int baseQty,
    required int price,
    String? customerId,
    List<PaymentAllocationRequest>? payments,
    int orderDiscountCentavos = 0,
    int lineDiscountCentavos = 0,
  }) async {
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    final total =
        price * baseQty - lineDiscountCentavos - orderDiscountCentavos;
    return h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [
          CheckoutLineRequest(
            productUnitId: pu,
            baseQty: baseQty,
            lineDiscountCentavos: lineDiscountCentavos,
          ),
        ],
        orderDiscountCentavos: orderDiscountCentavos,
        confirmedTotalCentavos: total,
        customerId: customerId,
        payments:
            payments ??
            [
              PaymentAllocationRequest(
                paymentMethodId: m.cashId,
                amountCentavos: total,
              ),
            ],
      ),
    );
  }

  test(
    'INV-15: partial returns restock/discard with cumulative rounding',
    () async {
      final productId = await h.createSimpleProduct(
        priceCentavos: 100,
        openingQty: 10,
        openingCostCentavos: 5000,
      );
      final m = await h.methods();
      final sale = await sell(
        productId: productId,
        baseQty: 3,
        price: 100,
        lineDiscountCentavos: 1,
      );
      final item = (await db.select(db.saleItems).get()).single;
      final productAfterSale = (await db.select(db.products).get()).single;
      expect(productAfterSale.onHandBaseQty, 7);

      // Return 1: restock, cash refund.
      final r1 = await h.returns.createReturn(
        returnId: h.ids.next(),
        saleId: sale.saleId,
        reason: 'Undamaged',
        refundPaymentMethodId: m.cashId,
        lines: [
          ReturnLineRequest(
            saleItemId: item.id,
            baseQty: 1,
            disposition: 'RESTOCK',
          ),
        ],
      );
      expect(r1.refundTotalCentavos, 100);
      expect((await db.select(db.products).get()).single.onHandBaseQty, 8);

      // Return 2: discard, cash refund.
      final r2 = await h.returns.createReturn(
        returnId: h.ids.next(),
        saleId: sale.saleId,
        reason: 'Damaged',
        refundPaymentMethodId: m.cashId,
        lines: [
          ReturnLineRequest(
            saleItemId: item.id,
            baseQty: 1,
            disposition: 'DISCARD',
          ),
        ],
      );
      expect(r2.refundTotalCentavos, 99);
      expect((await db.select(db.products).get()).single.onHandBaseQty, 8);

      // Return 3: restock, completes the line.
      final r3 = await h.returns.createReturn(
        returnId: h.ids.next(),
        saleId: sale.saleId,
        reason: 'Rest',
        refundPaymentMethodId: m.cashId,
        lines: [
          ReturnLineRequest(
            saleItemId: item.id,
            baseQty: 1,
            disposition: 'RESTOCK',
          ),
        ],
      );
      expect(r3.refundTotalCentavos, 100);
      expect(
        r1.refundTotalCentavos +
            r2.refundTotalCentavos +
            r3.refundTotalCentavos,
        item.netCentavos,
      );
      final returnItems = await db.select(db.saleReturnItems).get();
      expect(
        returnItems.fold<int>(0, (a, r) => a + r.costBackCentavos),
        item.costCentavos,
      );
      expect((await db.select(db.products).get()).single.onHandBaseQty, 9);

      // Second return item for discard did not create a SALE_RETURN movement.
      final returnMovements = await (db.select(
        db.inventoryMovements,
      )..where((t) => t.type.equals('SALE_RETURN'))).get();
      expect(returnMovements.length, 2);

      // Cash refunds created REFUND movements.
      final refunds = await (db.select(
        db.cashMovements,
      )..where((t) => t.type.equals('REFUND'))).get();
      expect(refunds.length, 3);

      // INV-15: cannot return more than sold.
      await expectLater(
        h.returns.createReturn(
          returnId: h.ids.next(),
          saleId: sale.saleId,
          reason: 'Again',
          refundPaymentMethodId: m.cashId,
          lines: [
            ReturnLineRequest(
              saleItemId: item.id,
              baseQty: 1,
              disposition: 'RESTOCK',
            ),
          ],
        ),
        throwsA(isA<BusinessRuleException>()),
      );
    },
  );

  test('return idempotency returns existing return', () async {
    final productId = await h.createSimpleProduct();
    final sale = await sell(productId: productId, baseQty: 2, price: 500);
    final item = (await db.select(db.saleItems).get()).single;
    final m = await h.methods();
    final returnId = h.ids.next();
    final a = await h.returns.createReturn(
      returnId: returnId,
      saleId: sale.saleId,
      reason: 'x',
      refundPaymentMethodId: m.cashId,
      lines: [
        ReturnLineRequest(
          saleItemId: item.id,
          baseQty: 1,
          disposition: 'RESTOCK',
        ),
      ],
    );
    final b = await h.returns.createReturn(
      returnId: returnId,
      saleId: sale.saleId,
      reason: 'x',
      refundPaymentMethodId: m.cashId,
      lines: [
        ReturnLineRequest(
          saleItemId: item.id,
          baseQty: 1,
          disposition: 'RESTOCK',
        ),
      ],
    );
    expect(b.returnNo, a.returnNo);
    expect((await db.select(db.saleReturns).get()).length, 1);
    expect((await db.select(db.saleReturnItems).get()).length, 1);
  });

  test(
    'credit return reduces utang first, remainder refunded in cash',
    () async {
      final productId = await h.createSimpleProduct();
      final m = await h.methods();
      final customerId = await h.customers.createCustomer(name: 'Mang Jose');
      final sale = await sell(
        productId: productId,
        baseQty: 2,
        price: 500,
        customerId: customerId,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.cashId,
            amountCentavos: 400,
          ),
          PaymentAllocationRequest(
            paymentMethodId: m.creditId,
            amountCentavos: 600,
          ),
        ],
      );
      final item = (await db.select(db.saleItems).get()).single;
      expect((await db.select(db.customers).get()).single.balanceCentavos, 600);

      final partial = await h.returns.createReturn(
        returnId: h.ids.next(),
        saleId: sale.saleId,
        reason: 'partial',
        refundPaymentMethodId: m.cashId,
        lines: [
          ReturnLineRequest(
            saleItemId: item.id,
            baseQty: 1,
            disposition: 'RESTOCK',
          ),
        ],
      );
      // Refund 500 reduces utang only, no cash refund (remainder 0).
      expect(partial.creditAppliedCentavos, 500);
      expect(partial.remainderCentavos, 0);
      expect((await db.select(db.customers).get()).single.balanceCentavos, 100);

      final rest = await h.returns.createReturn(
        returnId: h.ids.next(),
        saleId: sale.saleId,
        reason: 'rest',
        refundPaymentMethodId: m.cashId,
        lines: [
          ReturnLineRequest(
            saleItemId: item.id,
            baseQty: 1,
            disposition: 'DISCARD',
          ),
        ],
      );
      // Refund 500: 100 clears utang, 400 cash refund.
      expect(rest.creditAppliedCentavos, 100);
      expect(rest.remainderCentavos, 400);
      expect((await db.select(db.customers).get()).single.balanceCentavos, 0);
      final refund = await (db.select(
        db.cashMovements,
      )..where((t) => t.type.equals('REFUND'))).get();
      expect(refund.single.amountCentavos, -400);
    },
  );

  test(
    'INV-11: collect payment updates ledger/cache and cash drawer',
    () async {
      final customerId = await h.customers.createCustomer(
        name: 'Mang Jose',
        openingBalanceCentavos: 1000,
      );
      final m = await h.methods();
      await h.customers.collectPayment(
        customerId: customerId,
        amountCentavos: 400,
        paymentMethodId: m.cashId,
      );
      expect((await db.select(db.customers).get()).single.balanceCentavos, 600);
      final ledger = await (db.select(
        db.customerLedger,
      )..orderBy([(t) => OrderingTerm.asc(t.occurredAt)])).get();
      expect(ledger.last.type, 'PAYMENT');
      expect(ledger.last.amountCentavos, -400);
      expect(ledger.last.balanceAfterCentavos, 600);
      final collection = await (db.select(
        db.cashMovements,
      )..where((t) => t.type.equals('COLLECTION'))).getSingle();
      expect(collection.amountCentavos, 400);

      // GCash collection does not touch cash.
      await h.customers.collectPayment(
        customerId: customerId,
        amountCentavos: 100,
        paymentMethodId: m.gcashId,
      );
      expect(
        (await (db.select(
          db.cashMovements,
        )..where((t) => t.type.equals('COLLECTION'))).get()).length,
        1,
      );

      // Cannot collect more than balance.
      await expectLater(
        h.customers.collectPayment(
          customerId: customerId,
          amountCentavos: 1000,
          paymentMethodId: m.cashId,
        ),
        throwsA(isA<BusinessRuleException>()),
      );
    },
  );

  test('archive customer blocked while balance is non-zero', () async {
    final customerId = await h.customers.createCustomer(
      name: 'Mang Jose',
      openingBalanceCentavos: 100,
    );
    await expectLater(
      h.customers.archiveCustomer(customerId),
      throwsA(isA<BusinessRuleException>()),
    );
    final m = await h.methods();
    await h.customers.collectPayment(
      customerId: customerId,
      amountCentavos: 100,
      paymentMethodId: m.gcashId,
    );
    await h.customers.archiveCustomer(customerId);
    final customer = (await db.select(db.customers).get()).single;
    expect(customer.archivedAt, isNotNull);
  });

  test('customer adjustment requires reason and updates balance', () async {
    final customerId = await h.customers.createCustomer(
      name: 'Mang Jose',
      openingBalanceCentavos: 500,
    );
    await expectLater(
      h.customers.adjustBalance(
        customerId: customerId,
        amountCentavos: 100,
        note: ' ',
      ),
      throwsA(isA<ValidationException>()),
    );
    await h.customers.adjustBalance(
      customerId: customerId,
      amountCentavos: -200,
      note: 'Goodwill',
    );
    expect((await db.select(db.customers).get()).single.balanceCentavos, 300);
    final adjustment = await (db.select(
      db.customerLedger,
    )..where((t) => t.type.equals('ADJUSTMENT'))).getSingle();
    expect(adjustment.note, 'Goodwill');
  });

  test(
    'INV-14: voiding cash expense posts reversal to current session',
    () async {
      final categories = await db.select(db.expenseCategories).get();
      final m = await h.methods();
      final expenseId = await h.expenses.recordExpense(
        expenseCategoryId: categories.first.id,
        description: 'Electric bill',
        amountCentavos: 20000,
        paymentMethodId: m.cashId,
      );
      final firstSession = await h.cash.openSession();
      final expenseMovement = await (db.select(
        db.cashMovements,
      )..where((t) => t.type.equals('EXPENSE'))).getSingle();
      expect(expenseMovement.amountCentavos, -20000);
      expect(expenseMovement.cashSessionId, firstSession!.id);

      await h.cash.closeSession(countedCashCentavos: 30000);
      await h.expenses.voidExpense(expenseId: expenseId, reason: 'Wrong entry');
      final voidMovement = await (db.select(
        db.cashMovements,
      )..where((t) => t.type.equals('EXPENSE_VOID'))).getSingle();
      expect(voidMovement.amountCentavos, 20000);
      expect(voidMovement.cashSessionId, isNot(firstSession.id));
      final onlyOpen = await h.cash.openSession();
      expect(voidMovement.cashSessionId, onlyOpen!.id);
      final expense = (await db.select(db.expenses).get()).single;
      expect(expense.voidedAt, isNotNull);
      expect(expense.voidReason, 'Wrong entry');

      await expectLater(
        h.expenses.voidExpense(expenseId: expenseId, reason: 'again'),
        throwsA(isA<ConflictException>()),
      );
    },
  );

  test('expense cannot be paid on credit', () async {
    final categories = await db.select(db.expenseCategories).get();
    final m = await h.methods();
    await expectLater(
      h.expenses.recordExpense(
        expenseCategoryId: categories.first.id,
        description: 'x',
        amountCentavos: 100,
        paymentMethodId: m.creditId,
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('restock updates cost pool, reference cost and cash drawer', () async {
    final productId = await h.createSimpleProduct(
      openingQty: 10,
      openingCostCentavos: 2000,
    );
    final pu = await h.onlyUnitId(productId);
    final m = await h.methods();
    final purchaseId = await h.inventory.recordPurchase(
      paymentMethodId: m.cashId,
      referenceNo: 'OR-123',
      items: [
        PurchaseItemDraft(
          productId: productId,
          productUnitId: pu,
          baseQty: 10,
          totalCostCentavos: 5000,
        ),
      ],
    );
    final product = (await db.select(db.products).get()).single;
    expect(product.onHandBaseQty, 20);
    expect(product.inventoryValueCentavos, 7000);
    expect(product.referenceCostCentavos, 5000);
    expect(product.referenceCostBaseQty, 10);
    final purchase = (await db.select(db.stockPurchases).get()).single;
    expect(purchase.purchaseNo, 'P-000001');
    expect(purchase.totalCostCentavos, 5000);
    expect(purchase.id, purchaseId);
    final movement = await (db.select(
      db.inventoryMovements,
    )..where((t) => t.type.equals('PURCHASE'))).getSingle();
    expect(movement.qtyDeltaBase, 10);
    expect(movement.valueDeltaCentavos, 5000);
    final cashMove = await (db.select(
      db.cashMovements,
    )..where((t) => t.type.equals('PURCHASE'))).getSingle();
    expect(cashMove.amountCentavos, -5000);
  });

  test('adjustments, count and reversal preserve INV-04', () async {
    final productId = await h.createSimpleProduct(
      openingQty: 10,
      openingCostCentavos: 2000,
    );
    await h.inventory.adjustStock(
      productId: productId,
      type: 'DAMAGED',
      baseQty: 2,
      reason: 'Broken',
    );
    expect((await db.select(db.products).get()).single.onHandBaseQty, 8);
    await h.inventory.countStock(productId: productId, countedBaseQty: 6);
    expect((await db.select(db.products).get()).single.onHandBaseQty, 6);
    final beforeReverse = await db.select(db.products).get();
    final movements = await db.select(db.inventoryMovements).get();
    final damaged = movements.firstWhere((m) => m.type == 'DAMAGED');
    await h.inventory.reverseMovement(movementId: damaged.id, reason: 'Oops');
    final after = (await db.select(db.products).get()).single;
    expect(after.onHandBaseQty, beforeReverse.single.onHandBaseQty + 2);
    final reversal = await (db.select(
      db.inventoryMovements,
    )..where((t) => t.type.equals('REVERSAL'))).getSingle();
    expect(reversal.qtyDeltaBase, 2);
    expect(reversal.reversesMovementId, damaged.id);
    // Sum of movements equals cache (INV-04).
    final all = await db.select(db.inventoryMovements).get();
    expect(all.fold<int>(0, (a, m) => a + m.qtyDeltaBase), after.onHandBaseQty);
    expect(
      all.fold<int>(0, (a, m) => a + m.valueDeltaCentavos),
      after.inventoryValueCentavos,
    );
  });

  test(
    'reports implement financial-calculations §7 hand-worked scenario',
    () async {
      final productId = await h.createSimpleProduct(
        name: 'Rice',
        priceCentavos: 1000,
        openingQty: 20,
        openingCostCentavos: 10000,
      );
      final m = await h.methods();
      final sale = await sell(productId: productId, baseQty: 5, price: 1000);
      final item = (await db.select(db.saleItems).get()).single;
      await h.returns.createReturn(
        returnId: h.ids.next(),
        saleId: sale.saleId,
        reason: 'ok',
        refundPaymentMethodId: m.cashId,
        lines: [
          ReturnLineRequest(
            saleItemId: item.id,
            baseQty: 1,
            disposition: 'RESTOCK',
          ),
        ],
      );
      final categories = await db.select(db.expenseCategories).get();
      await h.expenses.recordExpense(
        expenseCategoryId: categories.first.id,
        description: 'Power',
        amountCentavos: 300,
        paymentMethodId: m.cashId,
      );
      await h.inventory.adjustStock(
        productId: productId,
        type: 'DAMAGED',
        baseQty: 1,
        reason: 'spoiled',
      );
      final now = h.clock.now().toUtc();
      final summary = await h.reports.summary(
        startUtc: startOfManilaDay(now),
        endUtc: startOfNextManilaDay(now),
      );
      expect(summary.grossSalesCentavos, 5000);
      expect(summary.discountsCentavos, 0);
      expect(summary.returnsCentavos, 1000);
      expect(summary.netSalesCentavos, 4000);
      expect(summary.cogsCentavos, 2000); // 2500 - 500 resellable return
      expect(summary.grossProfitCentavos, 2000);
      expect(summary.operatingExpensesCentavos, 300);
      expect(summary.inventoryLossesCentavos, 500);
      expect(summary.estimatedNetProfitCentavos, 1200);
      expect(summary.transactionCount, 1);
      expect(summary.cashCollectedCentavos, 5000);
      expect(summary.receivablesCentavos, 0);
      expect(summary.inventoryValueCentavos, 7500);

      final best = await h.reports.bestSellers(
        startUtc: startOfManilaDay(now),
        endUtc: startOfNextManilaDay(now),
      );
      expect(best.single.netSalesCentavos, 4000);
      expect(best.single.netBaseQty, 4);

      // Period outside the day returns zeros.
      final tomorrow = now.add(const Duration(days: 1));
      final empty = await h.reports.summary(
        startUtc: startOfManilaDay(tomorrow),
        endUtc: startOfNextManilaDay(tomorrow),
      );
      expect(empty.grossSalesCentavos, 0);
      expect(empty.netSalesCentavos, 0);
    },
  );

  test(
    'low-stock and out-of-stock lists use store default and product threshold',
    () async {
      await h.createSimpleProduct(name: 'Low', openingQty: 3, lowStock: 5);
      await h.createSimpleProduct(name: 'DefaultLow', openingQty: 4);
      await h.createSimpleProduct(name: 'Out', openingQty: 0);
      await h.createSimpleProduct(name: 'Okay', openingQty: 10);
      final low = await h.reports.lowStockProducts();
      expect(low.map((p) => p.name).toSet(), {'Low', 'DefaultLow'});
      final out = await h.reports.outOfStockProducts();
      expect(out.map((p) => p.name).toSet(), {'Out'});
    },
  );

  test('pos.allow_order_discount=false rejects order discounts', () async {
    final productId = await h.createSimpleProduct();
    final pu = await h.onlyUnitId(productId);
    final m = await h.methods();
    await db.setSetting('pos.allow_order_discount', 'false');
    await expectLater(
      h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
          orderDiscountCentavos: 100,
          confirmedTotalCentavos: 900,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: m.cashId,
              amountCentavos: 900,
            ),
          ],
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test(
    'cache rebuild restores product and customer caches from ledgers',
    () async {
      final productId = await h.createSimpleProduct(
        openingQty: 10,
        openingCostCentavos: 2000,
      );
      final customerId = await h.customers.createCustomer(
        name: 'Mang Jose',
        openingBalanceCentavos: 500,
      );
      // Corrupt caches directly.
      await (db.update(
        db.products,
      )..where((t) => t.id.equals(productId))).write(
        const ProductsCompanion(
          onHandBaseQty: Value(999),
          inventoryValueCentavos: Value(123),
        ),
      );
      await (db.update(db.customers)..where((t) => t.id.equals(customerId)))
          .write(const CustomersCompanion(balanceCentavos: Value(999)));
      await h.inventory.rebuildInventoryCaches();
      await h.customers.rebuildBalances();
      final product = (await db.select(db.products).get()).single;
      expect(product.onHandBaseQty, 10);
      expect(product.inventoryValueCentavos, 2000);
      final customer = (await db.select(db.customers).get()).single;
      expect(customer.balanceCentavos, 500);
    },
  );

  test(
    'supplier CRUD and purchase linking; expense category add/archive',
    () async {
      final supplierId = await h.inventory.createSupplier(
        name: 'Aling Rosa Distributor',
        contact: '0917',
      );
      final productId = await h.createSimpleProduct();
      final pu = await h.onlyUnitId(productId);
      final m = await h.methods();
      final purchaseId = await h.inventory.recordPurchase(
        paymentMethodId: m.cashId,
        supplierId: supplierId,
        items: [
          PurchaseItemDraft(
            productId: productId,
            productUnitId: pu,
            baseQty: 2,
            totalCostCentavos: 400,
          ),
        ],
      );
      final purchase = (await db.select(db.stockPurchases).get()).firstWhere(
        (p) => p.id == purchaseId,
      );
      expect(purchase.supplierId, supplierId);
      await h.inventory.archiveSupplier(supplierId);
      expect((await h.inventory.watchSuppliers().first), isEmpty);

      final categoryId = await h.expenses.createExpenseCategory('Load');
      expect(
        (await h.expenses.watchCategories().first).any(
          (c) => c.id == categoryId,
        ),
        isTrue,
      );
      await h.expenses.archiveExpenseCategory(categoryId);
      expect(
        (await h.expenses.watchCategories().first).any(
          (c) => c.id == categoryId,
        ),
        isFalse,
      );
      expect(
        (await h.expenses.watchAllCategories().first).any(
          (c) => c.id == categoryId && c.archivedAt != null,
        ),
        isTrue,
      );
    },
  );

  test('custom units can be added and archived; system units cannot', () async {
    await expectLater(
      h.catalog.createUnit(name: 'Tray', symbol: 'tr', kind: 'bogus'),
      throwsA(isA<ValidationException>()),
    );
    final id = await h.catalog.createUnit(
      name: 'Tray',
      symbol: 'tr',
      kind: 'count',
    );
    expect(
      (await h.catalog.watchAllUnits().first).any((u) => u.id == id),
      isTrue,
    );
    await h.catalog.archiveUnit(id);
    final archived = (await h.catalog.watchAllUnits().first).firstWhere(
      (u) => u.id == id,
    );
    expect(archived.archivedAt, isNotNull);
    final system = (await h.catalog.watchAllUnits().first).firstWhere(
      (u) => u.isSystem,
    );
    await expectLater(
      h.catalog.archiveUnit(system.id),
      throwsA(isA<ValidationException>()),
    );
  });

  test(
    'POS sellable units expose product barcode for barcode search',
    () async {
      final piece = await h.unitId('piece');
      await h.catalog.createProduct(
        ProductDraft(
          name: 'Soap',
          referenceCostCentavos: 100,
          referenceCostBaseQty: 1,
          units: [
            ProductUnitDraft(
              unitId: piece,
              factor: 1,
              priceCentavos: 500,
              barcode: '4801234567890',
              isBase: true,
              isDefaultSale: true,
            ),
          ],
        ),
      );
      final units = await watchSellableUnits(db).first;
      final soap = units.firstWhere((u) => u.productName == 'Soap');
      expect(soap.barcode, '4801234567890');
    },
  );
}
