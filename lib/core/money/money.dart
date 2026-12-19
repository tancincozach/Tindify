import 'package:intl/intl.dart';

/// Integer number of centavos (PHP minor unit). INV-01: no double touches money.
class Money implements Comparable<Money> {
  const Money(this.centavos);

  final int centavos;

  static const zero = Money(0);

  Money operator +(Money other) => Money(centavos + other.centavos);
  Money operator -(Money other) => Money(centavos - other.centavos);
  Money operator -() => Money(-centavos);
  Money operator *(int factor) => Money(centavos * factor);

  bool get isNegative => centavos < 0;
  bool get isZero => centavos == 0;
  bool get isPositive => centavos > 0;

  /// Splits this amount across [weights] using the largest-remainder method.
  /// Parts always sum exactly to [centavos].
  List<Money> allocate(List<int> weights) =>
      allocateLargestRemainder(centavos, weights).map(Money.new).toList();

  /// Exact ratio rounded half away from zero to the nearest centavo.
  Money multiplyRatio(int numerator, int denominator) =>
      Money(roundHalfAwayFromZero(centavos * numerator, denominator));

  String format({bool withSymbol = true}) {
    final parts = _formatParts(centavos.abs());
    final body = withSymbol ? '₱$parts' : parts;
    return centavos < 0 ? '-$body' : body;
  }

  String formatPlain() => format(withSymbol: false);

  static String _formatParts(int absCentavos) {
    final pesos = absCentavos ~/ 100;
    final cents = absCentavos % 100;
    final grouped = NumberFormat('#,##0', 'en_US').format(pesos);
    return '$grouped.${cents.toString().padLeft(2, '0')}';
  }

  @override
  int compareTo(Money other) => centavos.compareTo(other.centavos);

  @override
  bool operator ==(Object other) =>
      other is Money && other.centavos == centavos;

  @override
  int get hashCode => centavos.hashCode;

  @override
  String toString() => format();

  static String formatCentavos(int centavos) => Money(centavos).format();
}

/// Round half away from zero with integer arithmetic: (2|n| + d) ~/ (2d).
int roundHalfAwayFromZero(int numerator, int denominator) {
  if (denominator == 0) {
    throw ArgumentError.value(denominator, 'denominator', 'must not be zero');
  }
  if (denominator < 0) {
    return roundHalfAwayFromZero(-numerator, -denominator);
  }
  final abs = numerator.abs();
  final q = (2 * abs + denominator) ~/ (2 * denominator);
  return numerator < 0 ? -q : q;
}

/// Largest-remainder allocation of [total] across integer [weights].
/// Negative totals are supported. All-zero weights fall back to equal split.
List<int> allocateLargestRemainder(int total, List<int> weights) {
  if (weights.isEmpty) {
    throw ArgumentError('weights must not be empty');
  }
  for (final w in weights) {
    if (w < 0) throw ArgumentError('weights must not be negative');
  }
  final sign = total < 0 ? -1 : 1;
  final absTotal = total.abs();
  final weightSum = weights.fold<int>(0, (a, b) => a + b);
  final effective = weightSum == 0
      ? List<int>.filled(weights.length, 1)
      : weights;
  final sum = weightSum == 0 ? weights.length : weightSum;

  final base = <int>[];
  final remainders = <({int index, int remainder})>[];
  for (var i = 0; i < effective.length; i++) {
    final numerator = absTotal * effective[i];
    base.add(numerator ~/ sum);
    remainders.add((index: i, remainder: numerator % sum));
  }
  var left = absTotal - base.fold<int>(0, (a, b) => a + b);
  remainders.sort((a, b) {
    final cmp = b.remainder.compareTo(a.remainder);
    return cmp != 0 ? cmp : a.index.compareTo(b.index);
  });
  for (var i = 0; i < remainders.length && left > 0; i++, left--) {
    base[remainders[i].index] += 1;
  }
  return base.map((e) => e * sign).toList();
}

/// Parses peso input like "1,234.5", "0.05", "100" into [Money].
/// Never uses double. Throws [FormatException] on invalid input.
Money parsePeso(String input) {
  final trimmed = input.trim().replaceAll('₱', '').replaceAll(' ', '');
  if (trimmed.isEmpty) {
    throw const FormatException('Amount is empty');
  }
  final match = RegExp(r'^(-)?((?:\d{1,3}(?:,\d{3})+|\d+))(?:\.(\d{1,2}))?$')
      .firstMatch(trimmed);
  if (match == null) {
    throw FormatException('Invalid amount: $input');
  }
  final negative = match.group(1) != null;
  final pesosText = match.group(2)!.replaceAll(',', '');
  final fraction = (match.group(3) ?? '').padRight(2, '0');
  final pesos = int.parse(pesosText);
  final centavos = int.parse(fraction);
  final value = pesos * 100 + centavos;
  return Money(negative ? -value : value);
}

/// Percent discount converted once to a centavo amount.
/// [basisPoints] is percent × 100 (e.g. 5% = 500).
int discountFromPercent(int baseCentavos, int basisPoints) {
  if (basisPoints < 0 || basisPoints > 10000) {
    throw ArgumentError('percent out of range');
  }
  return roundHalfAwayFromZero(baseCentavos * basisPoints, 10000);
}
