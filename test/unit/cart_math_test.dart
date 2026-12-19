import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/pos/domain/cart_math.dart';

void main() {
  test('line gross rounds fractional units half away from zero', () {
    final pricing = priceCart(
      lines: [
        const CartLineInput(
          productUnitId: 'kg',
          unitFactor: 1000,
          unitPriceCentavos: 4500,
          baseQty: 250,
          allowsFraction: true,
        ),
      ],
    );
    // 4500 * 250 / 1000 = 1125
    expect(pricing.grossCentavos, 1125);
    expect(pricing.lines.first.grossCentavos, 1125);
  });

  test('order discount allocated by largest remainder and sums to total', () {
    final pricing = priceCart(
      lines: const [
        CartLineInput(
          productUnitId: 'a',
          unitFactor: 1,
          unitPriceCentavos: 100,
          baseQty: 1,
        ),
        CartLineInput(
          productUnitId: 'b',
          unitFactor: 1,
          unitPriceCentavos: 100,
          baseQty: 1,
        ),
        CartLineInput(
          productUnitId: 'c',
          unitFactor: 1,
          unitPriceCentavos: 100,
          baseQty: 1,
        ),
      ],
      orderDiscountCentavos: 100,
    );
    expect(pricing.totalCentavos, 200);
    expect(
      pricing.lines
          .map((l) => l.orderDiscountAllocCentavos)
          .reduce((a, b) => a + b),
      100,
    );
    expect(
      pricing.lines.fold<int>(0, (a, l) => a + l.netCentavos),
      pricing.totalCentavos,
    );
  });

  test('INV-16 discounts cannot make a line or sale negative', () {
    expect(
      () => priceCart(
        lines: const [
          CartLineInput(
            productUnitId: 'a',
            unitFactor: 1,
            unitPriceCentavos: 100,
            baseQty: 1,
            lineDiscountCentavos: 101,
          ),
        ],
      ),
      throwsArgumentError,
    );
    expect(
      () => priceCart(
        lines: const [
          CartLineInput(
            productUnitId: 'a',
            unitFactor: 1,
            unitPriceCentavos: 100,
            baseQty: 1,
          ),
        ],
        orderDiscountCentavos: 101,
      ),
      throwsArgumentError,
    );
  });

  test('line discounts subtract from gross before order allocation', () {
    final pricing = priceCart(
      lines: const [
        CartLineInput(
          productUnitId: 'a',
          unitFactor: 1,
          unitPriceCentavos: 500,
          baseQty: 2,
          lineDiscountCentavos: 100,
        ),
      ],
      orderDiscountCentavos: 50,
    );
    expect(pricing.grossCentavos, 1000);
    expect(pricing.lineDiscountCentavos, 100);
    expect(pricing.totalCentavos, 850);
    expect(pricing.lines.first.netCentavos, 850);
  });

  test('fractional quantities must convert to whole base units', () {
    expect(
      parseQuantityToBaseQty('0.25', unitFactor: 1000, allowsFraction: true),
      250,
    );
    expect(
      parseQuantityToBaseQty('1.5', unitFactor: 2, allowsFraction: true),
      3,
    );
    expect(
      parseQuantityToBaseQty('1.5', unitFactor: 4, allowsFraction: true),
      6,
    );
    expect(
      parseQuantityToBaseQty('0.3', unitFactor: 4, allowsFraction: true),
      isNull,
    ); // 1.2 base units not whole
    expect(
      parseQuantityToBaseQty('0.5', unitFactor: 1, allowsFraction: false),
      isNull,
    );
    expect(
      parseQuantityToBaseQty('2', unitFactor: 20, allowsFraction: false),
      40,
    );
  });

  test('formatQuantity renders base units in sale units', () {
    expect(formatQuantity(250, 1000), '0.25');
    expect(formatQuantity(1000, 1000), '1');
    expect(formatQuantity(40, 20), '2');
  });
}
