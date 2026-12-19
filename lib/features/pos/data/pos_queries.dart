import '../../../core/database/app_database.dart';

class SellableUnitView {
  const SellableUnitView({
    required this.productUnitId,
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.factor,
    required this.priceCentavos,
    required this.allowsFraction,
    required this.onHandBaseQty,
    this.barcode,
  });

  final String productUnitId;
  final String productId;
  final String productName;
  final String unitName;
  final int factor;
  final int priceCentavos;
  final bool allowsFraction;
  final int onHandBaseQty;
  final String? barcode;
}

Stream<List<SellableUnitView>> watchSellableUnits(AppDatabase db) {
  return db
      .customSelect(
        '''
SELECT pu.id AS product_unit_id, pu.product_id AS product_id,
       p.name AS product_name, u.name AS unit_name, pu.factor AS factor,
       pu.price_centavos AS price_centavos, pu.barcode AS barcode,
       pu.allows_fraction AS allows_fraction,
       p.on_hand_base_qty AS on_hand
FROM product_units pu
JOIN products p ON p.id = pu.product_id
JOIN units u ON u.id = pu.unit_id
WHERE pu.archived_at IS NULL AND p.archived_at IS NULL
ORDER BY p.name ASC, pu.factor ASC
''',
        readsFrom: {db.productUnits, db.products, db.units},
      )
      .watch()
      .map(
        (rows) => rows.map((row) {
          return SellableUnitView(
            productUnitId: row.read<String>('product_unit_id'),
            productId: row.read<String>('product_id'),
            productName: row.read<String>('product_name'),
            unitName: row.read<String>('unit_name'),
            factor: row.read<int>('factor'),
            priceCentavos: row.read<int>('price_centavos'),
            allowsFraction: row.read<int>('allows_fraction') == 1,
            onHandBaseQty: row.read<int>('on_hand'),
            barcode: row.data['barcode'] as String?,
          );
        }).toList(),
      );
}

/// The sellable unit whose barcode matches [code] exactly, if any.
Future<SellableUnitView?> findUnitByBarcode(AppDatabase db, String code) async {
  final units = await watchSellableUnits(db).first;
  final wanted = code.trim();
  for (final u in units) {
    if (u.barcode != null && u.barcode!.trim() == wanted) return u;
  }
  return null;
}
