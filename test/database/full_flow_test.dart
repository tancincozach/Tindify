import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/features/inventory/data/inventory_service.dart';
import 'package:tindify/features/pos/data/sales_service.dart';
import 'package:tindify/features/sales/data/sales_return_service.dart';

import '../helpers/test_helpers.dart';

/// End-to-end store flow on a real file database, including restart.
void main() {
  test(
    'full sale, utang+collection, restock, return, daily close, restart',
    () async {
      final dir = await Directory.systemTemp.createTemp('tindify_flow_');
      final file = File('${dir.path}/store.sqlite');
      var db = AppDatabase(NativeDatabase(file), debugChecks: true);
      var h = await TestHarness.create(db: db);
      await h.onboarded();
      final m = await h.methods();
      final productId = await h.createSimpleProduct(
        name: 'Rice',
        priceCentavos: 200,
        openingQty: 10,
        openingCostCentavos: 1000,
      );
      final pu = await h.onlyUnitId(productId);

      // Cash sale: 2 x 200 = 400.
      await h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
          confirmedTotalCentavos: 400,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: m.cashId,
              amountCentavos: 400,
            ),
          ],
        ),
      );
      // Credit sale: 3 x 200 = 600 to Mang Jose.
      final customerId = await h.customers.createCustomer(name: 'Mang Jose');
      final creditSale = await h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 3)],
          confirmedTotalCentavos: 600,
          customerId: customerId,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: m.creditId,
              amountCentavos: 600,
            ),
          ],
        ),
      );
      // Collect 300 in cash.
      await h.customers.collectPayment(
        customerId: customerId,
        amountCentavos: 300,
        paymentMethodId: m.cashId,
      );
      // Restock 10 units for 1500 cash.
      await h.inventory.recordPurchase(
        paymentMethodId: m.cashId,
        items: [
          PurchaseItemDraft(
            productId: productId,
            productUnitId: pu,
            baseQty: 10,
            totalCostCentavos: 1500,
          ),
        ],
      );
      // Return 1 unit from the cash sale, restocked and refunded in cash.
      final cashSaleItem = (await db.select(db.saleItems).get());
      final firstItem = cashSaleItem.first;
      await h.returns.createReturn(
        returnId: h.ids.next(),
        saleId: firstItem.saleId,
        reason: 'Customer changed mind',
        refundPaymentMethodId: m.cashId,
        lines: [
          ReturnLineRequest(
            saleItemId: firstItem.id,
            baseQty: 1,
            disposition: 'RESTOCK',
          ),
        ],
      );

      final product = (await db.select(db.products).get()).single;
      expect(product.onHandBaseQty, 16);
      final movements = await db.select(db.inventoryMovements).get();
      expect(
        movements.fold<int>(0, (a, x) => a + x.qtyDeltaBase),
        product.onHandBaseQty,
      ); // INV-04
      expect(
        movements.fold<int>(0, (a, x) => a + x.valueDeltaCentavos),
        product.inventoryValueCentavos,
      ); // INV-04
      expect(creditSale.saleId, isNotEmpty);

      // Daily close with the exact expected cash.
      final session = (await h.cash.openSession())!;
      final expected = await h.cash.expectedCashCentavos(session);
      expect(expected, 50000 + 400 + 300 - 1500 - 200);
      final closed = await h.cash.closeSession(countedCashCentavos: expected);
      expect(closed.discrepancyCentavos, 0);

      final salesBefore = (await db.select(db.sales).get()).length;
      await db.close();

      // Restart: reopen the same database file and verify everything persisted.
      db = AppDatabase(NativeDatabase(file), debugChecks: true);
      h = await TestHarness.create(db: db);
      final store = await db.currentStore();
      expect(store!.name, 'Sample Store');
      expect((await db.select(db.sales).get()).length, salesBefore);
      expect((await db.select(db.products).get()).single.onHandBaseQty, 16);
      final customer = (await db.select(db.customers).get()).single;
      expect(customer.balanceCentavos, 300);
      final ledger = await db.select(db.customerLedger).get();
      expect(
        ledger.fold<int>(0, (a, l) => a + l.amountCentavos),
        customer.balanceCentavos,
      ); // INV-11
      expect((await db.select(db.cashSessions).get()).length, 1);
      expect((await db.select(db.saleReturns).get()).length, 1);
      await db.close();
      await dir.delete(recursive: true);
    },
  );
}
