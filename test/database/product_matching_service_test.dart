import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/features/products/data/catalog_service.dart';
import 'package:tindify/features/purchases/domain/purchase_draft.dart';
import 'package:tindify/features/receipt_scanning/data/product_matching_service.dart';
import 'package:tindify/features/receipt_scanning/domain/product_match.dart';
import 'package:tindify/features/receipt_scanning/domain/review_reason.dart';

import '../helpers/test_helpers.dart';

void main() {
  late TestHarness h;
  late AppDatabase db;
  late ProductMatchingService service;

  setUp(() async {
    h = await TestHarness.create();
    db = h.db;
    service = ProductMatchingService(db);
    await h.onboarded();
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> createProduct(
    String name, {
    String? sku,
    String? barcode,
  }) async {
    final piece = await h.unitId('piece');
    return h.catalog.createProduct(
      ProductDraft(
        name: name,
        sku: sku,
        referenceCostCentavos: 100,
        referenceCostBaseQty: 1,
        units: [
          ProductUnitDraft(
            unitId: piece,
            factor: 1,
            priceCentavos: 1000,
            barcode: barcode,
            isBase: true,
            isDefaultSale: true,
          ),
        ],
      ),
    );
  }

  Future<void> insertAlias(
    String supplierKey,
    String descriptionKey,
    String productId, {
    int packSize = 1,
  }) async {
    final now = h.clock.now().toUtc();
    await db
        .into(db.supplierProductAliases)
        .insert(
          SupplierProductAliasesCompanion.insert(
            id: h.ids.next(),
            supplierNameNormalized: supplierKey,
            descriptionNormalized: descriptionKey,
            productId: productId,
            packSize: Value(packSize),
            lastUsedAt: now,
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  test('aliases are filtered by supplier', () async {
    final coffee = await createProduct('Nescafe Classic 25g');
    final milk = await createProduct('Bear Brand 33g');
    await insertAlias('aling rosa', 'kape', coffee, packSize: 24);
    await insertAlias('puregold', 'kape', milk, packSize: 12);

    final rosa = await service.loadMatcher(supplierName: '  ALING  Rosa ');
    final rosaHit = rosa.match(description: 'KAPE');
    expect(rosaHit.method, MatchMethod.alias);
    expect(rosaHit.productId, coffee);
    expect(rosaHit.packSize, 24);

    final puregold = await service.loadMatcher(supplierName: 'Puregold');
    expect(puregold.match(description: 'kape').productId, milk);
    expect(puregold.match(description: 'kape').packSize, 12);

    final other = await service.loadMatcher(supplierName: 'Mang Tonyo');
    expect(other.match(description: 'KAPE').method, MatchMethod.none);
  });

  test('no supplier name loads no aliases', () async {
    final coffee = await createProduct('Nescafe Classic 25g');
    await insertAlias('aling rosa', 'kape', coffee);
    for (final name in [null, '', '  ']) {
      final matcher = await service.loadMatcher(supplierName: name);
      expect(matcher.match(description: 'KAPE').method, MatchMethod.none);
    }
  });

  test('loads SKUs and active barcodes, skips archived products', () async {
    final sardines = await createProduct(
      'Ligo Sardines 155g',
      sku: 'LIGO-155',
      barcode: '4800024556017',
    );
    final cola = await createProduct('Coca-Cola 1.5L');
    final colaUnit = await h.onlyUnitId(cola);
    await (db.update(db.productUnits)..where((t) => t.id.equals(colaUnit)))
        .write(const ProductUnitsCompanion(barcode: Value('4801981116058')));
    final archived = await createProduct(
      'Old Biscuit 100g',
      barcode: '4800000000001',
    );
    await h.catalog.archiveProduct(archived);
    await insertAlias('aling rosa', 'old bisc', archived);

    final gum = await createProduct('Gum', barcode: '4800000000002');
    final gumUnit = await h.onlyUnitId(gum);
    await (db.update(db.productUnits)..where((t) => t.id.equals(gumUnit)))
        .write(ProductUnitsCompanion(archivedAt: Value(h.clock.now())));

    final matcher = await service.loadMatcher(supplierName: 'Aling Rosa');
    expect(
      matcher.match(description: 'item', code: '4800000000002').productId,
      isNull,
      reason: 'archived unit barcodes are not loaded',
    );

    final byBarcode = matcher.match(
      description: 'COKE 1.5',
      code: '4801981116058',
    );
    expect(byBarcode.method, MatchMethod.barcode);
    expect(byBarcode.productId, cola);
    expect(
      matcher.match(description: '4800024556017 SARDINES').productId,
      sardines,
    );
    expect(
      matcher.match(description: 'x', code: 'ligo-155').method,
      MatchMethod.sku,
    );

    expect(
      matcher.match(description: 'item', code: '4800000000001').productId,
      isNull,
    );
    final stale = matcher.match(description: 'OLD BISC');
    expect(stale.productId, isNull);
    expect(stale.reasons, contains(ReviewReason.aliasProductArchived));
    expect(matcher.search('biscuit'), isEmpty);
  });

  test('alias written by a confirmed purchase matches the next scan', () async {
    final candy = await createProduct('Candy');
    final now = h.clock.now().toUtc();
    await db
        .into(db.receiptDrafts)
        .insert(
          ReceiptDraftsCompanion.insert(
            id: 'draft-1',
            status: const Value('draft'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await h.purchaseConfirm.confirm(
      PurchaseDraft(
        scanSessionId: 'draft-1',
        supplierName: ' Aling Rosa ',
        receiptNumber: 'OR-001',
        receiptDate: '2026-12-19',
        lines: [
          PurchaseDraftLine(
            description: 'CANDY CASE (72S)',
            productId: candy,
            receiptQuantity: 1,
            packSize: 72,
            lineTotalCentavos: 85000,
          ),
        ],
      ),
    );

    final matcher = await service.loadMatcher(supplierName: 'aling rosa');
    final result = matcher.match(description: 'Candy Case 72s');
    expect(result.method, MatchMethod.alias);
    expect(result.productId, candy);
    expect(result.packSize, 72);
    expect(result.needsConfirmation, isFalse);

    final otherSupplier = await service.loadMatcher(supplierName: 'Puregold');
    expect(
      otherSupplier.match(description: 'Candy Case 72s').method,
      isNot(MatchMethod.alias),
    );
  });
}
