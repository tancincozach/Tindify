import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/products/domain/pricing.dart';
import 'package:tindify/features/products/presentation/pricing_widgets.dart';

void main() {
  group('suggestPrice (markup)', () {
    test('matches the specification table', () {
      // (cost, bp) -> (suggested, profit)
      const cases = [
        (10000, 300, 10300, 300), // ₱100 @ 3% -> ₱103.00, ₱3.00
        (5000, 500, 5250, 250), // ₱50 @ 5% -> ₱52.50, ₱2.50
        (20000, 1000, 22000, 2000), // ₱200 @ 10% -> ₱220.00, ₱20.00
        (2500, 250, 2563, 63), // ₱25 @ 2.5% -> ₱25.63, ₱0.63
      ];
      for (final (cost, bp, price, profit) in cases) {
        final s = suggestPrice(costCentavos: cost, profitBp: bp);
        expect(s.suggestedPriceCentavos, price, reason: '$cost @ $bp');
        expect(s.estimatedProfitCentavos, profit, reason: '$cost @ $bp');
        expect(s.unitCostCentavos, cost);
      }
    });

    test('rounds half away from zero to the centavo, once', () {
      // 2562.5 -> 2563 (half rounds up, not banker's 2562).
      expect(
        suggestPrice(costCentavos: 2500, profitBp: 250).suggestedPriceCentavos,
        2563,
      );
      // ₱0.10 @ 3% = 10.3 centavos -> 10.
      expect(
        suggestPrice(costCentavos: 10, profitBp: 300).suggestedPriceCentavos,
        10,
      );
      // ₱0.50 @ 3% = 51.5 centavos -> 52.
      expect(
        suggestPrice(costCentavos: 50, profitBp: 300).suggestedPriceCentavos,
        52,
      );
      // 0% keeps the cost; 1000% is 11x.
      expect(
        suggestPrice(costCentavos: 1234, profitBp: 0).suggestedPriceCentavos,
        1234,
      );
      expect(
        suggestPrice(
          costCentavos: 1234,
          profitBp: ProfitPercent.maxBp,
        ).suggestedPriceCentavos,
        13574,
      );
    });

    test('decimal percentages with two places', () {
      // ₱80 @ 12.75% = ₱90.20.
      final s = suggestPrice(costCentavos: 8000, profitBp: 1275);
      expect(s.suggestedPriceCentavos, 9020);
      expect(s.estimatedProfitCentavos, 1020);
    });

    test('divides pack cost by its base quantity and scales by factor', () {
      // ₱100 for 12 pieces at 3%: one piece = 8.333.. * 1.03 = 858.3 -> ₱8.58.
      final piece = suggestPrice(
        costCentavos: 10000,
        costBaseQty: 12,
        profitBp: 300,
      );
      expect(piece.unitCostCentavos, 833);
      expect(piece.suggestedPriceCentavos, 858);
      expect(piece.estimatedProfitCentavos, 25);
      // A 12-piece pack unit: exactly ₱103.00 (no per-piece rounding drift).
      final pack = suggestPrice(
        costCentavos: 10000,
        costBaseQty: 12,
        factor: 12,
        profitBp: 300,
      );
      expect(pack.suggestedPriceCentavos, 10300);
      expect(pack.estimatedProfitCentavos, 300);
    });

    test('rejects impossible inputs', () {
      expect(
        () => suggestPrice(costCentavos: -1, profitBp: 300),
        throwsArgumentError,
      );
      expect(
        () => suggestPrice(costCentavos: 100, profitBp: -1),
        throwsArgumentError,
      );
      expect(
        () => suggestPrice(costCentavos: 100, profitBp: 100001),
        throwsArgumentError,
      );
      expect(
        () => suggestPrice(costCentavos: 100, profitBp: 300, costBaseQty: 0),
        throwsArgumentError,
      );
    });
  });

  group('parseProfitPercent', () {
    test('accepts whole and decimal percentages', () {
      expect(parseProfitPercent('3').bp, 300);
      expect(parseProfitPercent('2.5').bp, 250);
      expect(parseProfitPercent('2.50').bp, 250);
      expect(parseProfitPercent('10.25').bp, 1025);
      expect(parseProfitPercent(' 5 % ').bp, 500);
      expect(parseProfitPercent('0').bp, 0);
      expect(parseProfitPercent('1000').bp, 100000);
      expect(parseProfitPercent('007').bp, 700);
    });

    test('rejects invalid input with a reason', () {
      const cases = {
        '': ProfitPercentError.empty,
        '   ': ProfitPercentError.empty,
        '%': ProfitPercentError.empty,
        '-1': ProfitPercentError.negative,
        '-0.5': ProfitPercentError.negative,
        'abc': ProfitPercentError.invalid,
        '3.': ProfitPercentError.invalid,
        '.5': ProfitPercentError.invalid,
        '1.2.3': ProfitPercentError.invalid,
        '3,5': ProfitPercentError.invalid,
        '2.555': ProfitPercentError.tooManyDecimals,
        '1000.01': ProfitPercentError.tooHigh,
        '1001': ProfitPercentError.tooHigh,
        '99999999999999999999': ProfitPercentError.tooHigh,
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        final r = parseProfitPercent(key);
        expect(r.isValid, isFalse, reason: key);
        expect(r.error, value, reason: key);
        expect(r.bp, isNull, reason: key);
      }
    });

    test('format round-trips', () {
      for (final bp in [0, 5, 50, 250, 300, 1025, 1275, 100000]) {
        expect(parseProfitPercent(ProfitPercent.format(bp)).bp, bp);
      }
      expect(ProfitPercent.format(300), '3');
      expect(ProfitPercent.format(250), '2.5');
      expect(ProfitPercent.format(1205), '12.05');
    });
  });

  group('product-specific percentage', () {
    test('takes precedence over the store default', () {
      expect(ProfitPercent.effective(productBp: 1000, storeBp: 300), 1000);
      expect(ProfitPercent.effective(productBp: 0, storeBp: 300), 0);
      expect(ProfitPercent.effective(productBp: null, storeBp: 300), 300);
    });

    test('form suggestions use the product value, else the default', () {
      PriceSuggestion? s(String product, int? store) => suggestionFromInputs(
        costText: '100',
        costQtyText: '1',
        productProfitText: product,
        storeBp: store,
      );
      expect(s('', 300)!.suggestedPriceCentavos, 10300);
      expect(s('10', 300)!.suggestedPriceCentavos, 11000);
      // A product value still works before the default has loaded.
      expect(s('10', null)!.suggestedPriceCentavos, 11000);
      expect(s('', null), isNull);
      // An invalid product value hides the suggestion, never falls back.
      expect(s('-3', 300), isNull);
    });

    test('no suggestion without a usable cost', () {
      for (final (cost, qty) in [('', '1'), ('0', '1'), ('x', '1')]) {
        expect(
          suggestionFromInputs(
            costText: cost,
            costQtyText: qty,
            productProfitText: '',
            storeBp: 300,
          ),
          isNull,
        );
      }
      expect(
        suggestionFromInputs(
          costText: '100',
          costQtyText: '0',
          productProfitText: '',
          storeBp: 300,
        ),
        isNull,
      );
    });
  });
}
