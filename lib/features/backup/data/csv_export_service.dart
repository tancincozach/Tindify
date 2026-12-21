import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:drift/drift.dart' show OrderingTerm, RowIdExtension;

import '../../../core/database/app_database.dart';
import '../../../core/time/manila_time.dart';

/// Human-readable CSV export (ADR-0007). Not a restore format.
class CsvExportService {
  CsvExportService(this.db);
  final AppDatabase db;

  /// Returns file name -> CSV text.
  Future<Map<String, String>> exportFiles() async {
    final csv = Csv();
    final sales = await (db.select(
      db.sales,
    )..orderBy([(t) => OrderingTerm.asc(t.occurredAt)])).get();
    final items =
        await (db.select(db.saleItems)..orderBy([
              (t) => OrderingTerm.asc(t.saleId),
              (t) => OrderingTerm.asc(t.lineNo),
            ]))
            .get();
    final products = await (db.select(
      db.products,
    )..orderBy([(t) => OrderingTerm.asc(t.name)])).get();
    final customers = await (db.select(
      db.customers,
    )..orderBy([(t) => OrderingTerm.asc(t.name)])).get();
    final expenses = await (db.select(
      db.expenses,
    )..orderBy([(t) => OrderingTerm.asc(t.occurredAt)])).get();
    final categories = {
      for (final c in await db.select(db.categories).get()) c.id: c.name,
    };
    final expenseCategories = {
      for (final c in await db.select(db.expenseCategories).get()) c.id: c.name,
    };
    final methods = {
      for (final m in await db.select(db.paymentMethods).get()) m.id: m.name,
    };
    final purchases = await (db.select(
      db.stockPurchases,
    )..orderBy([(t) => OrderingTerm.asc(t.occurredAt)])).get();
    final purchaseItems =
        await (db.select(db.stockPurchaseItems)..orderBy([
              (t) => OrderingTerm.asc(t.stockPurchaseId),
              (t) => OrderingTerm.asc(t.rowId),
            ]))
            .get();
    final supplierNames = {
      for (final s in await db.select(db.suppliers).get()) s.id: s.name,
    };
    final productNames = {for (final p in products) p.id: p.name};
    final purchaseById = {for (final p in purchases) p.id: p};
    final saleById = {for (final s in sales) s.id: s};
    final customerNames = {for (final c in customers) c.id: c.name};

    final salesCsv = csv.encode([
      [
        'receipt_no',
        'occurred_at',
        'customer',
        'gross_centavos',
        'line_discount_centavos',
        'order_discount_centavos',
        'total_centavos',
        'cost_centavos',
        'cash_tendered_centavos',
        'change_centavos',
        'note',
      ],
      for (final s in sales)
        [
          s.receiptNo,
          formatManilaDateTime(s.occurredAt),
          s.customerId == null ? '' : (customerNames[s.customerId] ?? ''),
          s.grossCentavos,
          s.lineDiscountCentavos,
          s.orderDiscountCentavos,
          s.totalCentavos,
          s.costCentavos,
          s.cashTenderedCentavos ?? '',
          s.changeCentavos,
          s.note ?? '',
        ],
    ]);
    final itemsCsv = csv.encode([
      [
        'receipt_no',
        'line_no',
        'product_name',
        'unit_name',
        'unit_factor',
        'base_qty',
        'unit_price_centavos',
        'gross_centavos',
        'line_discount_centavos',
        'order_discount_alloc_centavos',
        'net_centavos',
        'cost_centavos',
      ],
      for (final i in items)
        [
          saleById[i.saleId]?.receiptNo ?? '',
          i.lineNo,
          i.productName,
          i.unitName,
          i.unitFactor,
          i.baseQty,
          i.unitPriceCentavos,
          i.grossCentavos,
          i.lineDiscountCentavos,
          i.orderDiscountAllocCentavos,
          i.netCentavos,
          i.costCentavos,
        ],
    ]);
    final productsCsv = csv.encode([
      [
        'name',
        'category',
        'sku',
        'on_hand_base_qty',
        'inventory_value_centavos',
        'reference_cost_centavos',
        'reference_cost_base_qty',
        'low_stock_base_qty',
        'archived_at',
      ],
      for (final p in products)
        [
          p.name,
          p.categoryId == null ? '' : (categories[p.categoryId] ?? ''),
          p.sku ?? '',
          p.onHandBaseQty,
          p.inventoryValueCentavos,
          p.referenceCostCentavos,
          p.referenceCostBaseQty,
          p.lowStockBaseQty ?? '',
          p.archivedAt == null ? '' : formatManilaDateTime(p.archivedAt!),
        ],
    ]);
    final customersCsv = csv.encode([
      [
        'name',
        'contact',
        'balance_centavos',
        'credit_limit_centavos',
        'archived_at',
      ],
      for (final c in customers)
        [
          c.name,
          c.contact ?? '',
          c.balanceCentavos,
          c.creditLimitCentavos ?? '',
          c.archivedAt == null ? '' : formatManilaDateTime(c.archivedAt!),
        ],
    ]);
    final expensesCsv = csv.encode([
      [
        'occurred_at',
        'category',
        'description',
        'amount_centavos',
        'payment_method',
        'voided_at',
        'void_reason',
      ],
      for (final e in expenses)
        [
          formatManilaDateTime(e.occurredAt),
          expenseCategories[e.expenseCategoryId] ?? '',
          e.description,
          e.amountCentavos,
          methods[e.paymentMethodId] ?? '',
          e.voidedAt == null ? '' : formatManilaDateTime(e.voidedAt!),
          e.voidReason ?? '',
        ],
    ]);

    // Stock purchases: manual restocks and confirmed supplier receipts.
    final purchasesCsv = csv.encode([
      [
        'purchase_no',
        'occurred_at',
        'supplier',
        'receipt_no',
        'receipt_date',
        'payment_method',
        'total_cost_centavos',
        'printed_subtotal_centavos',
        'printed_discount_centavos',
        'printed_tax_centavos',
        'printed_total_centavos',
        'from_receipt_scan',
        'has_receipt_image',
        'note',
      ],
      for (final p in purchases)
        [
          p.purchaseNo,
          formatManilaDateTime(p.occurredAt),
          p.supplierName ??
              (p.supplierId == null ? '' : supplierNames[p.supplierId] ?? ''),
          p.referenceNo ?? '',
          p.receiptDate ?? '',
          p.paymentMethodId == null ? '' : (methods[p.paymentMethodId] ?? ''),
          p.totalCostCentavos,
          p.printedSubtotalCentavos ?? '',
          p.printedDiscountCentavos ?? '',
          p.printedTaxCentavos ?? '',
          p.printedTotalCentavos ?? '',
          p.scanSessionId == null ? 'no' : 'yes',
          p.imagePath == null ? 'no' : 'yes',
          p.note ?? '',
        ],
    ]);
    final purchaseItemsCsv = csv.encode([
      [
        'purchase_no',
        'product_name',
        'description_on_receipt',
        'receipt_quantity',
        'pack_size',
        'base_qty',
        'line_total_centavos',
        'allocated_adjustment_centavos',
        'net_line_cost_centavos',
        'purchase_unit_cost_centavos',
        'skipped',
      ],
      for (final i in purchaseItems)
        [
          purchaseById[i.stockPurchaseId]?.purchaseNo ?? '',
          i.productId == null ? '' : (productNames[i.productId] ?? ''),
          i.description ?? '',
          i.receiptQuantity ?? '',
          i.packSize,
          i.baseQty,
          i.totalCostCentavos ?? '',
          i.allocatedAdjustmentCentavos,
          i.netLineCostCentavos ?? '',
          i.purchaseUnitCostCentavos ?? '',
          i.skipped ? 'yes' : 'no',
        ],
    ]);

    return {
      'purchases.csv': purchasesCsv,
      'purchase_items.csv': purchaseItemsCsv,
      'sales.csv': salesCsv,
      'sale_items.csv': itemsCsv,
      'products.csv': productsCsv,
      'customers.csv': customersCsv,
      'expenses.csv': expensesCsv,
    };
  }

  Future<Uint8List> exportZipBytes() async {
    final files = await exportFiles();
    final archive = Archive();
    for (final entry in files.entries) {
      final bytes = utf8.encode(entry.value);
      archive.addFile(ArchiveFile.bytes(entry.key, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }
}
