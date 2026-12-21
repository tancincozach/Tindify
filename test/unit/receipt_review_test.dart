import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/purchases/domain/purchase_draft.dart';
import 'package:tindify/features/receipt_scanning/domain/parsed_receipt.dart';
import 'package:tindify/features/receipt_scanning/domain/product_match.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_draft_state.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_review.dart';
import 'package:tindify/features/receipt_scanning/domain/review_reason.dart';

DraftLine line({
  String id = 'l1',
  String description = 'COKE 1.5L',
  int? qty = 2,
  int? unit = 7500,
  int? total = 15000,
  String? productId = 'p1',
  bool confirmed = true,
  bool skipped = false,
  int packSize = 1,
  NewProductInput? newProduct,
  Set<ReviewReason> parseReasons = const {},
  Set<ReviewReason> matchReasons = const {},
}) => DraftLine(
  id: id,
  description: ReceiptValue.read(description),
  quantity: qty == null ? const ReceiptValue.missing() : ReceiptValue.read(qty),
  unitPriceCentavos: unit == null
      ? const ReceiptValue.missing()
      : ReceiptValue.read(unit),
  lineTotalCentavos: total == null
      ? const ReceiptValue.missing()
      : ReceiptValue.read(total),
  packSize: packSize,
  productId: productId,
  productName: productId == null ? null : 'Product $productId',
  matchMethod: productId == null ? MatchMethod.none : MatchMethod.exactName,
  productConfirmed: confirmed && productId != null,
  skipped: skipped,
  newProduct: newProduct,
  parseReasons: parseReasons,
  matchReasons: matchReasons,
);

ReceiptDraftState state(
  List<DraftLine> lines, {
  int? subtotal,
  int? discount,
  int? tax,
  int? total,
  bool vatOnTop = false,
  String? date = '2026-12-18',
  Set<ReviewReason> dateReasons = const {},
}) => ReceiptDraftState(
  supplierName: const ReceiptValue.read('ACME TRADING'),
  receiptNumber: const ReceiptValue.read('OR-0001'),
  receiptDate: date == null
      ? const ReceiptValue.missing()
      : ReceiptValue.read(date, reasons: dateReasons),
  subtotalCentavos: subtotal == null
      ? const ReceiptValue.missing()
      : ReceiptValue.read(subtotal),
  discountCentavos: discount == null
      ? const ReceiptValue.missing()
      : ReceiptValue.read(discount),
  taxCentavos: tax == null
      ? const ReceiptValue.missing()
      : ReceiptValue.read(tax),
  totalCentavos: total == null
      ? const ReceiptValue.missing()
      : ReceiptValue.read(total),
  vatAddedOnTop: vatOnTop,
  lines: lines,
);

NewProductInput newInput(String key, String name) => NewProductInput(
  key: key,
  name: name,
  units: const [],
  referenceCostCentavos: 1000,
  referenceCostBaseQty: 1,
);

Set<WarningKind> kinds(List<ReviewWarning> warnings) => {
  for (final w in warnings) w.kind,
};

void main() {
  group('lineStatus and lineReasons', () {
    test('clean, confirmed line is matched', () {
      final l = line();
      expect(lineReasons(l), isEmpty);
      expect(lineStatus(l), LineStatus.matched);
    });

    test('line without a product is unmatched', () {
      final l = line(productId: null);
      expect(lineStatus(l), LineStatus.unmatched);
      expect(lineReasons(l), contains(ReviewReason.unmatched));
    });

    test('suggested (unconfirmed) product needs review', () {
      final l = line(confirmed: false, matchReasons: {ReviewReason.fuzzyMatch});
      expect(lineStatus(l), LineStatus.needsReview);
      expect(lineReasons(l), contains(ReviewReason.fuzzyMatch));
    });

    test('arithmetic mismatch beyond 1 centavo needs review', () {
      expect(
        lineReasons(line(total: 15002)),
        contains(ReviewReason.arithmeticMismatch),
      );
      expect(
        lineReasons(line(total: 15001)),
        isNot(contains(ReviewReason.arithmeticMismatch)),
      );
    });

    test('missing values and zero price are recomputed from values', () {
      final reasons = lineReasons(line(qty: null, unit: null, total: 0));
      expect(
        reasons,
        containsAll({
          ReviewReason.missingQuantity,
          ReviewReason.missingUnitPrice,
          ReviewReason.zeroPrice,
        }),
      );
    });

    test('owner edit clears parse reasons and marks manually corrected', () {
      final read = line(parseReasons: {ReviewReason.lowOcrConfidence});
      expect(lineStatus(read), LineStatus.needsReview);
      final edited = read.copyWith(
        quantity: const ReceiptValue.entered(2),
        userEdited: true,
      );
      expect(lineReasons(edited), isEmpty);
      expect(lineStatus(edited), LineStatus.manuallyCorrected);
    });

    test('choosing a product keeps read-time reasons on the values', () {
      final read = line(
        confirmed: false,
        parseReasons: {ReviewReason.lowOcrConfidence},
        matchReasons: {ReviewReason.fuzzyMatch},
      );
      final chosen = read.withChosenProduct(
        productId: 'p9',
        productName: 'Other',
      );
      expect(chosen.userEdited, isFalse);
      expect(lineReasons(chosen), {ReviewReason.lowOcrConfidence});
      expect(lineStatus(chosen), LineStatus.needsReview);
    });

    test('owner-chosen product on a clean line is manually corrected', () {
      final fuzzy = line(
        confirmed: false,
        matchReasons: {ReviewReason.fuzzyMatch},
      ).copyWith(matchMethod: MatchMethod.fuzzy);
      final confirmed = fuzzy.withChosenProduct(
        productId: 'p1',
        productName: 'Product p1',
      );
      expect(lineStatus(confirmed), LineStatus.manuallyCorrected);
      // Replacing an automatic match is also the owner's choice.
      final replaced = line().withChosenProduct(
        productId: 'p2',
        productName: 'Product p2',
      );
      expect(replaced.matchMethod, MatchMethod.none);
      expect(lineStatus(replaced), LineStatus.manuallyCorrected);
      // Re-confirming the automatic match keeps it "Matched".
      expect(
        lineStatus(
          line().withChosenProduct(productId: 'p1', productName: 'Product p1'),
        ),
        LineStatus.matched,
      );
    });

    test('skipped line has no reasons', () {
      final l = line(productId: null, total: null, skipped: true);
      expect(lineReasons(l), isEmpty);
      expect(lineStatus(l), LineStatus.skipped);
    });
  });

  group('blockingIssues', () {
    test('clean receipt has none', () {
      expect(blockingIssues(state([line()])), isEmpty);
    });

    test('no non-skipped lines blocks', () {
      expect(blockingIssues(state([line(skipped: true)])), [
        const BlockingIssue(BlockingKind.noItemLines),
      ]);
    });

    test('per-line problems are reported with 1-based line numbers', () {
      final issues = blockingIssues(
        state([
          line(),
          line(id: 'l2', productId: null, qty: 0, total: null, packSize: 0),
        ]),
      );
      expect(
        issues,
        containsAll(const [
          BlockingIssue(BlockingKind.noConfirmedProduct, lineNumber: 2),
          BlockingIssue(BlockingKind.invalidQuantity, lineNumber: 2),
          BlockingIssue(BlockingKind.missingLineTotal, lineNumber: 2),
          BlockingIssue(BlockingKind.invalidPackSize, lineNumber: 2),
        ]),
      );
      expect(issues.where((i) => i.lineNumber == 1), isEmpty);
    });

    test('unconfirmed suggestion blocks until confirmed', () {
      expect(blockingIssues(state([line(confirmed: false)])), [
        const BlockingIssue(BlockingKind.noConfirmedProduct, lineNumber: 1),
      ]);
    });

    test('skipped lines are ignored even when incomplete', () {
      expect(
        blockingIssues(
          state([
            line(),
            line(id: 'bag', productId: null, total: null, skipped: true),
          ]),
        ),
        isEmpty,
      );
    });

    test('discount larger than the item lines blocks', () {
      expect(blockingIssues(state([line()], discount: 15001)), [
        const BlockingIssue(BlockingKind.discountTooLarge),
      ]);
      expect(blockingIssues(state([line()], discount: 15000)), isEmpty);
    });
  });

  group('reviewWarnings', () {
    const today = '2026-12-19';

    test('consistent receipt has no warnings', () {
      expect(
        reviewWarnings(
          state([line()], subtotal: 15000, total: 15000),
          today: today,
        ),
        isEmpty,
      );
    });

    test('subtotal may be printed before or after the discount', () {
      for (final subtotal in [15000, 14000]) {
        expect(
          kinds(
            reviewWarnings(
              state([line()], subtotal: subtotal, discount: 1000, total: 14000),
              today: today,
            ),
          ),
          isNot(contains(WarningKind.subtotalMismatch)),
        );
      }
      expect(
        kinds(reviewWarnings(state([line()], subtotal: 12000), today: today)),
        contains(WarningKind.subtotalMismatch),
      );
    });

    test('total mismatch reports printed vs computed', () {
      final w = reviewWarnings(
        state([line()], total: 16000),
        today: today,
      ).singleWhere((w) => w.kind == WarningKind.totalMismatch);
      expect(w.expectedCentavos, 16000);
      expect(w.actualCentavos, 15000);
    });

    test('VAT added on top is included in the total and warned', () {
      final s = state([line()], tax: 1800, total: 16800, vatOnTop: true);
      expect(computeTotals(s).purchaseCentavos, 16800);
      expect(kinds(reviewWarnings(s, today: today)), {
        WarningKind.vatAddedOnTop,
      });
    });

    test('date warnings: missing, future, ambiguous', () {
      expect(
        kinds(reviewWarnings(state([line()], date: null), today: today)),
        contains(WarningKind.missingDate),
      );
      expect(
        kinds(
          reviewWarnings(state([line()], date: '2026-12-20'), today: today),
        ),
        contains(WarningKind.futureDate),
      );
      expect(
        kinds(
          reviewWarnings(
            state([line()], dateReasons: {ReviewReason.ambiguousDate}),
            today: today,
          ),
        ),
        contains(WarningKind.ambiguousDate),
      );
    });

    test('line warnings and duplicates are listed', () {
      final warnings = reviewWarnings(
        state([line(total: 16000), line(id: 'l2', total: 0, unit: 0)]),
        today: today,
        duplicatePurchaseNumbers: const ['PO-0003'],
      );
      expect(
        kinds(warnings),
        containsAll({
          WarningKind.arithmeticMismatch,
          WarningKind.zeroPrice,
          WarningKind.possibleDuplicate,
        }),
      );
      expect(
        warnings.firstWhere((w) => w.kind == WarningKind.zeroPrice).lineNumber,
        2,
      );
    });
  });

  group('computeTotals', () {
    test('counts stock units, products, skipped lines and discount', () {
      final s = state([
        line(qty: 2, packSize: 12),
        line(id: 'l2', productId: 'p1', total: 5000, qty: 1, unit: 5000),
        line(
          id: 'l3',
          productId: null,
          confirmed: false,
          qty: 1,
          unit: 3000,
          total: 3000,
          newProduct: newInput('new:a', 'Soap'),
        ),
        line(id: 'bag', productId: null, qty: 1, total: 500, skipped: true),
      ], discount: 1000);
      final t = computeTotals(s);
      expect(t.itemLineCount, 3);
      expect(t.skippedLineCount, 1);
      expect(t.stockUnits, 2 * 12 + 1 + 1);
      expect(t.matchedProductCount, 1);
      expect(t.newProductCount, 1);
      // Skipped lines stay in the money totals so they match the paper.
      expect(t.linesCentavos, 15000 + 5000 + 3000 + 500);
      expect(t.purchaseCentavos, 23500 - 1000);
    });
  });

  group('toPurchaseDraft', () {
    test('maps confirmed products and drops products from skipped lines', () {
      final draft = toPurchaseDraft(
        state([
          line(),
          line(id: 'l2', confirmed: false),
          line(id: 'bag', skipped: true),
        ]).copyWith(supplierName: const ReceiptValue.entered('  ')),
        scanSessionId: 's1',
        imagePath: 'purchases/s1.jpg',
      );
      expect(draft.scanSessionId, 's1');
      expect(draft.imagePath, 'purchases/s1.jpg');
      expect(draft.supplierName, '');
      expect(draft.lines.map((l) => l.productId), ['p1', null, null]);
      expect(draft.lines.last.skipped, isTrue);
    });
  });

  group('buildInitialDraftState', () {
    test('automatic matches are confirmed, fuzzy matches are suggestions', () {
      var n = 0;
      final s = buildInitialDraftState(
        parsed: const ParsedReceipt(
          supplierName: ReceiptValue.read('ACME'),
          lines: [
            ParsedReceiptLine(
              description: 'COKE',
              quantity: ReceiptValue.read(1),
              lineTotalCentavos: ReceiptValue.read(7500),
            ),
            ParsedReceiptLine(description: 'SPRTE'),
            ParsedReceiptLine(description: 'MYSTERY'),
          ],
        ),
        matches: const [
          ProductMatchResult(
            method: MatchMethod.alias,
            productId: 'p1',
            packSize: 12,
          ),
          ProductMatchResult(
            method: MatchMethod.fuzzy,
            productId: 'p2',
            candidates: [
              MatchCandidate(
                productId: 'p2',
                productName: 'Sprite',
                score: 0.8,
              ),
            ],
            reasons: {ReviewReason.fuzzyMatch},
          ),
        ],
        newLineId: () => 'line-${n++}',
        productNames: const {'p1': 'Coke'},
      );
      expect(s.lines.map((l) => l.id), ['line-0', 'line-1', 'line-2']);
      expect(s.lines[0].productConfirmed, isTrue);
      expect(s.lines[0].packSize, 12);
      expect(s.lines[0].packSizeFromAlias, isTrue);
      expect(s.lines[0].productName, 'Coke');
      expect(s.lines[1].productConfirmed, isFalse);
      expect(s.lines[1].productName, 'Sprite');
      expect(lineStatus(s.lines[1]), LineStatus.needsReview);
      expect(s.lines[2].productId, isNull);
      expect(lineStatus(s.lines[2]), LineStatus.unmatched);
    });
  });

  group('ReceiptDraftState JSON', () {
    test('round-trips every field', () {
      final original = state(
        [
          line(parseReasons: {ReviewReason.lowOcrConfidence}),
          line(
            id: 'l2',
            productId: null,
            confirmed: false,
            newProduct: newInput('new:l2', 'Soap'),
          ),
          line(id: 'bag', skipped: true),
        ],
        subtotal: 1,
        discount: 2,
        tax: 3,
        total: 4,
        vatOnTop: true,
        dateReasons: {ReviewReason.ambiguousDate},
      );
      final copy = ReceiptDraftState.fromJsonString(original.toJsonString());
      expect(copy.toJsonString(), original.toJsonString());
      expect(copy.lines[1].newProduct?.key, 'new:l2');
      expect(copy.receiptDate.reasons, contains(ReviewReason.ambiguousDate));
      expect(copy.vatAddedOnTop, isTrue);
    });

    test('rejects a draft written by a newer app version', () {
      final json = state([line()]).toJson()..['version'] = 999;
      expect(
        () => ReceiptDraftState.fromJson(json),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
