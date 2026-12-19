import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/errors/app_exception.dart';
import 'package:tindify/features/pos/data/pos_queries.dart';
import 'package:tindify/features/pos/data/sales_service.dart';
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

  Future<CheckoutResult> cashSale({
    required String productId,
    required int baseQty,
    int? totalOverride,
    String? saleId,
  }) async {
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    final confirmed = totalOverride ?? 500 * baseQty;
    return h.sales.checkout(
      CheckoutRequest(
        saleId: saleId ?? h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: pu, baseQty: baseQty)],
        confirmedTotalCentavos: confirmed,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.cashId,
            amountCentavos: confirmed,
          ),
        ],
      ),
    );
  }

  test('INV-03/07/08: cash sale writes all records and totals match', () async {
    final productId = await h.createSimpleProduct();
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    final result = await h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
        confirmedTotalCentavos: 1000,
        cashTenderedCentavos: 1500,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.cashId,
            amountCentavos: 1000,
          ),
        ],
      ),
    );
    expect(result.receiptNo, 'S-000001');
    expect(result.changeCentavos, 500);
    final sale = (await db.select(db.sales).get()).single;
    expect(sale.grossCentavos, 1000);
    expect(sale.totalCentavos, 1000);
    expect(sale.costCentavos, 400);
    expect(sale.cashTenderedCentavos, 1500);
    final items = await db.select(db.saleItems).get();
    expect(items.single.netCentavos, 1000);
    expect(items.single.costCentavos, 400);
    final payments = await db.select(db.payments).get();
    expect(
      payments.fold<int>(0, (a, p) => a + p.amountCentavos),
      sale.totalCentavos,
    );
    final product = (await db.select(db.products).get()).single;
    expect(product.onHandBaseQty, 8);
    expect(product.inventoryValueCentavos, 1600);
    final saleMovement = await (db.select(
      db.inventoryMovements,
    )..where((t) => t.type.equals('SALE'))).getSingle();
    expect(saleMovement.qtyDeltaBase, -2);
    expect(saleMovement.valueDeltaCentavos, -400);
    expect(saleMovement.onHandAfter, 8);
    final cashMovement = await (db.select(
      db.cashMovements,
    )..where((t) => t.type.equals('SALE'))).getSingle();
    expect(cashMovement.amountCentavos, 1000);
    expect(sale.cashSessionId, cashMovement.cashSessionId);
  });

  test(
    'INV-09: duplicate sale id returns existing sale without double writes',
    () async {
      final productId = await h.createSimpleProduct();
      final saleId = h.ids.next();
      await cashSale(productId: productId, baseQty: 1, saleId: saleId);
      final firstCount = (await db.select(db.sales).get()).length;
      final second = await h.sales.checkout(
        CheckoutRequest(
          saleId: saleId,
          lines: [
            CheckoutLineRequest(
              productUnitId: await h.onlyUnitId(productId),
              baseQty: 1,
            ),
          ],
          confirmedTotalCentavos: 500,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: (await h.methods()).cashId,
              amountCentavos: 500,
            ),
          ],
        ),
      );
      expect(second.receiptNo, 'S-000001');
      expect((await db.select(db.sales).get()).length, firstCount);
      expect((await db.select(db.products).get()).single.onHandBaseQty, 9);
      // Next sale still gets the next sequence number.
      final next = await cashSale(productId: productId, baseQty: 1);
      expect(next.receiptNo, 'S-000002');
    },
  );

  test('rejects checkout when total differs from confirmed total', () async {
    final productId = await h.createSimpleProduct();
    await expectLater(
      cashSale(productId: productId, baseQty: 2, totalOverride: 999),
      throwsA(isA<ConflictException>()),
    );
    expect(await db.select(db.sales).get(), isEmpty);
    expect((await db.select(db.products).get()).single.onHandBaseQty, 10);
  });

  test('prices changed during checkout rejects stale confirmation', () async {
    final productId = await h.createSimpleProduct();
    final pu = await h.onlyUnitId(productId);
    final m = await h.methods();
    await h.catalog.updateUnitPrice(pu, 600);
    await expectLater(
      h.sales.checkout(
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
      ),
      throwsA(isA<ConflictException>()),
    );
    final ok = await h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
        confirmedTotalCentavos: 1200,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.cashId,
            amountCentavos: 1200,
          ),
        ],
      ),
    );
    expect(ok.totalCentavos, 1200);
    expect((await db.select(db.saleItems).get()).single.unitPriceCentavos, 600);
  });

  test('INV-03: failed checkout rolls back everything', () async {
    final productId = await h.createSimpleProduct();
    final pu = await h.onlyUnitId(productId);
    final m = await h.methods();
    await expectLater(
      h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
          confirmedTotalCentavos: 1000,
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
    expect(await db.select(db.sales).get(), isEmpty);
    expect(await db.select(db.saleItems).get(), isEmpty);
    expect(await db.select(db.payments).get(), isEmpty);
    final saleMovements = await (db.select(
      db.inventoryMovements,
    )..where((t) => t.type.equals('SALE'))).get();
    expect(saleMovements, isEmpty);
    expect((await db.select(db.products).get()).single.onHandBaseQty, 10);
    final seq = await (db.select(
      db.documentSequences,
    )..where((t) => t.name.equals('sale'))).getSingle();
    expect(seq.nextValue, 1);
  });

  test(
    'INV-06: oversell blocked unless enabled and confirmed with audit',
    () async {
      final productId = await h.createSimpleProduct(
        openingQty: 2,
        openingCostCentavos: 400,
      );
      await expectLater(
        cashSale(productId: productId, baseQty: 3),
        throwsA(isA<BusinessRuleException>()),
      );
      await db.setSetting('inventory.allow_negative_stock', 'true');
      await expectLater(
        cashSale(productId: productId, baseQty: 3),
        throwsA(isA<BusinessRuleException>()),
      );
      final pu = await h.onlyUnitId(productId);
      final m = await h.methods();
      final result = await h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 3)],
          confirmedTotalCentavos: 1500,
          confirmOversell: true,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: m.cashId,
              amountCentavos: 1500,
            ),
          ],
        ),
      );
      expect(result.saleId, isNotEmpty);
      final product = (await db.select(db.products).get()).single;
      expect(product.onHandBaseQty, -1);
      expect(product.inventoryValueCentavos, 0);
      final item = (await db.select(db.saleItems).get()).single;
      expect(item.costCentavos, 400 + 200); // remaining pool + reference for 1
      final audit = (await db.select(db.auditEvents).get()).where(
        (a) => a.action == 'sale.oversold',
      );
      expect(audit.length, 1);
    },
  );

  test(
    'INV-12: credit sale increases customer ledger but no cash movement',
    () async {
      final productId = await h.createSimpleProduct();
      final m = await h.methods();
      final pu = await h.onlyUnitId(productId);
      final customerId = await h.customers.createCustomer(
        name: 'Mang Jose',
        creditLimitCentavos: 2000,
      );
      await h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
          confirmedTotalCentavos: 1000,
          customerId: customerId,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: m.creditId,
              amountCentavos: 1000,
            ),
          ],
        ),
      );
      final customer = (await db.select(db.customers).get()).single;
      expect(customer.balanceCentavos, 1000);
      final ledger = (await db.select(db.customerLedger).get()).single;
      expect(ledger.type, 'CHARGE');
      expect(ledger.amountCentavos, 1000);
      expect(ledger.balanceAfterCentavos, 1000);
      final sale = (await db.select(db.sales).get()).single;
      expect(sale.customerId, customerId);
      expect(sale.cashSessionId, isNull);
      final cashMovements = await (db.select(
        db.cashMovements,
      )..where((t) => t.type.equals('SALE'))).get();
      expect(cashMovements, isEmpty);
      await expectLater(
        h.sales.checkout(
          CheckoutRequest(
            saleId: h.ids.next(),
            lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 4)],
            confirmedTotalCentavos: 2000,
            customerId: customerId,
            payments: [
              PaymentAllocationRequest(
                paymentMethodId: m.creditId,
                amountCentavos: 2000,
              ),
            ],
          ),
        ),
        throwsA(isA<BusinessRuleException>()),
      );
    },
  );

  test('credit limit override writes audit and succeeds', () async {
    final productId = await h.createSimpleProduct();
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    final customerId = await h.customers.createCustomer(
      name: 'Mang Jose',
      creditLimitCentavos: 500,
    );
    await h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
        confirmedTotalCentavos: 1000,
        customerId: customerId,
        overrideCreditLimit: true,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.creditId,
            amountCentavos: 1000,
          ),
        ],
      ),
    );
    expect((await db.select(db.customers).get()).single.balanceCentavos, 1000);
    expect(
      (await db.select(db.auditEvents).get())
          .where((a) => a.action == 'customer.credit_limit_override')
          .length,
      1,
    );
  });

  test('split cash + credit payments update both ledgers', () async {
    final productId = await h.createSimpleProduct();
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    final customerId = await h.customers.createCustomer(name: 'Mang Jose');
    await h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 2)],
        confirmedTotalCentavos: 1000,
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
      ),
    );
    final cashMovement = await (db.select(
      db.cashMovements,
    )..where((t) => t.type.equals('SALE'))).getSingle();
    expect(cashMovement.amountCentavos, 400);
    expect((await db.select(db.customers).get()).single.balanceCentavos, 600);
  });

  test('INV-13: e-wallet payment never touches drawer cash', () async {
    final productId = await h.createSimpleProduct();
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    final result = await h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 1)],
        confirmedTotalCentavos: 500,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.gcashId,
            amountCentavos: 500,
          ),
        ],
      ),
    );
    expect(result.saleId, isNotEmpty);
    final sale = (await db.select(db.sales).get()).single;
    expect(sale.cashSessionId, isNull);
    expect(await db.select(db.cashMovements).get(), isEmpty);
  });

  test('cash sale auto-opens session using previous counted cash', () async {
    final productId = await h.createSimpleProduct();
    // Close the onboarding session with a counted amount of 600.
    await h.cash.closeSession(countedCashCentavos: 60000);
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    final result = await h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 1)],
        confirmedTotalCentavos: 500,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.cashId,
            amountCentavos: 500,
          ),
        ],
      ),
    );
    expect(result.autoOpenedCashSession, isTrue);
    final sessions = await (db.select(
      db.cashSessions,
    )..orderBy([(t) => OrderingTerm.asc(t.openedAt)])).get();
    expect(sessions.length, 2);
    expect(sessions.last.openingCashCentavos, 60000);
    final sale = (await db.select(db.sales).get()).single;
    expect(sale.cashSessionId, sessions.last.id);
  });

  test('cash tendered below cash allocation is rejected', () async {
    final productId = await h.createSimpleProduct();
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    await expectLater(
      h.sales.checkout(
        CheckoutRequest(
          saleId: h.ids.next(),
          lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 1)],
          confirmedTotalCentavos: 500,
          cashTenderedCentavos: 400,
          payments: [
            PaymentAllocationRequest(
              paymentMethodId: m.cashId,
              amountCentavos: 500,
            ),
          ],
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('a scanned barcode finds its sellable unit', () async {
    final piece = await h.unitId('piece');
    await h.catalog.createProduct(
      ProductDraft(
        name: 'Coke 290ml',
        referenceCostCentavos: 1400,
        referenceCostBaseQty: 1,
        units: [
          ProductUnitDraft(
            unitId: piece,
            factor: 1,
            priceCentavos: 1800,
            barcode: '4801981116072',
            isBase: true,
            isDefaultSale: true,
          ),
        ],
        openingStockBaseQty: 10,
        openingStockTotalCostCentavos: 14000,
      ),
    );
    final found = await findUnitByBarcode(db, ' 4801981116072 ');
    expect(found?.productName, 'Coke 290ml');
    expect(found?.priceCentavos, 1800);
    expect(await findUnitByBarcode(db, '0000000000000'), isNull);
  });
}
