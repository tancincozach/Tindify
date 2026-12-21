import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:tindify/core/errors/app_exception.dart';
import 'package:tindify/features/purchases/domain/purchase_draft.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_draft_store.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_image_store.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_purchase_importer.dart';
import 'package:tindify/features/receipt_scanning/domain/parsed_receipt.dart';
import 'package:tindify/features/receipt_scanning/domain/product_match.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_draft_state.dart';

import '../helpers/test_helpers.dart';

void main() {
  late TestHarness h;
  late Directory root;
  late Directory sourceDir;
  late ReceiptImageStore images;
  late ReceiptDraftStore drafts;
  late ReceiptPurchaseImporter importer;
  late String productId;

  setUp(() async {
    h = await TestHarness.create();
    await h.onboarded();
    root = await Directory.systemTemp.createTemp('tindify_import_images_');
    sourceDir = await Directory.systemTemp.createTemp('tindify_import_src_');
    images = ReceiptImageStore(root);
    drafts = ReceiptDraftStore(h.db, h.ids, h.clock, images);
    importer = ReceiptPurchaseImporter(h.db, drafts, images, h.purchaseConfirm);
    productId = await h.createSimpleProduct(name: 'Coke', openingQty: 0);
  });

  tearDown(() async {
    await h.db.close();
    await root.delete(recursive: true);
    await sourceDir.delete(recursive: true);
  });

  var sourceCount = 0;
  Future<String> sourceImage({bool corrupt = false}) async {
    final file = File(p.join(sourceDir.path, 'r${sourceCount++}.jpg'));
    await file.writeAsBytes(
      corrupt
          ? [1, 2, 3, 4]
          : img.encodeJpg(img.Image(width: 3000, height: 1000)),
    );
    return file.path;
  }

  DraftLine coke({String id = 'l1', int qty = 2, int total = 15000}) =>
      DraftLine(
        id: id,
        description: const ReceiptValue.read('COKE 1.5L'),
        quantity: ReceiptValue.read(qty),
        unitPriceCentavos: ReceiptValue.read(total ~/ qty),
        lineTotalCentavos: ReceiptValue.read(total),
        productId: productId,
        productName: 'Coke',
        matchMethod: MatchMethod.exactName,
        productConfirmed: true,
      );

  ReceiptDraftState receipt({
    List<DraftLine>? lines,
    String number = 'OR-0001',
    String date = '2026-12-18',
    int total = 15000,
  }) => ReceiptDraftState(
    supplierName: const ReceiptValue.read('ACME TRADING'),
    receiptNumber: ReceiptValue.read(number),
    receiptDate: ReceiptValue.read(date),
    totalCentavos: ReceiptValue.read(total),
    lines: lines ?? [coke()],
  );

  Future<String> openDraft(
    ReceiptDraftState state, {
    bool withImage = true,
    bool corrupt = false,
  }) async {
    final id = await drafts.createDraft();
    if (withImage) {
      final rel = await images.saveWorkingImage(
        draftId: id,
        sourcePath: await sourceImage(corrupt: corrupt),
        deleteSource: true,
      );
      await drafts.setImagePath(id, rel);
    }
    expect(await drafts.saveDraftState(id, state.toJsonString()), isTrue);
    return id;
  }

  Future<int> onHand(String id) async {
    final product = await (h.db.select(
      h.db.products,
    )..where((t) => t.id.equals(id))).getSingle();
    return product.onHandBaseQty;
  }

  group('ReceiptPurchaseImporter.confirm', () {
    test('saves the purchase, keeps one resized image, removes working '
        'files', () async {
      final draftId = await openDraft(receipt());
      final result = await importer.confirm(draftId);

      expect(result.alreadyConfirmed, isFalse);
      expect(await onHand(productId), 2);
      final draft = (await drafts.getDraft(draftId))!;
      expect(draft.status, 'confirmed');

      final purchase = await (h.db.select(
        h.db.stockPurchases,
      )..where((t) => t.id.equals(result.purchaseId))).getSingle();
      expect(purchase.imagePath, images.purchasePathFor(draftId));
      final kept = File(images.absolutePath(purchase.imagePath!));
      expect(kept.existsSync(), isTrue);
      final decoded = img.decodeJpg(await kept.readAsBytes())!;
      expect(decoded.width, purchaseImageMaxLongEdge);
      expect(Directory(p.join(root.path, draftId)).existsSync(), isFalse);
    });

    test('confirming twice (also concurrently) creates one purchase', () async {
      final draftId = await openDraft(receipt());
      final results = await Future.wait([
        importer.confirm(draftId),
        importer.confirm(draftId),
      ]);
      final again = await importer.confirm(draftId);

      expect({for (final r in results) r.purchaseId}, {again.purchaseId});
      expect(again.alreadyConfirmed, isTrue);
      expect(await h.db.select(h.db.stockPurchases).get(), hasLength(1));
      expect(await onHand(productId), 2);
    });

    test('retry after a crash before cleanup removes working files', () async {
      final draftId = await openDraft(receipt());
      final first = await importer.confirm(draftId);
      // Simulate files left behind by an app killed right after the commit.
      final leftover = File(p.join(root.path, draftId, 'working.jpg'));
      await leftover.create(recursive: true);

      final again = await importer.confirm(draftId);
      expect(again.purchaseId, first.purchaseId);
      expect(again.alreadyConfirmed, isTrue);
      expect(Directory(p.join(root.path, draftId)).existsSync(), isFalse);
    });

    test('failures carry a typed problem for localized messages', () async {
      await h.catalog.archiveProduct(productId);
      final draftId = await openDraft(receipt());
      await expectLater(
        importer.confirm(draftId),
        throwsA(
          isA<PurchaseLineException>()
              .having(
                (e) => e.problem,
                'problem',
                PurchaseLineProblem.productArchived,
              )
              .having((e) => e.lineNumber, 'line', 1)
              .having((e) => e.productName, 'name', 'Coke'),
        ),
      );
      final blocked = await openDraft(
        receipt(lines: [coke().copyWith(productConfirmed: false)]),
      );
      await expectLater(
        importer.confirm(blocked),
        throwsA(
          isA<ReceiptImportException>().having(
            (e) => e.problem,
            'problem',
            ReceiptImportProblem.blocked,
          ),
        ),
      );
    });

    test('blocked draft is rejected and changes nothing', () async {
      final unconfirmed = coke().copyWith(productConfirmed: false);
      final draftId = await openDraft(receipt(lines: [unconfirmed]));
      await expectLater(
        importer.confirm(draftId),
        throwsA(isA<ValidationException>()),
      );
      expect(await h.db.select(h.db.stockPurchases).get(), isEmpty);
      expect((await drafts.getDraft(draftId))!.status, 'draft');
      expect(Directory(p.join(root.path, 'purchases')).existsSync(), isFalse);
    });

    test('failed confirmation removes the kept image it wrote', () async {
      await h.catalog.archiveProduct(productId);
      final draftId = await openDraft(receipt());
      await expectLater(
        importer.confirm(draftId),
        throwsA(isA<ValidationException>()),
      );
      expect(
        File(images.absolutePath(images.purchasePathFor(draftId))).existsSync(),
        isFalse,
      );
      // The working photo stays so the owner can fix the draft and retry.
      final draft = (await drafts.getDraft(draftId))!;
      expect(draft.status, 'draft');
      expect(images.exists(draft.imagePath), isTrue);
    });

    test('unreadable photo does not block the purchase', () async {
      final draftId = await openDraft(receipt(), corrupt: true);
      final result = await importer.confirm(draftId);
      final purchase = await (h.db.select(
        h.db.stockPurchases,
      )..where((t) => t.id.equals(result.purchaseId))).getSingle();
      expect(purchase.imagePath, isNull);
      expect(await onHand(productId), 2);
    });

    test('closed draft cannot be confirmed', () async {
      final draftId = await openDraft(receipt());
      await drafts.abandonDraft(draftId);
      await expectLater(
        importer.confirm(draftId),
        throwsA(isA<ValidationException>()),
      );
    });

    test('loadSummary returns the purchase lines with product names', () async {
      final draftId = await openDraft(receipt());
      final result = await importer.confirm(draftId);
      final summary = (await importer.loadSummary(result.purchaseId))!;
      expect(summary.purchase.purchaseNo, result.purchaseNo);
      expect(summary.lines.single.productName, 'Coke');
      expect(summary.lines.single.item.baseQty, 2);
      expect(await importer.loadSummary('missing'), isNull);
    });
  });

  group('findPossibleDuplicates', () {
    test('matches supplier + receipt number, or date + total', () async {
      final first = await importer.confirm(await openDraft(receipt()));

      final sameNumber = receipt(
        number: ' or-0001 ',
        date: '2026-12-01',
        total: 99900,
      );
      expect(await importer.findPossibleDuplicates(sameNumber), [
        first.purchaseNo,
      ]);

      final sameDateTotal = receipt(number: 'OTHER-9');
      expect(await importer.findPossibleDuplicates(sameDateTotal), [
        first.purchaseNo,
      ]);

      final different = receipt(
        number: 'OTHER-9',
        date: '2026-12-01',
        total: 99900,
      );
      expect(await importer.findPossibleDuplicates(different), isEmpty);
    });

    test('ignores its own scan session', () async {
      final draftId = await openDraft(receipt());
      await importer.confirm(draftId);
      expect(
        await importer.findPossibleDuplicates(
          receipt(),
          excludeScanSessionId: draftId,
        ),
        isEmpty,
      );
    });
  });

  group('PurchaseConfirmService product resolution', () {
    late String sessionId;
    setUp(() async => sessionId = await drafts.createDraft());

    PurchaseDraft draft(List<PurchaseDraftLine> lines) => PurchaseDraft(
      scanSessionId: sessionId,
      supplierName: 'ACME',
      lines: lines,
    );

    test('lines sharing a new-product key create one product', () async {
      final piece = await h.unitId('piece');
      final input = NewProductInput(
        key: 'new:soap',
        name: 'Safeguard Soap',
        referenceCostCentavos: 3000,
        referenceCostBaseQty: 1,
        units: [
          NewProductUnitInput(
            unitId: piece,
            factor: 1,
            priceCentavos: 4000,
            isBase: true,
            isDefaultSale: true,
          ),
        ],
      );
      await h.purchaseConfirm.confirm(
        draft([
          PurchaseDraftLine(
            description: 'SAFEGUARD',
            receiptQuantity: 2,
            packSize: 1,
            lineTotalCentavos: 6000,
            newProduct: input,
          ),
          PurchaseDraftLine(
            description: 'SAFEGUARD PROMO',
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 2500,
            newProduct: input,
          ),
        ]),
      );
      final soaps = await (h.db.select(
        h.db.products,
      )..where((t) => t.name.equals('Safeguard Soap'))).get();
      expect(soaps, hasLength(1));
      expect(soaps.single.onHandBaseQty, 3);
    });

    test('a unit of another product is rejected', () async {
      final other = await h.createSimpleProduct(name: 'Sprite');
      final otherUnit = await h.onlyUnitId(other);
      await expectLater(
        h.purchaseConfirm.confirm(
          draft([
            PurchaseDraftLine(
              description: 'COKE',
              productId: productId,
              productUnitId: otherUnit,
              receiptQuantity: 1,
              packSize: 1,
              lineTotalCentavos: 1000,
            ),
          ]),
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(await h.db.select(h.db.stockPurchases).get(), isEmpty);
    });

    test('the base unit is recorded when no unit is given', () async {
      final result = await h.purchaseConfirm.confirm(
        draft([
          PurchaseDraftLine(
            description: 'COKE',
            productId: productId,
            receiptQuantity: 1,
            packSize: 1,
            lineTotalCentavos: 1000,
          ),
        ]),
      );
      final item = await (h.db.select(
        h.db.stockPurchaseItems,
      )..where((t) => t.stockPurchaseId.equals(result.purchaseId))).getSingle();
      expect(item.productUnitId, await h.onlyUnitId(productId));
    });
  });

  group('ReceiptDraftStore housekeeping', () {
    test('a confirmed draft is never abandoned', () async {
      final draftId = await openDraft(receipt());
      await importer.confirm(draftId);
      expect(await drafts.abandonDraft(draftId), isFalse);
      expect((await drafts.getDraft(draftId))!.status, 'confirmed');
    });

    test('drafts without an image are abandoned; others kept', () async {
      final empty = await drafts.createDraft();
      final kept = await openDraft(receipt());
      expect(await drafts.abandonDraftsWithoutImage(), 1);
      expect((await drafts.getDraft(empty))!.status, 'abandoned');
      expect((await drafts.getDraft(kept))!.status, 'draft');
    });

    test('updateState saves nothing when the edit no longer applies', () async {
      final draftId = await openDraft(receipt());
      final before = (await drafts.getDraft(draftId))!.draftStateJson;
      expect(await drafts.updateState(draftId, (s) => null), isFalse);
      expect((await drafts.getDraft(draftId))!.draftStateJson, before);
    });

    test('updateState edits only open drafts', () async {
      final draftId = await openDraft(receipt());
      expect(
        await drafts.updateState(draftId, (s) => s.removeLine('l1')),
        isTrue,
      );
      expect(
        ReceiptDraftStore.decodeState(await drafts.getDraft(draftId))!.lines,
        isEmpty,
      );
      await drafts.abandonDraft(draftId);
      expect(await drafts.updateState(draftId, (s) => s), isFalse);
    });

    test(
      'orphan sweep keeps open drafts and referenced purchase images',
      () async {
        final open = await openDraft(receipt());
        final confirmedId = await openDraft(receipt(number: 'OR-2'));
        final confirmed = await importer.confirm(confirmedId);

        // Leftovers from a crash: a closed draft's folder and an
        // unreferenced purchase image.
        final closed = await drafts.createDraft();
        await drafts.abandonDraft(closed);
        final closedDir = Directory(p.join(root.path, closed));
        await closedDir.create(recursive: true);
        await File(p.join(closedDir.path, 'x.jpg')).writeAsBytes([1]);
        final stray = File(
          images.absolutePath(images.purchasePathFor('ghost')),
        );
        await stray.writeAsBytes([1]);

        expect(await drafts.sweepOrphanImages(), greaterThanOrEqualTo(2));
        expect(closedDir.existsSync(), isFalse);
        expect(stray.existsSync(), isFalse);
        expect(images.exists((await drafts.getDraft(open))!.imagePath), isTrue);
        final purchase = await (h.db.select(
          h.db.stockPurchases,
        )..where((t) => t.id.equals(confirmed.purchaseId))).getSingle();
        expect(
          File(images.absolutePath(purchase.imagePath!)).existsSync(),
          isTrue,
        );
      },
    );
  });
}
