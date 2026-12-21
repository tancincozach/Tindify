import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';

/// Cost calculations for receipt-confirmed purchases (spec section 4).
class PricedPurchaseLine {
  const PricedPurchaseLine({
    required this.stockQuantity,
    required this.discountAllocationCentavos,
    required this.exclusiveVatAllocationCentavos,
    required this.allocatedAdjustmentCentavos,
    required this.netLineCostCentavos,
    required this.purchaseUnitCostCentavos,
  });

  final int stockQuantity;
  final int discountAllocationCentavos;
  final int exclusiveVatAllocationCentavos;

  /// Signed `discount - exclusiveVat`; `netLineCost = lineTotal - this`.
  final int allocatedAdjustmentCentavos;
  final int netLineCostCentavos;
  final int purchaseUnitCostCentavos;
}

/// Spreads [amountCentavos] across [weights] in proportion to weight. Floor
/// shares are used first; leftover centavos go one each to the largest lines
/// (ties left to right), never exceeding a line's weight.
List<int> allocateProportionallyByLargestLine(
  int amountCentavos,
  List<int> weights,
) {
  if (amountCentavos < 0) {
    throw const ValidationException('Allocation amount cannot be negative.');
  }
  var weightTotal = 0;
  for (final w in weights) {
    if (w < 0) {
      throw const ValidationException('Allocation weights cannot be negative.');
    }
    weightTotal += w;
  }
  if (amountCentavos == 0) return List<int>.filled(weights.length, 0);
  if (weightTotal == 0 || amountCentavos > weightTotal) {
    throw const ValidationException(
      'Receipt-level adjustment cannot be allocated across these line totals.',
    );
  }
  final result = [for (final w in weights) amountCentavos * w ~/ weightTotal];
  var remaining =
      amountCentavos - result.fold<int>(0, (sum, value) => sum + value);
  final order = List<int>.generate(weights.length, (i) => i)
    ..sort((a, b) {
      final byWeight = weights[b].compareTo(weights[a]);
      return byWeight != 0 ? byWeight : a.compareTo(b);
    });
  for (final index in order) {
    if (remaining == 0) break;
    if (result[index] < weights[index]) {
      result[index] += 1;
      remaining -= 1;
    }
  }
  // If the first pass was capped by ties/small weights, continue until done.
  var progressed = true;
  while (remaining > 0 && progressed) {
    progressed = false;
    for (final index in order) {
      if (remaining == 0) break;
      if (result[index] < weights[index]) {
        result[index] += 1;
        remaining -= 1;
        progressed = true;
      }
    }
  }
  return result;
}

/// Computes per-line stock quantity, discount/VAT allocation, net cost and
/// purchase unit cost for non-skipped lines (in the given order).
List<PricedPurchaseLine> pricePurchaseLines({
  required List<int> lineTotalsCentavos,
  required List<int> receiptQuantities,
  required List<int> packSizes,
  int discountCentavos = 0,
  int exclusiveVatCentavos = 0,
}) {
  if (lineTotalsCentavos.length != receiptQuantities.length ||
      lineTotalsCentavos.length != packSizes.length) {
    throw ArgumentError('Line arrays must have the same length.');
  }
  if (lineTotalsCentavos.isEmpty) {
    throw const ValidationException('At least one item line is required.');
  }
  for (var i = 0; i < lineTotalsCentavos.length; i++) {
    if (lineTotalsCentavos[i] < 0) {
      throw const ValidationException('Line total cannot be negative.');
    }
    if (receiptQuantities[i] <= 0) {
      throw const ValidationException('Quantity must be greater than zero.');
    }
    if (packSizes[i] < 1) {
      throw const ValidationException('Pack size must be at least 1.');
    }
  }
  final discountAllocations = allocateProportionallyByLargestLine(
    discountCentavos,
    lineTotalsCentavos,
  );
  final vatAllocations = allocateProportionallyByLargestLine(
    exclusiveVatCentavos,
    lineTotalsCentavos,
  );
  final priced = <PricedPurchaseLine>[];
  for (var i = 0; i < lineTotalsCentavos.length; i++) {
    final net =
        lineTotalsCentavos[i] - discountAllocations[i] + vatAllocations[i];
    if (net < 0) {
      throw const ValidationException('Net line cost cannot be negative.');
    }
    final stockQuantity = receiptQuantities[i] * packSizes[i];
    priced.add(
      PricedPurchaseLine(
        stockQuantity: stockQuantity,
        discountAllocationCentavos: discountAllocations[i],
        exclusiveVatAllocationCentavos: vatAllocations[i],
        allocatedAdjustmentCentavos: discountAllocations[i] - vatAllocations[i],
        netLineCostCentavos: net,
        purchaseUnitCostCentavos: roundHalfAwayFromZero(net, stockQuantity),
      ),
    );
  }
  return priced;
}
