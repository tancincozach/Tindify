import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:drift/drift.dart' show OrderingTerm;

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

    return {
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
