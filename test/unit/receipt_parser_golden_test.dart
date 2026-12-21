import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/receipt_scanning/domain/ocr_result.dart';
import 'package:tindify/features/receipt_scanning/domain/parsed_receipt.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_parser_service.dart';
import 'package:tindify/features/receipt_scanning/domain/review_reason.dart';

import '../helpers/ocr_fixture_builder.dart';

/// Golden tests over real OCR dumps.
///
/// Every `test/fixtures/receipts/<name>.json` (an `OcrResult` exported by the
/// Phase 2 debug dump) is parsed and compared with `<name>.expected.json`.
///
/// To add a receipt: drop its dump in the folder and run this test. When the
/// expected file is missing it is written from the current parser output and
/// the test FAILS, asking for a human to check it against the paper receipt.
/// Fix the file by hand where the parser was wrong, then re-run. To
/// regenerate an expectation, delete its `.expected.json`.
const _fixtureDir = 'test/fixtures/receipts';
const _parser = ReceiptParserService();

void main() {
  final dumps = _dumpFiles();

  if (dumps.isEmpty) {
    test(
      'golden receipts',
      () {},
      skip:
          'No OCR dumps in $_fixtureDir: the receipt parser is UNCALIBRATED '
          'against real receipts. Export dumps from the debug build and add '
          'them here.',
    );
  }

  for (final dump in dumps) {
    final name = dump.uri.pathSegments.last;
    test('golden receipt $name', () {
      final ocr = OcrResult.fromJsonString(dump.readAsStringSync());
      final expectedFile = File(
        dump.path.replaceFirst(RegExp(r'\.json$'), '.expected.json'),
      );

      if (!expectedFile.existsSync()) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        expectedFile.writeAsStringSync(
          _encode(parsedReceiptToJson(_parser.parse(ocr, today: today), today)),
        );
        fail(
          'Wrote ${expectedFile.path} from the current parser output. '
          'Review every field against the paper receipt, correct it by hand '
          'where the parser is wrong, then re-run.',
        );
      }

      final expected = jsonDecode(expectedFile.readAsStringSync()) as Map;
      final today = DateTime.parse(expected['today'] as String);
      final actual = jsonDecode(
        _encode(parsedReceiptToJson(_parser.parse(ocr, today: today), today)),
      );
      expect(actual, expected);
    });
  }

  test('serializer output is stable', () {
    final ocr =
        (OcrFixtureBuilder()
              ..left('ABC TRADING', y: 10)
              ..left('Date: 03/04/2026', y: 50)
              ..item(100, 'RICE 25KG', quantity: '2', total: '2,900.00')
              ..labelled('TOTAL', '2,900.00', y: 160))
            .build();
    final today = DateTime(2026, 12, 21);
    final first = _encode(
      parsedReceiptToJson(_parser.parse(ocr, today: today), today),
    );
    final second = _encode(
      parsedReceiptToJson(_parser.parse(ocr, today: today), today),
    );
    expect(first, second);
    final decoded = jsonDecode(first) as Map;
    expect(decoded['today'], '2026-12-21');
    expect(decoded['receipt_date'], {
      'value': '2026-03-04',
      'source': 'read',
      'raw': '03/04/2026',
      'reasons': ['ambiguousDate'],
    });
  });
}

List<File> _dumpFiles() {
  final dir = Directory(_fixtureDir);
  if (!dir.existsSync()) return [];
  return dir
      .listSync()
      .whereType<File>()
      .where(
        (f) => f.path.endsWith('.json') && !f.path.endsWith('.expected.json'),
      )
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

String _encode(Object json) =>
    '${const JsonEncoder.withIndent('  ').convert(json)}\n';

/// Stable JSON for golden comparison: fixed key order, reasons in enum
/// order, dates without time.
Map<String, Object?> parsedReceiptToJson(
  ParsedReceipt receipt,
  DateTime today,
) => {
  'today': _isoDate(today),
  'supplier_name': receipt.supplierName.toJson(),
  'receipt_number': receipt.receiptNumber.toJson(),
  'receipt_date': receipt.receiptDate.toJson(),
  'subtotal_centavos': receipt.subtotalCentavos.toJson(),
  'discount_centavos': receipt.discountCentavos.toJson(),
  'tax_centavos': receipt.taxCentavos.toJson(),
  'total_centavos': receipt.totalCentavos.toJson(),
  'vatable_sales_centavos': receipt.vatableSalesCentavos.toJson(),
  'vat_exempt_sales_centavos': receipt.vatExemptSalesCentavos.toJson(),
  'zero_rated_sales_centavos': receipt.zeroRatedSalesCentavos.toJson(),
  'exclusive_vat_centavos': receipt.exclusiveVatCentavos,
  'reasons': reviewReasonsToJson(receipt.reasons),
  'lines': [
    for (final line in receipt.lines)
      {
        'description': line.description,
        'code': line.code,
        'quantity': line.quantity.toJson(),
        'unit_price_centavos': line.unitPriceCentavos.toJson(),
        'line_total_centavos': line.lineTotalCentavos.toJson(),
        'reasons': reviewReasonsToJson(line.reasons),
        'ocr_confidence': line.ocrConfidence,
      },
  ],
};

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
