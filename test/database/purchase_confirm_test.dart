import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/errors/app_exception.dart';
import 'package:tindify/features/pos/data/sales_service.dart';
import 'package:tindify/features/purchases/domain/purchase_draft.dart';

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

  Future<void> insertDraft(String id, {String status = 'draft'}) async {
    final now = h.clock.now().toUtc();
    await db
        .into(db.receiptDrafts)
        .insert(
          ReceiptDraftsCompanion.insert(
            id: id,
            status: Value(status),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  NewProductInput newProductInput({
    String name = 'New Product',
    String? sku,
    int priceCentavos = 1000,
    int referenceCostCentavos = 500,
    String unitId = '',
  }) {
    return NewProductInput(
      key: 'new:$name',
      name: name,
      sku: sku,
      referenceCostCentavos: referenceCostCentavos,
      referenceCostBaseQty: 1,
      units: [
        NewProductUnitInput(
          unitId: unitId,
          factor: 1,
          priceCentavos: priceCentavos,
          isBase: true,
          isDefaultSale: true,
        ),
      ],
    );
  }

  PurchaseDraft draftWith({
    String id = 'draft-1',
    String supplierName = 'Aling Rosa',
    String? supplierId,
    String? receiptNumber = 'OR-001',
    String? receiptDate = '2026-12-19',
    int? printedSubtotal,
    int? printedDiscount,
    int? printedTax,
    int? printedTotal,
    int exclusiveVat = 0,
    String? imagePath,
    String? notes,
    required List<PurchaseDraftLine> lines,
  }) {
    return PurchaseDraft(
      scanSessionId: id,
      supplierId: supplierId,
      supplierName: supplierName,
      receiptNumber: receiptNumber,
      receiptDate: receiptDate,
      printedSubtotalCentavos: printedSubtotal,
      printedDiscountCentavos: printedDiscount,
      printedTaxCentavos: printedTax,
      printedTotalCentavos: printedTotal,
      exclusiveVatCentavos: exclusiveVat,
      imagePath: imagePath,
      notes: notes,
      lines: lines,
    );
  }

  test(
    'pack size, skipped line, purchase fields, stock movement and alias',
    () async {
      final productId = await h.createSimpleProduct(
        name: 'Candy',
        openingQty: 10,
        openingCostCentavos: 2000,
      );
      await insertDraft('draft-1');
      final result = await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-1',
          supplierName: ' Aling Rosa ',
          printedSubtotal: 85500,
          printedDiscount: 0,
          printedTax: 0,
          printedTotal: 85500,
          imagePath: 'receipts/draft-1.jpg',
          notes: 'Morning delivery',
          lines: [
            PurchaseDraftLine(
              description: 'CANDY CASE',
              productId: productId,
              receiptQuantity: 1,
              packSize: 72,
              lineTotalCentavos: 85000,
            ),
            const PurchaseDraftLine(
              description: 'PLASTIC BAG',
              skipped: true,
              receiptQuantity: 1,
              packSize: 1,
              lineTotalCentavos: 500,
            ),
          ],
        ),
      );
      expect(result.alreadyConfirmed, isFalse);
      expect(result.purchaseNo, 'P-000001');
      expect(result.computedTotalCentavos, 85500);

      final purchase = await db.select(db.stockPurchases).getSingle();
      expect(purchase.id, result.purchaseId);
      expect(purchase.scanSessionId, 'draft-1');
      expect(purchase.supplierName, 'Aling Rosa');
      expect(purchase.referenceNo, 'OR-001');
      expect(purchase.receiptDate, '2026-12-19');
      expect(purchase.paymentMethodId, isNull);
      expect(purchase.printedSubtotalCentavos, 85500);
      expect(purchase.printedTotalCentavos, 85500);
      expect(purchase.totalCostCentavos, 85500);
      expect(purchase.imagePath, 'receipts/draft-1.jpg');
      expect(purchase.note, 'Morning delivery');
      expect(purchase.occurredAt, h.clock.now().toUtc());

      final items = await (db.select(
        db.stockPurchaseItems,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      expect(items.length, 2);
      final candyItem = items.firstWhere((i) => !i.skipped);
      expect(candyItem.productId, productId);
      expect(candyItem.description, 'CANDY CASE');
      expect(candyItem.receiptQuantity, 1);
      expect(candyItem.packSize, 72);
      expect(candyItem.baseQty, 72);
      expect(candyItem.totalCostCentavos, 85000);
      expect(candyItem.allocatedAdjustmentCentavos, 0);
      expect(candyItem.netLineCostCentavos, 85000);
      expect(candyItem.purchaseUnitCostCentavos, 1181);
      final skippedItem = items.firstWhere((i) => i.skipped);
      expect(skippedItem.productId, isNull);
      expect(skippedItem.productUnitId, isNull);
      expect(skippedItem.description, 'PLASTIC BAG');
      expect(skippedItem.baseQty, 0);
      expect(skippedItem.totalCostCentavos, 500);
      expect(skippedItem.netLineCostCentavos, isNull);
      expect(skippedItem.purchaseUnitCostCentavos, isNull);

      final product = (await (db.select(
        db.products,
      )..where((t) => t.id.equals(productId))).getSingle());
      expect(product.onHandBaseQty, 82);
      expect(product.inventoryValueCentavos, 87000);
      expect(product.referenceCostCentavos, 85000);
      expect(product.referenceCostBaseQty, 72);

      final movements = await (db.select(
        db.inventoryMovements,
      )..where((t) => t.type.equals('PURCHASE'))).get();
      expect(movements.length, 1);
      expect(movements.single.productId, productId);
      expect(movements.single.qtyDeltaBase, 72);
      expect(movements.single.valueDeltaCentavos, 85000);
      expect(movements.single.costVarianceCentavos, 0);
      expect(movements.single.onHandAfter, 82);
      expect(movements.single.valueAfterCentavos, 87000);
      expect(movements.single.sourceType, 'stock_purchase');
      expect(movements.single.sourceId, result.purchaseId);

      final draft = await db.select(db.receiptDrafts).getSingle();
      expect(draft.status, 'confirmed');

      final aliases = await db.select(db.supplierProductAliases).get();
      expect(aliases.length, 1);
      expect(aliases.single.supplierNameNormalized, 'aling rosa');
      expect(aliases.single.descriptionNormalized, 'candy case');
      expect(aliases.single.productId, productId);
      expect(aliases.single.packSize, 72);

      expect(await db.select(db.cashMovements).get(), isEmpty);
    },
  );

  test(
    'confirming same scan session twice never applies stock twice',
    () async {
      final productId = await h.createSimpleProduct(openingQty: 10);
      await insertDraft('draft-1');
      final draft = draftWith(
        id: 'draft-1',
        lines: [
          PurchaseDraftLine(
            description: 'Candy',
            productId: productId,
            receiptQuantity: 2,
            packSize: 1,
            lineTotalCentavos: 1000,
          ),
        ],
      );
      final first = await h.purchaseConfirm.confirm(draft);
      final second = await h.purchaseConfirm.confirm(draft);
      expect(second.alreadyConfirmed, isTrue);
      expect(second.purchaseId, first.purchaseId);
      expect(second.purchaseNo, first.purchaseNo);
      expect((await db.select(db.stockPurchases).get()).length, 1);
      expect((await db.select(db.stockPurchaseItems).get()).length, 1);
      final purchasesMovements = await (db.select(
        db.inventoryMovements,
      )..where((t) => t.type.equals('PURCHASE'))).get();
      expect(purchasesMovements.length, 1);
      final product = (await (db.select(
        db.products,
      )..where((t) => t.id.equals(productId))).getSingle());
      expect(product.onHandBaseQty, 12);
      final seq = await (db.select(
        db.documentSequences,
      )..where((t) => t.name.equals('stock_purchase'))).getSingle();
      expect(seq.nextValue, 2);
    },
  );

  test(
    'retry after a failed attempt applies stock once; new products roll back',
    () async {
      final unitId = await h.unitId('piece');
      final existingId = await h.createSimpleProduct(
        name: 'Existing',
        openingQty: 10,
      );
      final existing = await (db.select(
        db.products,
      )..where((t) => t.id.equals(existingId))).getSingle();
      // Give existing product a duplicate SKU to force a late constraint error.
      await (db.update(
        db.products,
      )..where((t) => t.id.equals(existingId))).write(
        ProductsCompanion(
          sku: const Value('DUP-SKU'),
          updatedAt: Value(h.clock.now().toUtc()),
        ),
      );
      await insertDraft('draft-1');
      final failing = draftWith(
        id: 'draft-1',
        lines: [
          PurchaseDraftLine(
            description: 'Existing',
            productId: existingId,
            receiptQuantity: 5,
            packSize: 1,
            lineTotalCentavos: 2500,
          ),
          PurchaseDraftLine(
            description: 'New product',
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 1000,
            newProduct: newProductInput(
              name: 'New product',
              sku: 'DUP-SKU',
              unitId: unitId,
            ),
          ),
        ],
      );
      await expectLater(
        h.purchaseConfirm.confirm(failing),
        throwsA(isA<ConflictException>()),
      );
      expect(existing.id, existingId);
      expect(await db.select(db.stockPurchases).get(), isEmpty);
      expect(await db.select(db.stockPurchaseItems).get(), isEmpty);
      expect(
        await (db.select(
          db.inventoryMovements,
        )..where((t) => t.type.equals('PURCHASE'))).get(),
        isEmpty,
      );
      final unchanged = (await (db.select(
        db.products,
      )..where((t) => t.id.equals(existingId))).getSingle());
      expect(unchanged.onHandBaseQty, 10);
      expect((await db.select(db.products).get()).length, 1);
      expect((await db.select(db.receiptDrafts).getSingle()).status, 'draft');
      final seqBefore = await (db.select(
        db.documentSequences,
      )..where((t) => t.name.equals('stock_purchase'))).getSingle();
      expect(seqBefore.nextValue, 1);

      // Retry the same scan session after correcting the new product SKU.
      final retry = draftWith(
        id: 'draft-1',
        lines: [
          PurchaseDraftLine(
            description: 'Existing',
            productId: existingId,
            receiptQuantity: 5,
            packSize: 1,
            lineTotalCentavos: 2500,
          ),
          PurchaseDraftLine(
            description: 'New product',
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 1000,
            newProduct: newProductInput(
              name: 'New product',
              sku: 'NEW-SKU',
              unitId: unitId,
            ),
          ),
        ],
      );
      final ok = await h.purchaseConfirm.confirm(retry);
      expect(ok.alreadyConfirmed, isFalse);
      expect(
        (await (db.select(
          db.products,
        )..where((t) => t.id.equals(existingId))).getSingle()).onHandBaseQty,
        15,
      );
      final created = (await (db.select(db.products).get())).firstWhere(
        (p) => p.sku == 'NEW-SKU',
      );
      expect(created.onHandBaseQty, 1);
      expect((await db.select(db.stockPurchases).get()).length, 1);
    },
  );

  test(
    'new product is created with its units and receives the stock movement',
    () async {
      final unitId = await h.unitId('piece');
      await insertDraft('draft-1');
      final result = await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-1',
          lines: [
            PurchaseDraftLine(
              description: 'SOAP BAR',
              receiptQuantity: 2,
              packSize: 3,
              lineTotalCentavos: 5000,
              newProduct: newProductInput(
                name: 'Soap',
                sku: 'SOAP-1',
                priceCentavos: 1500,
                referenceCostCentavos: 1000,
                unitId: unitId,
              ),
            ),
          ],
        ),
      );
      expect(result.alreadyConfirmed, isFalse);
      final product = (await db.select(db.products).get()).singleWhere(
        (p) => p.name == 'Soap',
      );
      expect(product.sku, 'SOAP-1');
      expect(product.onHandBaseQty, 6);
      expect(product.inventoryValueCentavos, 5000);
      expect(product.referenceCostCentavos, 5000);
      expect(product.referenceCostBaseQty, 6);
      final unit = await (db.select(
        db.productUnits,
      )..where((t) => t.productId.equals(product.id))).getSingle();
      expect(unit.priceCentavos, 1500);
      expect(unit.isBase, isTrue);
      final item = await db.select(db.stockPurchaseItems).getSingle();
      expect(item.productId, product.id);
      expect(item.baseQty, 6);
      expect(item.receiptQuantity, 2);
      expect(item.packSize, 3);
      expect(item.netLineCostCentavos, 5000);
      expect(item.purchaseUnitCostCentavos, 833);
      final movement = await (db.select(
        db.inventoryMovements,
      )..where((t) => t.type.equals('PURCHASE'))).getSingle();
      expect(movement.productId, product.id);
      expect(movement.qtyDeltaBase, 6);
      expect(movement.valueDeltaCentavos, 5000);
      final alias = await db.select(db.supplierProductAliases).getSingle();
      expect(alias.productId, product.id);
      expect(alias.descriptionNormalized, 'soap bar');
    },
  );

  test(
    'weighted average: normal, zero on-hand and half-centavo rounding',
    () async {
      final normalId = await h.createSimpleProduct(
        name: 'Normal',
        openingQty: 10,
        openingCostCentavos: 2000,
      );
      await insertDraft('draft-normal');
      await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-normal',
          lines: [
            PurchaseDraftLine(
              description: 'Normal',
              productId: normalId,
              receiptQuantity: 10,
              packSize: 1,
              lineTotalCentavos: 3000,
            ),
          ],
        ),
      );
      final normal = (await (db.select(
        db.products,
      )..where((t) => t.id.equals(normalId))).getSingle());
      expect(normal.onHandBaseQty, 20);
      expect(normal.inventoryValueCentavos, 5000);

      final zeroId = await h.createSimpleProduct(
        name: 'Zero',
        openingQty: 0,
        openingCostCentavos: 0,
        referenceCostCentavos: 200,
      );
      await insertDraft('draft-zero');
      await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-zero',
          lines: [
            PurchaseDraftLine(
              description: 'Zero',
              productId: zeroId,
              receiptQuantity: 5,
              packSize: 1,
              lineTotalCentavos: 1000,
            ),
          ],
        ),
      );
      final zero = (await (db.select(
        db.products,
      )..where((t) => t.id.equals(zeroId))).getSingle());
      expect(zero.onHandBaseQty, 5);
      expect(zero.inventoryValueCentavos, 1000);
      final zeroItem = await (db.select(
        db.stockPurchaseItems,
      )..where((t) => t.productId.equals(zeroId))).getSingle();
      expect(zeroItem.purchaseUnitCostCentavos, 200);

      final halfId = await h.createSimpleProduct(
        name: 'Half',
        openingQty: 0,
        openingCostCentavos: 0,
      );
      await insertDraft('draft-half');
      await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-half',
          lines: [
            PurchaseDraftLine(
              description: 'Half',
              productId: halfId,
              receiptQuantity: 2,
              packSize: 1,
              lineTotalCentavos: 201,
            ),
          ],
        ),
      );
      final halfItem = await (db.select(
        db.stockPurchaseItems,
      )..where((t) => t.productId.equals(halfId))).getSingle();
      expect(halfItem.purchaseUnitCostCentavos, 101);
      final half = (await (db.select(
        db.products,
      )..where((t) => t.id.equals(halfId))).getSingle());
      expect(half.inventoryValueCentavos, 201);
      expect(half.onHandBaseQty, 2);
    },
  );

  test(
    'weighted average on negative on-hand uses existing pool policy',
    () async {
      final productId = await h.createSimpleProduct(
        name: 'Negative',
        openingQty: 2,
        openingCostCentavos: 400,
        referenceCostCentavos: 200,
      );
      await db.setSetting('inventory.allow_negative_stock', 'true');
      await h.inventory.adjustStock(
        productId: productId,
        type: 'ADJUSTMENT_OUT',
        baseQty: 4,
        reason: 'test deficit',
      );
      final before = await (db.select(
        db.products,
      )..where((t) => t.id.equals(productId))).getSingle();
      expect(before.onHandBaseQty, -2);
      expect(before.inventoryValueCentavos, 0);

      await insertDraft('draft-negative');
      await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-negative',
          lines: [
            PurchaseDraftLine(
              description: 'Negative',
              productId: productId,
              receiptQuantity: 4,
              packSize: 1,
              lineTotalCentavos: 1000,
            ),
          ],
        ),
      );
      final after = await (db.select(
        db.products,
      )..where((t) => t.id.equals(productId))).getSingle();
      expect(after.onHandBaseQty, 2);
      expect(after.inventoryValueCentavos, 500);
      final item = await db.select(db.stockPurchaseItems).getSingle();
      expect(item.purchaseUnitCostCentavos, 250);
      final movement = (await (db.select(
        db.inventoryMovements,
      )..where((t) => t.type.equals('PURCHASE'))).getSingle());
      expect(movement.valueDeltaCentavos, 500);
      expect(movement.costVarianceCentavos, 100);
      expect(movement.onHandAfter, 2);
    },
  );

  test('two lines for the same product process in order', () async {
    final productId = await h.createSimpleProduct(
      name: 'Two lines',
      openingQty: 10,
      openingCostCentavos: 2000,
    );
    await insertDraft('draft-two');
    await h.purchaseConfirm.confirm(
      draftWith(
        id: 'draft-two',
        lines: [
          PurchaseDraftLine(
            description: 'Line one',
            productId: productId,
            receiptQuantity: 10,
            packSize: 1,
            lineTotalCentavos: 3000,
          ),
          PurchaseDraftLine(
            description: 'Line two',
            productId: productId,
            receiptQuantity: 5,
            packSize: 1,
            lineTotalCentavos: 2000,
          ),
        ],
      ),
    );
    final product = await (db.select(
      db.products,
    )..where((t) => t.id.equals(productId))).getSingle();
    expect(product.onHandBaseQty, 25);
    expect(product.inventoryValueCentavos, 7000);
    expect(product.referenceCostCentavos, 2000);
    expect(product.referenceCostBaseQty, 5);
    final items = await db.select(db.stockPurchaseItems).get();
    expect(items.length, 2);
    expect(items.map((i) => i.purchaseUnitCostCentavos).toSet(), {300, 400});
    final movements =
        await (db.select(db.inventoryMovements)
              ..where((t) => t.type.equals('PURCHASE'))
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();
    expect(movements.length, 2);
    expect(movements.map((m) => m.onHandAfter), [20, 25]);
    expect(movements.map((m) => m.valueAfterCentavos), [5000, 7000]);
  });

  test('discount allocation excludes skipped lines and sums exactly', () async {
    final aId = await h.createSimpleProduct(
      name: 'A',
      openingQty: 0,
      openingCostCentavos: 0,
    );
    final bId = await h.createSimpleProduct(
      name: 'B',
      openingQty: 0,
      openingCostCentavos: 0,
    );
    final cId = await h.createSimpleProduct(
      name: 'C',
      openingQty: 0,
      openingCostCentavos: 0,
    );
    await insertDraft('draft-discount');
    await h.purchaseConfirm.confirm(
      draftWith(
        id: 'draft-discount',
        printedDiscount: 10,
        lines: [
          PurchaseDraftLine(
            description: 'A',
            productId: aId,
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 1000,
          ),
          PurchaseDraftLine(
            description: 'B',
            productId: bId,
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 2000,
          ),
          PurchaseDraftLine(
            description: 'C',
            productId: cId,
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 3000,
          ),
          const PurchaseDraftLine(
            description: 'Bag',
            skipped: true,
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 500,
          ),
        ],
      ),
    );
    final items = await (db.select(
      db.stockPurchaseItems,
    )..orderBy([(t) => OrderingTerm.asc(t.totalCostCentavos)])).get();
    expect(items.length, 4);
    final skipped = items.firstWhere((i) => i.skipped);
    expect(skipped.allocatedAdjustmentCentavos, 0);
    expect(skipped.totalCostCentavos, 500);
    final byProduct = {for (final i in items) i.productId: i};
    expect(byProduct[aId]!.allocatedAdjustmentCentavos, 1);
    expect(byProduct[bId]!.allocatedAdjustmentCentavos, 3);
    expect(byProduct[cId]!.allocatedAdjustmentCentavos, 6);
    expect(byProduct[aId]!.netLineCostCentavos, 999);
    expect(byProduct[bId]!.netLineCostCentavos, 1997);
    expect(byProduct[cId]!.netLineCostCentavos, 2994);
    expect(
      byProduct.values
          .where((i) => !i.skipped)
          .fold<int>(0, (s, i) => s + i.allocatedAdjustmentCentavos),
      10,
    );
    final purchase = await db.select(db.stockPurchases).getSingle();
    expect(purchase.totalCostCentavos, 6500);
  });

  test(
    'past sale cost and sales total cost are unchanged by a new purchase',
    () async {
      final productId = await h.createSimpleProduct(
        name: 'Historical',
        openingQty: 10,
        openingCostCentavos: 2000,
      );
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
      final saleBefore = await db.select(db.sales).getSingle();
      final itemBefore = await db.select(db.saleItems).getSingle();
      expect(itemBefore.costCentavos, 400);
      expect(saleBefore.costCentavos, 400);

      await insertDraft('draft-history');
      await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-history',
          lines: [
            PurchaseDraftLine(
              description: 'Historical',
              productId: productId,
              receiptQuantity: 10,
              packSize: 1,
              lineTotalCentavos: 3000,
            ),
          ],
        ),
      );
      final saleAfter = await db.select(db.sales).getSingle();
      final itemAfter = await db.select(db.saleItems).getSingle();
      expect(saleAfter.costCentavos, 400);
      expect(itemAfter.costCentavos, 400);
      final product = await (db.select(
        db.products,
      )..where((t) => t.id.equals(productId))).getSingle();
      expect(product.inventoryValueCentavos, 4600); // 2000-400+3000
      expect(product.onHandBaseQty, 18);
    },
  );

  test(
    'alias upsert updates one row for normalized supplier + description',
    () async {
      final aId = await h.createSimpleProduct(name: 'Product A');
      final bId = await h.createSimpleProduct(name: 'Product B');
      await insertDraft('draft-a');
      final first = await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-a',
          supplierName: 'Aling Rosa Store',
          lines: [
            PurchaseDraftLine(
              description: 'Coke 1.5L',
              productId: aId,
              receiptQuantity: 1,
              packSize: 12,
              lineTotalCentavos: 1200,
            ),
          ],
        ),
      );
      expect(first.alreadyConfirmed, isFalse);
      final aliasFirst = await db.select(db.supplierProductAliases).getSingle();
      expect(aliasFirst.supplierNameNormalized, 'aling rosa store');
      expect(aliasFirst.descriptionNormalized, 'coke 1 5l');
      expect(aliasFirst.productId, aId);
      expect(aliasFirst.packSize, 12);

      h.clock.current = h.clock.current.add(const Duration(minutes: 5));
      await insertDraft('draft-b');
      await h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-b',
          supplierName: '  ALING ROSA STORE!! ',
          lines: [
            PurchaseDraftLine(
              description: 'coke   1.5l',
              productId: bId,
              receiptQuantity: 1,
              packSize: 24,
              lineTotalCentavos: 2400,
            ),
          ],
        ),
      );
      final aliases = await db.select(db.supplierProductAliases).get();
      expect(aliases.length, 1);
      expect(aliases.single.id, aliasFirst.id);
      expect(aliases.single.productId, bId);
      expect(aliases.single.packSize, 24);
      expect(aliases.single.lastUsedAt, h.clock.now().toUtc());
    },
  );

  test('blocking validation and draft status prevent writes', () async {
    final productId = await h.createSimpleProduct();
    await insertDraft('draft-invalid');
    await insertDraft('draft-invalid-2');
    await insertDraft('draft-abandoned', status: 'abandoned');

    await expectLater(
      h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-invalid',
          lines: const [
            PurchaseDraftLine(
              description: 'Bag',
              skipped: true,
              receiptQuantity: 1,
              lineTotalCentavos: 100,
            ),
          ],
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-invalid',
          lines: [
            PurchaseDraftLine(
              description: 'Negative total',
              productId: productId,
              receiptQuantity: 1,
              packSize: 1,
              lineTotalCentavos: -1,
            ),
          ],
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-invalid',
          lines: [
            PurchaseDraftLine(
              description: 'Missing product',
              receiptQuantity: 1,
              packSize: 1,
              lineTotalCentavos: 100,
            ),
          ],
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(await db.select(db.stockPurchases).get(), isEmpty);

    await expectLater(
      h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-abandoned',
          lines: [
            PurchaseDraftLine(
              description: 'Abandoned',
              productId: productId,
              receiptQuantity: 1,
              packSize: 1,
              lineTotalCentavos: 100,
            ),
          ],
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      h.purchaseConfirm.confirm(
        draftWith(
          id: 'draft-missing',
          lines: [
            PurchaseDraftLine(
              description: 'Missing draft',
              productId: productId,
              receiptQuantity: 1,
              packSize: 1,
              lineTotalCentavos: 100,
            ),
          ],
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(await db.select(db.stockPurchases).get(), isEmpty);

    // Zero line total is allowed (free goods) and uses a draft only once.
    await h.purchaseConfirm.confirm(
      draftWith(
        id: 'draft-invalid-2',
        lines: [
          PurchaseDraftLine(
            description: 'Free',
            productId: productId,
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 0,
          ),
        ],
      ),
    );
    expect(await db.select(db.stockPurchases).get(), hasLength(1));
  });

  test('scan session ID is unique at the database level', () async {
    final productId = await h.createSimpleProduct();
    await insertDraft('draft-unique');
    await h.purchaseConfirm.confirm(
      draftWith(
        id: 'draft-unique',
        lines: [
          PurchaseDraftLine(
            description: 'One',
            productId: productId,
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 100,
          ),
        ],
      ),
    );
    final now = h.clock.now().toUtc();
    await expectLater(
      db
          .into(db.stockPurchases)
          .insert(
            StockPurchasesCompanion.insert(
              id: 'duplicate-scan',
              purchaseNo: 'P-999999',
              scanSessionId: const Value('draft-unique'),
              supplierName: const Value('Dup'),
              totalCostCentavos: 0,
              occurredAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });
}
