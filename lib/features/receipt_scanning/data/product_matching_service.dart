import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../purchases/domain/alias_normalization.dart';
import '../domain/product_matcher.dart';

/// Loads the catalog and a supplier's learned aliases into a [ProductMatcher]
/// (spec section 5, Phase 4).
///
/// Three queries per load, independent of catalog size: products, active
/// unit barcodes and the supplier's aliases.
class ProductMatchingService {
  /// Creates a service reading from [db].
  ProductMatchingService(this.db);

  final AppDatabase db;

  /// Builds a matcher for one review session.
  ///
  /// Archived products are loaded with their archived flag so an alias that
  /// points at one is reported instead of silently ignored; the matcher never
  /// suggests them. Only aliases whose supplier key equals
  /// `normalizeAliasKey(supplierName)` are loaded, most recently used first;
  /// a null or blank supplier name loads none.
  Future<ProductMatcher> loadMatcher({String? supplierName}) async {
    final products = await db.select(db.products).get();
    final barcodes = await _activeBarcodesByProduct();
    final aliases = await _aliasesFor(supplierName);
    return ProductMatcher(
      products: [
        for (final p in products)
          MatchableProduct(
            id: p.id,
            name: p.name,
            sku: p.sku,
            barcodes: barcodes[p.id] ?? const [],
            archived: p.archivedAt != null,
          ),
      ],
      aliases: aliases,
    );
  }

  Future<Map<String, List<String>>> _activeBarcodesByProduct() async {
    final query = db.selectOnly(db.productUnits)
      ..addColumns([db.productUnits.productId, db.productUnits.barcode])
      ..where(
        db.productUnits.archivedAt.isNull() &
            db.productUnits.barcode.isNotNull(),
      );
    final byProduct = <String, List<String>>{};
    for (final row in await query.get()) {
      final barcode = row.read(db.productUnits.barcode)!.trim();
      if (barcode.isEmpty) continue;
      final productId = row.read(db.productUnits.productId)!;
      (byProduct[productId] ??= <String>[]).add(barcode);
    }
    return byProduct;
  }

  Future<List<LearnedAlias>> _aliasesFor(String? supplierName) async {
    final supplierKey = normalizeAliasKey(supplierName ?? '');
    if (supplierKey.isEmpty) return const [];
    final rows =
        await (db.select(db.supplierProductAliases)
              ..where((t) => t.supplierNameNormalized.equals(supplierKey))
              ..orderBy([
                (t) => OrderingTerm.desc(t.lastUsedAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    return [
      for (final row in rows)
        LearnedAlias(
          descriptionKey: row.descriptionNormalized,
          productId: row.productId,
          packSize: row.packSize,
        ),
    ];
  }
}
