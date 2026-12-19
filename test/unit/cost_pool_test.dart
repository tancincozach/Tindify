import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/inventory/domain/cost_pool.dart';

void main() {
  test('purchases add actual cost to pool and average out', () {
    const pool = CostPool(onHandBaseQty: 10, valueCentavos: 2000);
    final result = applyStockIn(pool: pool, qtyIn: 10, costInCentavos: 3000);
    expect(result.pool.onHandBaseQty, 20);
    expect(result.pool.valueCentavos, 5000);
    expect(result.costVarianceCentavos, 0);
  });

  test('stock out at average, emptying to zero leaves zero value', () {
    const pool = CostPool(onHandBaseQty: 20, valueCentavos: 5000);
    final out = applyStockOut(pool: pool, qtyOut: 7);
    expect(out.costOutCentavos, 1750); // 5000*7/20
    expect(out.pool.onHandBaseQty, 13);
    expect(out.pool.valueCentavos, 3250);
    final rest = applyStockOut(pool: out.pool, qtyOut: 13);
    expect(rest.costOutCentavos, 3250);
    expect(rest.pool.onHandBaseQty, 0);
    expect(rest.pool.valueCentavos, 0);
  });

  test(
    'oversell beyond stock uses reference cost and pool ends negative/zero',
    () {
      const pool = CostPool(onHandBaseQty: 3, valueCentavos: 900);
      final out = applyStockOut(
        pool: pool,
        qtyOut: 5,
        referenceCostCentavos: 350,
        referenceCostBaseQty: 1,
      );
      expect(out.costOutCentavos, 900 + 700);
      expect(out.pool.onHandBaseQty, -2);
      expect(out.pool.valueCentavos, 0);
      expect(out.valueDeltaCentavos, -900);
    },
  );

  test('restocking a negative pool records variance and values remainder', () {
    const pool = CostPool(onHandBaseQty: -2, valueCentavos: 0);
    final result = applyStockIn(
      pool: pool,
      qtyIn: 10,
      costInCentavos: 5000, // 500 per unit actual
      referenceCostCentavos: 350,
      referenceCostBaseQty: 1,
    );
    expect(result.pool.onHandBaseQty, 8);
    // value = 5000 * 8 / 10 = 4000
    expect(result.pool.valueCentavos, 4000);
    // actual deficit cost 2*500=1000 vs reference 2*350=700 => variance 300
    expect(result.costVarianceCentavos, 300);
    expect(result.valueDeltaCentavos, 4000);
  });

  test('positive adjustment uses current average or reference when empty', () {
    final avg = applyPositiveAdjustment(
      pool: const CostPool(onHandBaseQty: 10, valueCentavos: 2500),
      qtyIn: 2,
      referenceCostCentavos: 999,
      referenceCostBaseQty: 1,
    );
    expect(avg.pool.onHandBaseQty, 12);
    expect(avg.pool.valueCentavos, 3000); // +500
    final empty = applyPositiveAdjustment(
      pool: CostPool.empty,
      qtyIn: 3,
      referenceCostCentavos: 450,
      referenceCostBaseQty: 1,
    );
    expect(empty.pool.valueCentavos, 1350);
  });
}
