import '../../../core/money/money.dart';

/// Profit percentages are held as integer basis points (hundredths of a
/// percent): 3% = 300, 2.5% = 250, 12.75% = 1275. That keeps both storage and
/// the price math integer-only (INV-01: no double touches money).
abstract final class ProfitPercent {
  /// Store default for a new store: 3%.
  static const defaultBp = 300;

  /// Upper limit: 1000%.
  static const maxBp = 100000;

  /// `app_settings` key holding the store-wide default.
  static const settingKey = 'pricing.default_profit_bp';

  /// Formats basis points for an input field or label: 300 → "3",
  /// 250 → "2.5", 1275 → "12.75".
  static String format(int bp) {
    final whole = bp ~/ 100;
    final frac = bp % 100;
    if (frac == 0) return '$whole';
    final digits = frac.toString().padLeft(2, '0');
    return '$whole.${digits.endsWith('0') ? digits[0] : digits}';
  }

  /// The percentage a product prices with: its own when set, otherwise the
  /// store default (null only while the default is still loading).
  static int? effective({required int? productBp, required int? storeBp}) =>
      productBp ?? storeBp;

  static bool isValid(int bp) => bp >= 0 && bp <= maxBp;
}

enum ProfitPercentError { empty, invalid, negative, tooManyDecimals, tooHigh }

/// Result of parsing a percentage typed by the owner.
class ProfitPercentParse {
  const ProfitPercentParse._(this.bp, this.error);
  const ProfitPercentParse.ok(int bp) : this._(bp, null);
  const ProfitPercentParse.fail(ProfitPercentError e) : this._(null, e);

  final int? bp;
  final ProfitPercentError? error;
  bool get isValid => error == null;
}

/// Parses "3", "2.5", "10.25", "3%" into basis points without using double.
/// Rejects empty, negative, non-numeric, more than two decimals, and values
/// above [ProfitPercent.maxBp].
ProfitPercentParse parseProfitPercent(String input) {
  final text = input.trim().replaceAll('%', '').replaceAll(' ', '');
  if (text.isEmpty) {
    return const ProfitPercentParse.fail(ProfitPercentError.empty);
  }
  if (RegExp(r'^-(\d+(\.\d*)?|\.\d+)$').hasMatch(text)) {
    return const ProfitPercentParse.fail(ProfitPercentError.negative);
  }
  if (RegExp(r'^\d+\.\d{3,}$').hasMatch(text)) {
    return const ProfitPercentParse.fail(ProfitPercentError.tooManyDecimals);
  }
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(text);
  if (match == null) {
    return const ProfitPercentParse.fail(ProfitPercentError.invalid);
  }
  final whole = match.group(1)!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  // More than 4 integer digits is over the limit; also avoids int overflow.
  if (whole.length > 4) {
    return const ProfitPercentParse.fail(ProfitPercentError.tooHigh);
  }
  final frac = (match.group(2) ?? '').padRight(2, '0');
  final bp = int.parse(whole) * 100 + int.parse(frac);
  if (bp > ProfitPercent.maxBp) {
    return const ProfitPercentParse.fail(ProfitPercentError.tooHigh);
  }
  return ProfitPercentParse.ok(bp);
}

/// A suggested selling price for one sale unit.
class PriceSuggestion {
  const PriceSuggestion({
    required this.unitCostCentavos,
    required this.suggestedPriceCentavos,
    required this.profitBp,
  });

  /// Purchase cost of one sale unit, rounded to the centavo.
  final int unitCostCentavos;
  final int suggestedPriceCentavos;
  final int profitBp;

  /// Suggested price minus the displayed unit cost, so the three figures the
  /// owner sees always add up.
  int get estimatedProfitCentavos => suggestedPriceCentavos - unitCostCentavos;
}

/// Markup pricing: price = cost × (1 + percent / 100).
///
/// The reference cost is what the owner paid for [costBaseQty] base units
/// (e.g. ₱100 for a 12-piece pack); a sale unit holds [factor] base units.
/// The price is computed from the exact ratio
/// `cost × factor × (10000 + bp) / (costBaseQty × 10000)` and rounded once,
/// half away from zero, to the nearest centavo: ₱25.00 at 2.5% is
/// 2562.5 centavos → ₱25.63.
PriceSuggestion suggestPrice({
  required int costCentavos,
  required int profitBp,
  int costBaseQty = 1,
  int factor = 1,
}) {
  if (costCentavos < 0) {
    throw ArgumentError.value(costCentavos, 'costCentavos', 'negative');
  }
  if (costBaseQty <= 0) {
    throw ArgumentError.value(costBaseQty, 'costBaseQty', 'must be positive');
  }
  if (factor <= 0) {
    throw ArgumentError.value(factor, 'factor', 'must be positive');
  }
  if (!ProfitPercent.isValid(profitBp)) {
    throw ArgumentError.value(profitBp, 'profitBp', 'out of range');
  }
  final unitCost = roundHalfAwayFromZero(costCentavos * factor, costBaseQty);
  final price = roundHalfAwayFromZero(
    costCentavos * factor * (10000 + profitBp),
    costBaseQty * 10000,
  );
  return PriceSuggestion(
    unitCostCentavos: unitCost,
    suggestedPriceCentavos: price,
    profitBp: profitBp,
  );
}
