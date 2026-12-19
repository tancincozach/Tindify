import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/money/money.dart';

void main() {
  group('roundHalfAwayFromZero', () {
    test('rounds halves away from zero for positives and negatives', () {
      expect(roundHalfAwayFromZero(5, 2), 3);
      expect(roundHalfAwayFromZero(1, 2), 1);
      expect(roundHalfAwayFromZero(-5, 2), -3);
      expect(roundHalfAwayFromZero(-1, 2), -1);
      expect(roundHalfAwayFromZero(149, 100), 1);
      expect(roundHalfAwayFromZero(150, 100), 2);
      expect(roundHalfAwayFromZero(-150, 100), -2);
      expect(roundHalfAwayFromZero(0, 7), 0);
    });

    test('supports negative denominators', () {
      expect(roundHalfAwayFromZero(5, -2), -3);
      expect(roundHalfAwayFromZero(-5, -2), 3);
    });
  });

  group('allocateLargestRemainder', () {
    test('parts always sum exactly to total', () {
      expect(allocateLargestRemainder(100, [1, 1, 1]), [34, 33, 33]);
      for (final total in [0, 1, 7, 100, 9999, -100]) {
        for (final weights in [
          [1],
          [1, 1],
          [1, 2, 3],
          [0, 5, 0, 5],
          [3, 3, 3, 3],
        ]) {
          final parts = allocateLargestRemainder(total, weights);
          expect(
            parts.fold<int>(0, (a, b) => a + b),
            total,
            reason: 'total=$total weights=$weights',
          );
        }
      }
    });

    test('all-zero weights split equally', () {
      expect(allocateLargestRemainder(10, [0, 0, 0]), [4, 3, 3]);
    });

    test('negative totals supported', () {
      expect(allocateLargestRemainder(-10, [1, 1, 1]), [-4, -3, -3]);
    });

    test('rejects empty or negative weights', () {
      expect(() => allocateLargestRemainder(10, []), throwsArgumentError);
      expect(() => allocateLargestRemainder(10, [1, -1]), throwsArgumentError);
    });
  });

  group('parsePeso', () {
    test('parses valid formats without double', () {
      expect(parsePeso('1,234.5').centavos, 123450);
      expect(parsePeso('0.05').centavos, 5);
      expect(parsePeso('100').centavos, 10000);
      expect(parsePeso(' ₱2,000.00 ').centavos, 200000);
      expect(parsePeso('-12.34').centavos, -1234);
      expect(parsePeso('1234.5').centavos, 123450);
    });

    test('rejects invalid input', () {
      for (final bad in [
        '',
        '  ',
        'abc',
        '1.234',
        '12,34',
        '1,23,456',
        '1.2.3',
        '--1',
      ]) {
        expect(() => parsePeso(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('Money', () {
    test('formats with tabular peso formatting', () {
      expect(const Money(123450).format(), '₱1,234.50');
      expect(const Money(-5).format(), '-₱0.05');
      expect(const Money(0).format(), '₱0.00');
      expect(const Money(100).formatPlain(), '1.00');
    });

    test('arithmetic and comparison', () {
      expect(const Money(100) + const Money(50), const Money(150));
      expect(const Money(100) - const Money(150), const Money(-50));
      expect(const Money(100).multiplyRatio(1, 3), const Money(33));
      expect(const Money(-100).multiplyRatio(1, 3), const Money(-33));
      expect(const Money(5).compareTo(const Money(10)), lessThan(0));
    });

    test('allocate delegates to largest remainder', () {
      final parts = const Money(100).allocate([1, 1, 1]);
      expect(parts.map((m) => m.centavos).reduce((a, b) => a + b), 100);
    });

    test('percent discount converts once', () {
      expect(discountFromPercent(10000, 500), 500); // 5% of 100
      expect(discountFromPercent(999, 500), 50);
      expect(discountFromPercent(100, 10000), 100);
    });
  });
}
