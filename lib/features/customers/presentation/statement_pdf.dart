import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../app/localization/generated/app_localizations.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../domain/customer_ledger_view.dart';
import 'ledger_labels.dart';

const _navy = PdfColor.fromInt(0xFF0F172A);
const _teal = PdfColor.fromInt(0xFF0F766E);
const _tealSoft = PdfColor.fromInt(0xFFE6FAF7);
const _muted = PdfColor.fromInt(0xFF64748B);
const _border = PdfColor.fromInt(0xFFE2E8F0);
const _danger = PdfColor.fromInt(0xFFB91C1C);
const _success = PdfColor.fromInt(0xFF15803D);

/// A printable A4 statement for one customer and date range.
///
/// Uses the bundled Inter font: the PDF base fonts have no peso sign.
Future<Uint8List> buildStatementPdf({
  required AppLocalizations l,
  required String? storeName,
  required Customer customer,
  required String rangeLabel,
  required CustomerStatement statement,
  required DateTime generatedAtUtc,
}) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Inter-Bold.ttf'),
  );
  final doc = pw.Document(
    title: '${l.customerStatement} — ${customer.name}',
    author: storeName,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );

  String money(int c) => Money(c).format();
  String signed(int c) => c > 0 ? '+${money(c)}' : money(c);

  pw.Widget stat(String label, int centavos, {PdfColor? color}) => pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _tealSoft,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: _muted)),
          pw.SizedBox(height: 4),
          pw.Text(
            money(centavos),
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: color ?? _navy,
            ),
          ),
        ],
      ),
    ),
  );

  final s = statement;
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (context) => context.pageNumber == 1
          ? pw.SizedBox()
          : pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 8),
              child: pw.Text(
                '${customer.name} · $rangeLabel',
                style: const pw.TextStyle(fontSize: 9, color: _muted),
              ),
            ),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            '${storeName ?? ''} · ${formatManilaMediumDate(generatedAtUtc)}',
            style: const pw.TextStyle(fontSize: 8, color: _muted),
          ),
          pw.Text(
            '${context.pageNumber} / ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: _muted),
          ),
        ],
      ),
      build: (context) => [
        if (storeName != null)
          pw.Text(
            storeName,
            style: pw.TextStyle(
              fontSize: 18,
              fontWeight: pw.FontWeight.bold,
              color: _teal,
            ),
          ),
        pw.SizedBox(height: 2),
        pw.Text(
          l.customerStatement,
          style: pw.TextStyle(
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
            color: _navy,
          ),
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    customer.name,
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (customer.contact != null && customer.contact!.isNotEmpty)
                    pw.Text(
                      customer.contact!,
                      style: const pw.TextStyle(fontSize: 10, color: _muted),
                    ),
                ],
              ),
            ),
            pw.Text(
              rangeLabel,
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          children: [
            stat(l.statementOpening, s.openingBalanceCentavos),
            pw.SizedBox(width: 8),
            stat(l.totalPurchases, s.totals.purchasesCentavos),
            pw.SizedBox(width: 8),
            stat(l.totalPayments, s.totals.paymentsCentavos, color: _success),
            pw.SizedBox(width: 8),
            stat(
              l.closingBalance,
              s.closingBalanceCentavos,
              color: s.closingBalanceCentavos > 0 ? _danger : _success,
            ),
          ],
        ),
        pw.SizedBox(height: 18),
        if (s.entries.isEmpty)
          pw.Text(
            l.noTransactionsInRange,
            style: const pw.TextStyle(color: _muted),
          )
        else
          pw.TableHelper.fromTextArray(
            border: null,
            headerDecoration: const pw.BoxDecoration(color: _tealSoft),
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _border)),
            ),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
            columnWidths: {
              0: const pw.FlexColumnWidth(1.3),
              1: const pw.FlexColumnWidth(3),
              2: const pw.FlexColumnWidth(1.5),
              3: const pw.FlexColumnWidth(1.5),
            },
            headers: [l.date, l.description, l.amount, l.balance],
            data: [
              for (final v in s.entries)
                [
                  formatManilaMediumDate(v.entry.occurredAt),
                  [
                    ledgerTypeLabel(l, v.entry.type),
                    ?v.receiptNo,
                    if (v.entry.note != null && v.entry.note!.isNotEmpty)
                      v.entry.note!,
                  ].join(' · '),
                  signed(v.entry.amountCentavos),
                  money(v.entry.balanceAfterCentavos),
                ],
            ],
          ),
      ],
    ),
  );
  return doc.save();
}
