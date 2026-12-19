import '../../../core/money/money.dart';

/// Moving weighted-average cost pool for one product (financial-calculations §5).
class CostPool {
  const CostPool({required this.onHandBaseQty, required this.valueCentavos});

  final int onHandBaseQty;
  final int valueCentavos;

  static const empty = CostPool(onHandBaseQty: 0, valueCentavos: 0);
}

class StockInResult {
  const StockInResult({
    required this.costInCentavos,
    required this.valueDeltaCentavos,
    required this.costVarianceCentavos,
    required this.pool,
  });
  final int costInCentavos;
  final int valueDeltaCentavos;
  final int costVarianceCentavos;
  final CostPool pool;
}

class StockOutResult {
  const StockOutResult({
    required this.costOutCentavos,
    required this.valueDeltaCentavos,
    required this.pool,
  });
  final int costOutCentavos;
  final int valueDeltaCentavos;
  final CostPool pool;
}

/// Stock in with actual total cost (purchase, opening, sale return).
/// Handles restocking a negative pool (financial-calculations §5.3).
StockInResult applyStockIn({
  required CostPool pool,
  required int qtyIn,
  required int costInCentavos,
  int referenceCostCentavos = 0,
  int referenceCostBaseQty = 1,
}) {
  if (qtyIn <= 0) throw ArgumentError('qtyIn must be > 0');
  final oldOnHand = pool.onHandBaseQty;
  final oldValue = pool.valueCentavos;
  final newOnHand = oldOnHand + qtyIn;

  if (oldOnHand >= 0) {
    return StockInResult(
      costInCentavos: costInCentavos,
      valueDeltaCentavos: costInCentavos,
      costVarianceCentavos: 0,
      pool: CostPool(
        onHandBaseQty: newOnHand,
        valueCentavos: oldValue + costInCentavos,
      ),
    );
  }

  // Filling a deficit: the deficit units were already expensed at reference cost.
  final deficit = -oldOnHand;
  final filled = qtyIn < deficit ? qtyIn : deficit;
  final newValue = newOnHand > 0
      ? roundHalfAwayFromZero(costInCentavos * newOnHand, qtyIn)
      : 0;
  final actualDeficitCost = filled == 0
      ? 0
      : roundHalfAwayFromZero(costInCentavos * filled, qtyIn);
  final refCost = referenceCostBaseQty <= 0
      ? 0
      : roundHalfAwayFromZero(
          referenceCostCentavos * filled,
          referenceCostBaseQty,
        );
  return StockInResult(
    costInCentavos: costInCentavos,
    valueDeltaCentavos: newValue,
    costVarianceCentavos: actualDeficitCost - refCost,
    pool: CostPool(onHandBaseQty: newOnHand, valueCentavos: newValue),
  );
}

/// Stock out at moving average; oversell beyond on-hand is valued at the
/// reference cost ratio and leaves on_hand negative with zero value.
StockOutResult applyStockOut({
  required CostPool pool,
  required int qtyOut,
  int referenceCostCentavos = 0,
  int referenceCostBaseQty = 1,
}) {
  if (qtyOut <= 0) throw ArgumentError('qtyOut must be > 0');
  final onHand = pool.onHandBaseQty;
  final value = pool.valueCentavos;

  if (onHand >= qtyOut) {
    final costOut = qtyOut == onHand
        ? value
        : roundHalfAwayFromZero(value * qtyOut, onHand);
    return StockOutResult(
      costOutCentavos: costOut,
      valueDeltaCentavos: -costOut,
      pool: CostPool(
        onHandBaseQty: onHand - qtyOut,
        valueCentavos: value - costOut,
      ),
    );
  }

  final covered = onHand > 0 ? onHand : 0;
  final coveredCost = covered == 0 || value == 0
      ? 0
      : (covered == onHand
            ? value
            : roundHalfAwayFromZero(value * covered, onHand));
  final uncovered = qtyOut - covered;
  final uncoveredCost = roundHalfAwayFromZero(
    referenceCostCentavos * uncovered,
    referenceCostBaseQty,
  );
  return StockOutResult(
    costOutCentavos: coveredCost + uncoveredCost,
    valueDeltaCentavos: -value,
    pool: CostPool(onHandBaseQty: onHand - qtyOut, valueCentavos: 0),
  );
}

/// Positive adjustment when no concrete cost is known: current average or
/// reference cost when the pool is empty.
StockInResult applyPositiveAdjustment({
  required CostPool pool,
  required int qtyIn,
  required int referenceCostCentavos,
  required int referenceCostBaseQty,
}) {
  final costIn = pool.onHandBaseQty > 0 && pool.valueCentavos > 0
      ? roundHalfAwayFromZero(pool.valueCentavos * qtyIn, pool.onHandBaseQty)
      : roundHalfAwayFromZero(
          referenceCostCentavos * qtyIn,
          referenceCostBaseQty,
        );
  return applyStockIn(
    pool: pool,
    qtyIn: qtyIn,
    costInCentavos: costIn,
    referenceCostCentavos: referenceCostCentavos,
    referenceCostBaseQty: referenceCostBaseQty,
  );
}
