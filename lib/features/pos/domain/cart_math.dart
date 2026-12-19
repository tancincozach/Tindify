import '../../../core/money/money.dart';

class CartLineInput {
  const CartLineInput({
    required this.productUnitId,
    required this.unitFactor,
    required this.unitPriceCentavos,
    required this.baseQty,
    this.lineDiscountCentavos = 0,
    this.allowsFraction = false,
  });

  final String productUnitId;
  final int unitFactor;
  final int unitPriceCentavos;
  final int baseQty;
  final int lineDiscountCentavos;
  final bool allowsFraction;
}

class PricedCartLine {
  const PricedCartLine({
    required this.input,
    required this.grossCentavos,
    required this.afterLineDiscountCentavos,
    required this.orderDiscountAllocCentavos,
    required this.netCentavos,
  });

  final CartLineInput input;
  final int grossCentavos;
  final int afterLineDiscountCentavos;
  final int orderDiscountAllocCentavos;
  final int netCentavos;
}

class CartPricing {
  const CartPricing({
    required this.lines,
    required this.grossCentavos,
    required this.lineDiscountCentavos,
    required this.orderDiscountCentavos,
    required this.totalCentavos,
  });

  final List<PricedCartLine> lines;
  final int grossCentavos;
  final int lineDiscountCentavos;
  final int orderDiscountCentavos;
  final int totalCentavos;
}

/// Pure cart math from financial-calculations §3. INV-16 bounds are checked.
CartPricing priceCart({
  required List<CartLineInput> lines,
  int orderDiscountCentavos = 0,
}) {
  if (lines.isEmpty) {
    throw ArgumentError('Cart is empty');
  }
  final pricedWithoutOrder =
      <({CartLineInput input, int gross, int afterLine})>[];
  for (final line in lines) {
    if (line.baseQty <= 0) {
      throw ArgumentError('Quantity must be greater than zero');
    }
    if (line.unitFactor <= 0) {
      throw ArgumentError('Unit factor must be positive');
    }
    if (!line.allowsFraction && line.baseQty % line.unitFactor != 0) {
      throw ArgumentError('Whole units only');
    }
    final gross = roundHalfAwayFromZero(
      line.unitPriceCentavos * line.baseQty,
      line.unitFactor,
    );
    if (line.lineDiscountCentavos < 0 || line.lineDiscountCentavos > gross) {
      throw ArgumentError('Line discount out of range');
    }
    pricedWithoutOrder.add((
      input: line,
      gross: gross,
      afterLine: gross - line.lineDiscountCentavos,
    ));
  }
  final subtotal = pricedWithoutOrder.fold<int>(
    0,
    (sum, l) => sum + l.afterLine,
  );
  if (orderDiscountCentavos < 0 || orderDiscountCentavos > subtotal) {
    throw ArgumentError('Order discount out of range');
  }
  final weights = pricedWithoutOrder.map((l) => l.afterLine).toList();
  final alloc = allocateLargestRemainder(orderDiscountCentavos, weights);
  final priced = <PricedCartLine>[];
  for (var i = 0; i < pricedWithoutOrder.length; i++) {
    final l = pricedWithoutOrder[i];
    priced.add(
      PricedCartLine(
        input: l.input,
        grossCentavos: l.gross,
        afterLineDiscountCentavos: l.afterLine,
        orderDiscountAllocCentavos: alloc[i],
        netCentavos: l.afterLine - alloc[i],
      ),
    );
  }
  final gross = priced.fold<int>(0, (s, l) => s + l.grossCentavos);
  final lineDiscounts = priced.fold<int>(
    0,
    (s, l) => s + l.input.lineDiscountCentavos,
  );
  final total = priced.fold<int>(0, (s, l) => s + l.netCentavos);
  return CartPricing(
    lines: priced,
    grossCentavos: gross,
    lineDiscountCentavos: lineDiscounts,
    orderDiscountCentavos: orderDiscountCentavos,
    totalCentavos: total,
  );
}

/// Converts a typed quantity in sale units (e.g. "0.25" kg) to integer base
/// units without using double. Returns null if not convertible to a whole
/// number of base units or invalid for the unit.
int? parseQuantityToBaseQty(
  String input, {
  required int unitFactor,
  required bool allowsFraction,
}) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return null;
  final negative = trimmed.startsWith('-');
  final body = negative ? trimmed.substring(1) : trimmed;
  final parts = body.split('.');
  if (parts.length > 2) return null;
  if (parts.any((p) => p.isEmpty || int.tryParse(p) == null)) return null;
  final whole = int.parse(parts[0]);
  final fracText = parts.length == 2 ? parts[1] : '';
  if (fracText.length > 6) return null;
  if (!allowsFraction && fracText.isNotEmpty && int.parse(fracText) != 0) {
    return null;
  }
  final scale = fracText.isEmpty ? 1 : pow10(fracText.length);
  final fracValue = fracText.isEmpty ? 0 : int.parse(fracText);
  final numerator = whole * scale + fracValue;
  if (negative && numerator != 0) return null;
  if (fracText.isEmpty) {
    return whole * unitFactor;
  }
  // base = (whole.frac) * unitFactor = (whole*scale+frac) * factor / scale
  final product = numerator * unitFactor;
  if (product % scale != 0) return null;
  return product ~/ scale;
}

int pow10(int exp) {
  var r = 1;
  for (var i = 0; i < exp; i++) {
    r *= 10;
  }
  return r;
}

/// Formats base quantity in sale units for display only.
String formatQuantity(int baseQty, int unitFactor) {
  final whole = baseQty ~/ unitFactor;
  final rem = baseQty % unitFactor;
  if (rem == 0) return whole.toString();
  // Long-division to a bounded number of decimal places, trimming zeros.
  final digits = <int>[];
  var r = rem;
  for (var i = 0; i < 6 && r != 0; i++) {
    r *= 10;
    digits.add(r ~/ unitFactor);
    r %= unitFactor;
  }
  var frac = digits.join();
  while (frac.endsWith('0')) {
    frac = frac.substring(0, frac.length - 1);
  }
  return '$whole.$frac';
}
