import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/errors/app_exception.dart';
import 'package:tindify/features/purchases/domain/alias_normalization.dart';
import 'package:tindify/features/purchases/domain/purchase_draft.dart';
import 'package:tindify/features/purchases/domain/receipt_cost_allocation.dart';

void main() {
  group('allocateProportionallyByLargestLine', () {
    test('proportional shares with leftover to the largest line', () {
      expect(allocateProportionallyByLargestLine(10, [10, 20, 30]), [1, 3, 6]);
      expect(allocateProportionallyByLargestLine(100, [500, 300, 200]), [
        50,
        30,
        20,
      ]);
    });

    test(
      'leftover centavos go one each to largest lines without exceeding weight',
      () {
        // Equal lines: floor shares are 0, leftover 2 goes to first two lines
        // (both are tied-largest and each can absorb 1).
        expect(allocateProportionallyByLargestLine(2, [1, 1, 1]), [1, 1, 0]);
        expect(
          allocateProportionallyByLargestLine(2, [
            1,
            1,
            1,
          ]).fold<int>(0, (sum, value) => sum + value),
          2,
        );
      },
    );

    test('parts always sum exactly to the adjustment', () {
      for (final amount in [0, 1, 7, 100, 999]) {
        for (final weights in [
          [1],
          [1, 1],
          [1, 2, 3],
          [100, 200, 300, 400],
          [0, 50, 0, 25],
        ]) {
          final total = weights.fold<int>(0, (a, b) => a + b);
          if (amount > total) continue;
          final parts = allocateProportionallyByLargestLine(amount, weights);
          expect(parts.fold<int>(0, (a, b) => a + b), amount);
          for (var i = 0; i < parts.length; i++) {
            expect(parts[i], lessThanOrEqualTo(weights[i]));
          }
        }
      }
    });

    test('rejects negative or oversized adjustments', () {
      expect(
        () => allocateProportionallyByLargestLine(-1, [100]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => allocateProportionallyByLargestLine(101, [100]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => allocateProportionallyByLargestLine(1, [0, 0]),
        throwsA(isA<ValidationException>()),
      );
    });
  });

  group('pricePurchaseLines', () {
    test(
      'pack size converts receipt quantity to stock units and unit cost',
      () {
        final priced = pricePurchaseLines(
          lineTotalsCentavos: [85000],
          receiptQuantities: [1],
          packSizes: [72],
        );
        expect(priced.single.stockQuantity, 72);
        expect(priced.single.netLineCostCentavos, 85000);
        expect(priced.single.purchaseUnitCostCentavos, 1181);
        expect(priced.single.allocatedAdjustmentCentavos, 0);
      },
    );

    test('discount allocation produces net costs and rounded unit costs', () {
      final priced = pricePurchaseLines(
        lineTotalsCentavos: [1000, 2000, 3000],
        receiptQuantities: [2, 4, 6],
        packSizes: [1, 2, 3],
        discountCentavos: 10,
      );
      expect(priced.map((p) => p.discountAllocationCentavos), [1, 3, 6]);
      expect(priced.map((p) => p.netLineCostCentavos), [999, 1997, 2994]);
      expect(priced.map((p) => p.stockQuantity), [2, 8, 18]);
      expect(priced[0].purchaseUnitCostCentavos, 500); // 999/2 = 499.5 -> 500
      expect(priced[1].purchaseUnitCostCentavos, 250); // 1997/8 = 249.625
      expect(priced[2].purchaseUnitCostCentavos, 166); // 2994/18 = 166.33
    });

    test('exclusive VAT is spread with opposite sign', () {
      final priced = pricePurchaseLines(
        lineTotalsCentavos: [1000, 2000],
        receiptQuantities: [1, 1],
        packSizes: [1, 1],
        exclusiveVatCentavos: 300,
      );
      expect(priced[0].exclusiveVatAllocationCentavos, 100);
      expect(priced[1].exclusiveVatAllocationCentavos, 200);
      expect(priced[0].allocatedAdjustmentCentavos, -100);
      expect(priced[1].allocatedAdjustmentCentavos, -200);
      expect(priced[0].netLineCostCentavos, 1100);
      expect(priced[1].netLineCostCentavos, 2200);
    });

    test('zero-price line is allowed and costs zero', () {
      final priced = pricePurchaseLines(
        lineTotalsCentavos: [0, 500],
        receiptQuantities: [1, 1],
        packSizes: [1, 1],
      );
      expect(priced[0].netLineCostCentavos, 0);
      expect(priced[0].purchaseUnitCostCentavos, 0);
    });

    test('rounds half-centavo upward', () {
      final priced = pricePurchaseLines(
        lineTotalsCentavos: [101],
        receiptQuantities: [2],
        packSizes: [1],
      );
      expect(priced.single.purchaseUnitCostCentavos, 51);
    });
  });

  group('validatePurchaseDraft', () {
    PurchaseDraft draftWith(List<PurchaseDraftLine> lines) => PurchaseDraft(
      scanSessionId: 'draft-1',
      supplierName: 'Supplier',
      lines: lines,
    );

    test('blocks empty or only-skipped purchases', () {
      expect(validatePurchaseDraft(draftWith([])), isNotEmpty);
      final onlySkipped = draftWith([
        const PurchaseDraftLine(
          description: 'Bag',
          skipped: true,
          receiptQuantity: 1,
          packSize: 1,
          lineTotalCentavos: 100,
        ),
      ]);
      expect(validatePurchaseDraft(onlySkipped), isNotEmpty);
    });

    test(
      'blocks missing product, invalid quantity, pack size and line total',
      () {
        expect(
          validatePurchaseDraft(
            draftWith([
              const PurchaseDraftLine(
                description: 'A',
                receiptQuantity: 1,
                packSize: 1,
                lineTotalCentavos: 100,
              ),
            ]),
          ),
          isNotEmpty,
        );
        expect(
          validatePurchaseDraft(
            draftWith([
              const PurchaseDraftLine(
                description: 'A',
                productId: 'p1',
                receiptQuantity: 0,
                packSize: 1,
                lineTotalCentavos: 100,
              ),
            ]),
          ),
          isNotEmpty,
        );
        expect(
          validatePurchaseDraft(
            draftWith([
              const PurchaseDraftLine(
                description: 'A',
                productId: 'p1',
                receiptQuantity: 1,
                packSize: 0,
                lineTotalCentavos: 100,
              ),
            ]),
          ),
          isNotEmpty,
        );
        expect(
          validatePurchaseDraft(
            draftWith([
              const PurchaseDraftLine(
                description: 'A',
                productId: 'p1',
                receiptQuantity: 1,
                packSize: 1,
                lineTotalCentavos: -1,
              ),
            ]),
          ),
          isNotEmpty,
        );
        expect(
          validatePurchaseDraft(
            draftWith([
              const PurchaseDraftLine(
                description: 'A',
                productId: 'p1',
                receiptQuantity: 1,
                packSize: 1,
                lineTotalCentavos: 0,
              ),
            ]),
          ),
          isEmpty,
        );
      },
    );
  });

  test('alias normalization collapses case, punctuation and whitespace', () {
    expect(normalizeAliasKey('  ALING   Rosa-Store! '), 'aling rosa store');
    expect(normalizeAliasKey('Coke 1.5L'), 'coke 1 5l');
  });
}
