import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_amount_parser.dart';

int? centavos(String text, {bool normalize = false}) =>
    ReceiptAmountParser.parse(text, normalizeDigits: normalize)?.centavos;

void main() {
  group('ReceiptAmountParser', () {
    test('decimals and whole numbers go straight to centavos', () {
      expect(centavos('120.00'), 12000);
      expect(centavos('12.5'), 1250);
      expect(centavos('0.05'), 5);
      expect(centavos('850'), 85000);
      expect(centavos('0'), 0);
    });

    test('currency prefixes with and without a space', () {
      expect(centavos('₱120.00'), 12000);
      expect(centavos('₱ 120.00'), 12000);
      expect(centavos('P120.00'), 12000);
      expect(centavos('P 120'), 12000);
      expect(centavos('PHP1,250.50'), 125050);
      expect(centavos('PHP 99'), 9900);
      expect(centavos('Php 45.75'), 4575);
      expect(ReceiptAmountParser.parse('P50')!.hasCurrency, isTrue);
    });

    test('thousands commas', () {
      expect(centavos('1,250.00'), 125000);
      expect(centavos('12,345,678.90'), 1234567890);
      expect(centavos('1,250'), 125000);
      expect(ReceiptAmountParser.parse('1,250')!.hasThousandsSeparator, isTrue);
      expect(centavos('12,34.00'), isNull, reason: 'malformed grouping');
    });

    test('trailing tax flags', () {
      for (final text in ['120.00V', '120.00 V', '120.00 X', '120.00Z']) {
        final amount = ReceiptAmountParser.parse(text)!;
        expect(amount.centavos, 12000, reason: text);
        expect(amount.taxFlag, isNotNull, reason: text);
      }
      expect(ReceiptAmountParser.parse('120.00 E')!.taxFlag, 'E');
      expect(ReceiptAmountParser.parse('120.00T')!.taxFlag, 'T');
      expect(ReceiptAmountParser.parse('850v')!.taxFlag, 'V');
      expect(centavos('120.00 Q'), isNull, reason: 'Q is not a tax flag');
    });

    test('negatives: leading minus, trailing minus, parentheses', () {
      expect(centavos('-50.00'), -5000);
      expect(centavos('50.00-'), -5000);
      expect(centavos('(50.00)'), -5000);
      expect(centavos('-₱50.00'), -5000);
      expect(centavos('₱-50.00'), -5000);
      expect(centavos('(P1,000.00)'), -100000);
      expect(ReceiptAmountParser.parse('(50.00)')!.isNegative, isTrue);
    });

    test('rejects text that is not an amount', () {
      for (final text in [
        '',
        'SUGAR',
        '1KG',
        '155G',
        '72s',
        '3in1',
        '500ML',
        '12.345',
        '1.2.3',
        '12/21/2026',
        '123-456-789',
        '₱',
        '-',
      ]) {
        expect(ReceiptAmountParser.parse(text), isNull, reason: text);
      }
    });

    test('rejects absurdly long digit runs', () {
      expect(centavos('123456789012345'), isNull);
    });

    test('plain integers are the only quantity-shaped amounts', () {
      expect(ReceiptAmountParser.parse('24')!.plainIntegerValue, 24);
      expect(ReceiptAmountParser.parse('24.00')!.isPlainInteger, isFalse);
      expect(ReceiptAmountParser.parse('P24')!.isPlainInteger, isFalse);
      expect(ReceiptAmountParser.parse('1,000')!.isPlainInteger, isFalse);
    });

    group('digit normalization', () {
      test('is off by default', () {
        expect(centavos('l20.00'), isNull);
        expect(centavos('1O5.5O'), isNull);
      });

      test('repairs look-alikes when the caller allows it', () {
        final amount = ReceiptAmountParser.parse(
          'l2O.5O',
          normalizeDigits: true,
        )!;
        expect(amount.centavos, 12050);
        expect(amount.normalizedDigits, isTrue);
        expect(amount.rawText, 'l2O.5O');
        expect(centavos('1S0.00', normalize: true), 15000);
        expect(centavos('B5.00', normalize: true), 8500);
        expect(centavos('|00.00', normalize: true), 10000);
      });

      test('reads a decimal comma as a decimal point', () {
        final amount = ReceiptAmountParser.parse(
          '120,50',
          normalizeDigits: true,
        )!;
        expect(amount.centavos, 12050);
        expect(amount.normalizedDigits, isTrue);
        expect(centavos('120,50'), isNull);
      });

      test('a clean amount is not reported as normalized', () {
        final amount = ReceiptAmountParser.parse(
          '120.00',
          normalizeDigits: true,
        )!;
        expect(amount.normalizedDigits, isFalse);
      });

      test('needs at least one real digit', () {
        expect(centavos('SOO', normalize: true), isNull);
        expect(centavos('BOSS', normalize: true), isNull);
      });

      test('keeps a tax flag after two decimals', () {
        final amount = ReceiptAmountParser.parse(
          'l20.00V',
          normalizeDigits: true,
        )!;
        expect(amount.centavos, 12000);
        expect(amount.taxFlag, 'V');
      });
    });
  });
}
