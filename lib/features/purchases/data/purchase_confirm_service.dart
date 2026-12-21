import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';
import '../../inventory/domain/cost_pool.dart';
import '../../products/data/catalog_service.dart';
import '../domain/alias_normalization.dart';
import '../domain/purchase_draft.dart';
import '../domain/receipt_cost_allocation.dart';

class PurchaseConfirmationResult {
  const PurchaseConfirmationResult({
    required this.purchaseId,
    required this.purchaseNo,
    required this.computedTotalCentavos,
    required this.alreadyConfirmed,
  });

  final String purchaseId;
  final String purchaseNo;
  final int computedTotalCentavos;
  final bool alreadyConfirmed;
}

/// Validates and confirms a receipt-derived purchase draft in one SQLite
/// transaction. It knows nothing about OCR, images or UI.
class PurchaseConfirmService {
  PurchaseConfirmService(this.db, this.ids, this.clock, this.catalog);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;
  final CatalogService catalog;

  /// Confirms [draft]. The scan session id is the idempotency key: repeating
  /// this call after a successful commit returns the existing purchase
  /// without applying stock or cost again.
  Future<PurchaseConfirmationResult> confirm(PurchaseDraft draft) async {
    try {
      return await db.transaction(() => _confirmInTransaction(draft));
    } on AppException {
      rethrow;
    } catch (e) {
      // A unique violation on stock_purchases.scan_session_id can only mean a
      // concurrent/duplicate confirmation already inserted the purchase.
      final existing = await _findExistingPurchase(draft.scanSessionId);
      if (existing != null) return existing;
      throw mapSqliteException(e);
    }
  }

  Future<PurchaseConfirmationResult?> _findExistingPurchase(
    String scanSessionId,
  ) async {
    final existing = await (db.select(
      db.stockPurchases,
    )..where((t) => t.scanSessionId.equals(scanSessionId))).getSingleOrNull();
    if (existing == null) return null;
    return PurchaseConfirmationResult(
      purchaseId: existing.id,
      purchaseNo: existing.purchaseNo,
      computedTotalCentavos: existing.totalCostCentavos,
      alreadyConfirmed: true,
    );
  }

  Future<PurchaseConfirmationResult> _confirmInTransaction(
    PurchaseDraft draft,
  ) async {
    // 1. Idempotency: an already-confirmed session returns its purchase.
    final existing = await _findExistingPurchase(draft.scanSessionId);
    if (existing != null) return existing;

    // 2. Validate blocking rules.
    final issues = validatePurchaseDraft(draft);
    if (issues.isNotEmpty) {
      throw ValidationException(issues.join('\n'));
    }

    final draftRow = await (db.select(
      db.receiptDrafts,
    )..where((t) => t.id.equals(draft.scanSessionId))).getSingleOrNull();
    if (draftRow == null) {
      throw const ValidationException('Receipt draft not found.');
    }
    if (draftRow.status != 'draft') {
      throw const ValidationException('Receipt draft is not editable.');
    }

    final now = clock.now().toUtc();

    // Compute the computed total from the saved line totals (including
    // skipped lines so the purchase reconciles with the paper receipt).
    var computedTotal = 0;
    for (final line in draft.lines) {
      if (line.lineTotalCentavos != null) {
        computedTotal += line.lineTotalCentavos!;
      }
    }

    final nonSkippedIndexes = <int>[];
    for (var i = 0; i < draft.lines.length; i++) {
      if (!draft.lines[i].skipped) nonSkippedIndexes.add(i);
    }
    final priced = pricePurchaseLines(
      lineTotalsCentavos: [
        for (final index in nonSkippedIndexes)
          draft.lines[index].lineTotalCentavos!,
      ],
      receiptQuantities: [
        for (final index in nonSkippedIndexes)
          draft.lines[index].receiptQuantity!,
      ],
      packSizes: [
        for (final index in nonSkippedIndexes) draft.lines[index].packSize!,
      ],
      discountCentavos: draft.printedDiscountCentavos ?? 0,
      exclusiveVatCentavos: draft.exclusiveVatCentavos,
    );
    final pricedByIndex = <int, PricedPurchaseLine>{
      for (var i = 0; i < nonSkippedIndexes.length; i++)
        nonSkippedIndexes[i]: priced[i],
    };

    // 3. Purchase header.
    final purchaseId = ids.next();
    final purchaseNo = await _nextDoc('stock_purchase', 'P');
    await db
        .into(db.stockPurchases)
        .insert(
          StockPurchasesCompanion.insert(
            id: purchaseId,
            purchaseNo: purchaseNo,
            scanSessionId: Value(draft.scanSessionId),
            supplierId: Value(draft.supplierId),
            supplierName: Value(
              draft.supplierName.trim().isEmpty
                  ? null
                  : draft.supplierName.trim(),
            ),
            referenceNo: Value(draft.receiptNumber),
            receiptDate: Value(draft.receiptDate),
            paymentMethodId: const Value(null),
            printedSubtotalCentavos: Value(draft.printedSubtotalCentavos),
            printedDiscountCentavos: Value(draft.printedDiscountCentavos),
            printedTaxCentavos: Value(draft.printedTaxCentavos),
            printedTotalCentavos: Value(draft.printedTotalCentavos),
            totalCostCentavos: computedTotal,
            imagePath: Value(draft.imagePath),
            occurredAt: now,
            note: Value(draft.notes),
            createdAt: now,
            updatedAt: now,
          ),
        );

    // 4-6. Lines, new products, stock/cost movements and learned aliases in
    // receipt order. New products are created once per client key so two
    // lines for the same new item share it.
    final createdProducts = <String, String>{};
    final supplierKey = normalizeAliasKey(draft.supplierName);
    for (var i = 0; i < draft.lines.length; i++) {
      final line = draft.lines[i];
      final description = line.description.trim();
      final descriptionValue = Value(description.isEmpty ? null : description);
      final packSize = line.packSize ?? 1;

      if (line.skipped) {
        await db
            .into(db.stockPurchaseItems)
            .insert(
              StockPurchaseItemsCompanion.insert(
                id: ids.next(),
                stockPurchaseId: purchaseId,
                productId: const Value(null),
                productUnitId: const Value(null),
                baseQty: 0,
                totalCostCentavos: Value(line.lineTotalCentavos),
                description: descriptionValue,
                receiptQuantity: Value(line.receiptQuantity),
                packSize: Value(packSize),
                allocatedAdjustmentCentavos: const Value(0),
                netLineCostCentavos: const Value(null),
                purchaseUnitCostCentavos: const Value(null),
                skipped: const Value(true),
                createdAt: now,
              ),
            );
        continue;
      }

      final product = await _resolveProduct(line, i, createdProducts);
      final resolvedProductId = product.id;
      final productUnitId = await _resolveProductUnitId(
        line.productUnitId,
        product,
        i,
      );
      final lineCost = pricedByIndex[i]!;

      await db
          .into(db.stockPurchaseItems)
          .insert(
            StockPurchaseItemsCompanion.insert(
              id: ids.next(),
              stockPurchaseId: purchaseId,
              productId: Value(resolvedProductId),
              productUnitId: Value(productUnitId),
              baseQty: lineCost.stockQuantity,
              totalCostCentavos: Value(line.lineTotalCentavos),
              description: descriptionValue,
              receiptQuantity: Value(line.receiptQuantity),
              packSize: Value(packSize),
              allocatedAdjustmentCentavos: Value(
                lineCost.allocatedAdjustmentCentavos,
              ),
              netLineCostCentavos: Value(lineCost.netLineCostCentavos),
              purchaseUnitCostCentavos: Value(
                lineCost.purchaseUnitCostCentavos,
              ),
              skipped: const Value(false),
              createdAt: now,
            ),
          );

      // Existing moving weighted-average cost policy, applied inside the
      // confirmation transaction using current on-hand stock.
      final pool = CostPool(
        onHandBaseQty: product.onHandBaseQty,
        valueCentavos: product.inventoryValueCentavos,
      );
      final stockResult = applyStockIn(
        pool: pool,
        qtyIn: lineCost.stockQuantity,
        costInCentavos: lineCost.netLineCostCentavos,
        referenceCostCentavos: product.referenceCostCentavos,
        referenceCostBaseQty: product.referenceCostBaseQty,
      );
      await db
          .into(db.inventoryMovements)
          .insert(
            InventoryMovementsCompanion.insert(
              id: ids.next(),
              productId: resolvedProductId,
              type: 'PURCHASE',
              qtyDeltaBase: lineCost.stockQuantity,
              valueDeltaCentavos: stockResult.valueDeltaCentavos,
              costVarianceCentavos: Value(stockResult.costVarianceCentavos),
              onHandAfter: stockResult.pool.onHandBaseQty,
              valueAfterCentavos: stockResult.pool.valueCentavos,
              sourceType: const Value('stock_purchase'),
              sourceId: Value(purchaseId),
              occurredAt: now,
              createdAt: now,
            ),
          );
      await (db.update(
        db.products,
      )..where((t) => t.id.equals(resolvedProductId))).write(
        ProductsCompanion(
          onHandBaseQty: Value(stockResult.pool.onHandBaseQty),
          inventoryValueCentavos: Value(stockResult.pool.valueCentavos),
          referenceCostCentavos: Value(lineCost.netLineCostCentavos),
          referenceCostBaseQty: Value(lineCost.stockQuantity),
          updatedAt: Value(now),
        ),
      );

      // Learned alias: (normalized supplier, normalized description).
      final descriptionKey = normalizeAliasKey(line.description);
      if (supplierKey.isNotEmpty && descriptionKey.isNotEmpty) {
        final existingAlias =
            await (db.select(db.supplierProductAliases)..where(
                  (t) =>
                      t.supplierNameNormalized.equals(supplierKey) &
                      t.descriptionNormalized.equals(descriptionKey),
                ))
                .getSingleOrNull();
        if (existingAlias == null) {
          await db
              .into(db.supplierProductAliases)
              .insert(
                SupplierProductAliasesCompanion.insert(
                  id: ids.next(),
                  supplierNameNormalized: supplierKey,
                  descriptionNormalized: descriptionKey,
                  productId: resolvedProductId,
                  packSize: Value(packSize),
                  lastUsedAt: now,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        } else {
          await (db.update(
            db.supplierProductAliases,
          )..where((t) => t.id.equals(existingAlias.id))).write(
            SupplierProductAliasesCompanion(
              productId: Value(resolvedProductId),
              packSize: Value(packSize),
              lastUsedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
        }
      }
    }

    // 7. Mark the draft confirmed.
    final updatedDrafts =
        await (db.update(db.receiptDrafts)..where(
              (t) =>
                  t.id.equals(draft.scanSessionId) & t.status.equals('draft'),
            ))
            .write(
              ReceiptDraftsCompanion(
                status: const Value('confirmed'),
                // The draft now points at the image kept for the purchase;
                // working files are removed by the caller after commit.
                imagePath: draft.imagePath == null
                    ? const Value.absent()
                    : Value(draft.imagePath),
                updatedAt: Value(now),
              ),
            );
    if (updatedDrafts != 1) {
      throw const ValidationException('Receipt draft is not editable.');
    }

    return PurchaseConfirmationResult(
      purchaseId: purchaseId,
      purchaseNo: purchaseNo,
      computedTotalCentavos: computedTotal,
      alreadyConfirmed: false,
    );
  }

  /// The line's product: an existing active product, or the new product it
  /// requests (created once per [NewProductInput.key] in this transaction).
  Future<Product> _resolveProduct(
    PurchaseDraftLine line,
    int index,
    Map<String, String> createdProducts,
  ) async {
    final n = index + 1;
    final label = 'Line $n';
    var productId = line.productId?.trim();
    if (productId != null && productId.isEmpty) productId = null;
    final newProduct = line.newProduct;
    if (productId == null && newProduct != null) {
      productId =
          createdProducts[newProduct.key] ??
          await catalog.insertProduct(_toProductDraft(newProduct));
      createdProducts[newProduct.key] = productId;
    }
    if (productId == null) {
      throw PurchaseLineException(
        '$label: no confirmed product.',
        problem: PurchaseLineProblem.noProduct,
        lineNumber: n,
      );
    }
    final id = productId;
    final product = await (db.select(
      db.products,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (product == null) {
      throw PurchaseLineException(
        '$label: product not found.',
        problem: PurchaseLineProblem.productNotFound,
        lineNumber: n,
      );
    }
    if (product.archivedAt != null) {
      throw PurchaseLineException(
        '$label: ${product.name} is archived. Choose another product.',
        problem: PurchaseLineProblem.productArchived,
        lineNumber: n,
        productName: product.name,
      );
    }
    return product;
  }

  /// The purchase item's unit: the requested unit when it belongs to the
  /// product and is active, otherwise the product's base unit (pack size is
  /// always expressed in base/stock units).
  Future<String> _resolveProductUnitId(
    String? requestedUnitId,
    Product product,
    int index,
  ) async {
    final units =
        await (db.select(db.productUnits)..where(
              (t) => t.productId.equals(product.id) & t.archivedAt.isNull(),
            ))
            .get();
    if (requestedUnitId != null) {
      for (final unit in units) {
        if (unit.id == requestedUnitId) return unit.id;
      }
      throw PurchaseLineException(
        'Line ${index + 1}: unit does not belong to ${product.name}.',
        problem: PurchaseLineProblem.unitMismatch,
        lineNumber: index + 1,
        productName: product.name,
      );
    }
    for (final unit in units) {
      if (unit.isBase) return unit.id;
    }
    throw PurchaseLineException(
      '${product.name} has no base unit.',
      problem: PurchaseLineProblem.noBaseUnit,
      lineNumber: index + 1,
      productName: product.name,
    );
  }

  ProductDraft _toProductDraft(NewProductInput input) {
    return ProductDraft(
      name: input.name,
      categoryId: input.categoryId,
      sku: input.sku,
      referenceCostCentavos: input.referenceCostCentavos,
      referenceCostBaseQty: input.referenceCostBaseQty,
      lowStockBaseQty: input.lowStockBaseQty,
      profitPercentBp: input.profitPercentBp,
      units: [
        for (final unit in input.units)
          ProductUnitDraft(
            unitId: unit.unitId,
            factor: unit.factor,
            priceCentavos: unit.priceCentavos,
            barcode: unit.barcode,
            isBase: unit.isBase,
            isDefaultSale: unit.isDefaultSale,
            allowsFraction: unit.allowsFraction,
          ),
      ],
    );
  }

  Future<String> _nextDoc(String name, String prefix) async {
    final row = await (db.select(
      db.documentSequences,
    )..where((t) => t.name.equals(name))).getSingleOrNull();
    final value = row?.nextValue ?? 1;
    if (row == null) {
      await db
          .into(db.documentSequences)
          .insert(
            DocumentSequencesCompanion.insert(name: name, nextValue: value + 1),
          );
    } else {
      await (db.update(db.documentSequences)..where((t) => t.name.equals(name)))
          .write(DocumentSequencesCompanion(nextValue: Value(value + 1)));
    }
    return '$prefix-${value.toString().padLeft(6, '0')}';
  }
}
