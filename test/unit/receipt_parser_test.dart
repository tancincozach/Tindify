import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/receipt_scanning/domain/ocr_result.dart';
import 'package:tindify/features/receipt_scanning/domain/parsed_receipt.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_parser_patterns.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_row_builder.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_parser_service.dart';
import 'package:tindify/features/receipt_scanning/domain/review_reason.dart';

import '../helpers/ocr_fixture_builder.dart';

final _today = DateTime(2026, 12, 21);
const _parser = ReceiptParserService();

ParsedReceipt parse(OcrResult ocr) => _parser.parse(ocr, today: _today);

/// Supplier header, date and receipt number used by most cases.
OcrFixtureBuilder receipt({String date = '12/20/2026'}) => OcrFixtureBuilder()
  ..left('GOLDEN HARVEST TRADING', y: 20)
  ..left('123 Rizal Ave, Brgy. San Roque, Antipolo City', y: 60)
  ..left('VAT REG TIN: 123-456-789-000', y: 100)
  ..left('SALES INVOICE', y: 140)
  ..left('SI No. 004512', y: 180)
  ..left('Date: $date', y: 220);

void expectValue<T extends Object>(
  ReceiptValue<T> field,
  T? value,
  FieldSource source, {
  Set<ReviewReason> reasons = const {},
}) {
  expect(field.value, value, reason: 'value of $field');
  expect(field.source, source, reason: 'source of $field');
  expect(field.reasons, reasons, reason: 'reasons of $field');
}

void main() {
  group('empty and header-only input', () {
    test('empty OCR result gives an empty receipt without crashing', () {
      final result = parse(
        const OcrResult(imageWidth: 0, imageHeight: 0, blocks: []),
      );
      expect(result.lines, isEmpty);
      expect(result.supplierName.isMissing, isTrue);
      expect(result.totalCentavos.isMissing, isTrue);
      expect(result.reasons, {ReviewReason.missingDate});
    });

    test('elements with blank text are ignored', () {
      final result = parse((OcrFixtureBuilder()..left('   ', y: 10)).build());
      expect(result.lines, isEmpty);
    });

    test('reads supplier, receipt number and date from the header', () {
      final ocr =
          (receipt()
                ..item(300, 'SUGAR WHITE 1KG', total: '85.00')
                ..labelled('TOTAL', '85.00', y: 400))
              .build();
      final result = parse(ocr);
      expectValue(
        result.supplierName,
        'GOLDEN HARVEST TRADING',
        FieldSource.read,
      );
      expectValue(result.receiptNumber, '004512', FieldSource.read);
      expectValue(result.receiptDate, '2026-12-20', FieldSource.read);
      expect(result.reasons, isEmpty);
    });

    test('receipt number labels', () {
      for (final (label, number) in [
        ('OR# 0012345', '0012345'),
        ('OR No. 98765', '98765'),
        ('O.R. No: A-1002', 'A-1002'),
        ('Invoice No. INV-2026-001', 'INV-2026-001'),
        ('Receipt No.: 00123', '00123'),
        ('Ref: GC8812', 'GC8812'),
      ]) {
        final ocr =
            (OcrFixtureBuilder()
                  ..left('ABC STORE', y: 10)
                  ..left(label, y: 50))
                .build();
        expect(parse(ocr).receiptNumber.value, number, reason: label);
      }
    });

    test('supplier skips receipt labels and joins a company-suffix row', () {
      final ocr =
          (OcrFixtureBuilder()
                ..left('OFFICIAL RECEIPT', y: 10)
                ..left('SAN MIGUEL DISTRIBUTION', y: 50)
                ..left('CORPORATION', y: 90)
                ..left('Tel. 8123-4567', y: 130)
                ..item(200, 'BEER PALE 320ML', total: '1,200.00'))
              .build();
      expect(
        parse(ocr).supplierName.value,
        'SAN MIGUEL DISTRIBUTION CORPORATION',
      );
    });
  });

  group('amount formats on item rows', () {
    test('currency symbols, commas, whole numbers and tax flags', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE DINORADO 25KG', total: '₱1,450.00')
                ..item(340, 'COOKING OIL 1L', total: 'P 95.50')
                ..item(380, 'SOY SAUCE 1L', total: 'PHP58')
                ..item(420, 'VINEGAR 1L', total: 'Php 42.25')
                ..item(460, 'SALT IODIZED 500G', total: '850')
                ..item(500, 'NOODLES BEEF 55G', total: '120.00V')
                ..item(540, 'BREAD LOAF', total: '65.00 X'))
              .build();
      final totals = parse(ocr).lines
          .map((l) => l.lineTotalCentavos.value)
          .toList();
      expect(totals, [145000, 9550, 5800, 4225, 85000, 12000, 6500]);
    });

    test('currency symbol printed as a separate element', () {
      final ocr =
          (receipt()
                ..left('SARDINES 155G', y: 300)
                ..right('P', y: 300, right: 860)
                ..right('1,200.00', y: 300))
              .build();
      final line = parse(ocr).lines.single;
      expect(line.description, 'SARDINES 155G');
      expect(line.lineTotalCentavos.value, 120000);
    });
  });

  group('item layouts', () {
    test('description, quantity, unit price and total on one row', () {
      final ocr =
          (receipt()..item(
                300,
                'NESCAFE CLASSIC 3IN1 28G',
                quantity: '24',
                unitPrice: '12.50',
                total: '300.00',
              ))
              .build();
      final line = parse(ocr).lines.single;
      expect(line.description, 'NESCAFE CLASSIC 3IN1 28G');
      expectValue(line.quantity, 24, FieldSource.read);
      expectValue(line.unitPriceCentavos, 1250, FieldSource.read);
      expectValue(line.lineTotalCentavos, 30000, FieldSource.read);
      expect(line.reasons, isEmpty);
    });

    test('unit price before quantity is resolved by arithmetic', () {
      final ocr =
          (receipt()
                ..left('EVAP MILK 370ML', y: 300)
                ..left('35.00', y: 300, x: 520)
                ..left('48', y: 300, x: 680)
                ..right('1,680.00', y: 300))
              .build();
      final line = parse(ocr).lines.single;
      expect(line.quantity.value, 48);
      expect(line.unitPriceCentavos.value, 3500);
      expect(line.reasons, isEmpty);
    });

    test('description and total only: quantity and unit price missing', () {
      final ocr = (receipt()..item(300, 'SOAP BAR 135G', total: '432.00'))
          .build();
      final line = parse(ocr).lines.single;
      expectValue(
        line.quantity,
        null,
        FieldSource.missing,
        reasons: {ReviewReason.missingQuantity},
      );
      expectValue(
        line.unitPriceCentavos,
        null,
        FieldSource.missing,
        reasons: {ReviewReason.missingUnitPrice},
      );
      expectValue(line.lineTotalCentavos, 43200, FieldSource.read);
    });

    test('two-row item with "@"', () {
      final ocr =
          (receipt()
                ..left('LUCKY ME PANCIT CANTON 60G', y: 300)
                ..left('24 @ 12.50', y: 340, x: 80)
                ..right('300.00', y: 340))
              .build();
      final line = parse(ocr).lines.single;
      expect(line.description, 'LUCKY ME PANCIT CANTON 60G');
      expectValue(line.quantity, 24, FieldSource.read);
      expectValue(line.unitPriceCentavos, 1250, FieldSource.read);
      expectValue(line.lineTotalCentavos, 30000, FieldSource.read);
    });

    test('two-row item with "x" and with a glued "24X12.50"', () {
      for (final detail in ['24 x 12.50', '24X12.50', '24 PCS @ 12.50']) {
        final ocr =
            (receipt()
                  ..left('KOPIKO BLACK 30G', y: 300)
                  ..left(detail, y: 340, x: 80)
                  ..right('300.00', y: 340))
                .build();
        final line = parse(ocr).lines.single;
        expect(line.description, 'KOPIKO BLACK 30G', reason: detail);
        expect(line.quantity.value, 24, reason: detail);
        expect(line.unitPriceCentavos.value, 1250, reason: detail);
        expect(line.lineTotalCentavos.value, 30000, reason: detail);
      }
    });

    test('missing line total is derived from quantity × unit price', () {
      final ocr =
          (receipt()
                ..left('PIATTOS CHEESE 85G', y: 300)
                ..left('10 @ 32.00', y: 340, x: 80))
              .build();
      final line = parse(ocr).lines.single;
      expectValue(
        line.lineTotalCentavos,
        32000,
        FieldSource.derived,
        reasons: {ReviewReason.derivedValue},
      );
    });

    test('a detail row under a line that has only its total', () {
      final ocr =
          (receipt()
                ..item(300, 'COKE 1.5L', total: '150.00')
                ..left('3 @ 50.00', y: 340, x: 80))
              .build();
      final line = parse(ocr).lines.single;
      expect(line.description, 'COKE 1.5L');
      expect(line.quantity.value, 3);
      expect(line.unitPriceCentavos.value, 5000);
      expect(line.lineTotalCentavos.source, FieldSource.read);
    });

    test('unit price derived only when total divides exactly', () {
      final ocr =
          (receipt()
                ..item(300, 'GARLIC 1KG', quantity: '4', total: '600.00')
                ..item(340, 'ONION 1KG', quantity: '3', total: '100.00'))
              .build();
      final lines = parse(ocr).lines;
      expectValue(
        lines[0].unitPriceCentavos,
        15000,
        FieldSource.derived,
        reasons: {ReviewReason.derivedValue},
      );
      // 10000 / 3 is not a whole centavo amount; a 1-centavo remainder is
      // still accepted as a quantity, but the unit price stays missing.
      expect(lines[1].quantity.value, 3);
      expectValue(
        lines[1].unitPriceCentavos,
        null,
        FieldSource.missing,
        reasons: {ReviewReason.missingUnitPrice},
      );
    });

    test('quantity × unit price ≠ total flags arithmeticMismatch', () {
      final ocr =
          (receipt()..item(
                300,
                'MILO 22G',
                quantity: '12',
                unitPrice: '8.50',
                total: '110.00',
              ))
              .build();
      final line = parse(ocr).lines.single;
      expect(line.quantity.value, 12);
      expect(line.unitPriceCentavos.value, 850);
      expect(line.lineTotalCentavos.value, 11000);
      expect(line.reasons, {ReviewReason.arithmeticMismatch});
    });

    test('a 1-centavo difference is not a mismatch', () {
      final ocr =
          (receipt()..item(
                300,
                'CANDY',
                quantity: '3',
                unitPrice: '3.33',
                total: '10.00',
              ))
              .build();
      expect(parse(ocr).lines.single.reasons, isEmpty);
    });

    test('zero line total is a free-goods line flagged zeroPrice', () {
      final ocr = (receipt()..item(300, 'FREE TUMBLER', total: '0.00')).build();
      expect(parse(ocr).lines.single.reasons, {ReviewReason.zeroPrice});
    });

    test('leading barcode becomes the code, not the description', () {
      final ocr =
          (receipt()..item(
                300,
                '4800016644290 SKYFLAKES CRACKERS 250G',
                total: '58.00',
              ))
              .build();
      final line = parse(ocr).lines.single;
      expect(line.code, '4800016644290');
      expect(line.description, 'SKYFLAKES CRACKERS 250G');
    });

    test('a non-integer number is never a quantity', () {
      final ocr =
          (receipt()..item(
                300,
                'PORK LIEMPO',
                quantity: '1.5',
                unitPrice: '320.00',
                total: '480.00',
              ))
              .build();
      final line = parse(ocr).lines.single;
      expect(line.quantity.isMissing, isTrue);
      expect(line.unitPriceCentavos.value, 32000);
      expect(line.lineTotalCentavos.value, 48000);
    });
  });

  group('numbers inside descriptions are not quantities', () {
    test('1KG, 155G, 72s, 500ML, 3in1', () {
      final ocr =
          (receipt()
                ..item(300, 'SUGAR 1KG', total: '85.00')
                ..item(340, 'SARDINES 155G', total: '24.00')
                ..item(380, 'TISSUE 72s', total: '120.00')
                ..item(420, 'SHAMPOO 500ML', total: '210.00')
                ..item(460, 'KOPIKO 3in1', total: '60.00'))
              .build();
      final lines = parse(ocr).lines;
      expect(lines.map((l) => l.description), [
        'SUGAR 1KG',
        'SARDINES 155G',
        'TISSUE 72s',
        'SHAMPOO 500ML',
        'KOPIKO 3in1',
      ]);
      for (final line in lines) {
        expect(line.quantity.isMissing, isTrue, reason: line.description);
      }
    });

    test('a bare number right after a word stays in the description', () {
      final ocr = (receipt()..item(300, 'LUCKY ME BEEF 55', total: '300.00'))
          .build();
      final line = parse(ocr).lines.single;
      expect(line.description, 'LUCKY ME BEEF 55');
      expect(line.quantity.isMissing, isTrue);
    });
  });

  group('digit normalization', () {
    test('only on the amount column, with normalizedDigits', () {
      final ocr =
          (receipt()
                ..item(300, 'SOAP BOX 6S', total: '3OO.5O')
                ..labelled('TOTAL', '3OO.5O', y: 400))
              .build();
      final result = parse(ocr);
      final line = result.lines.single;
      expect(line.description, 'SOAP BOX 6S', reason: 'never normalized');
      expectValue(
        line.lineTotalCentavos,
        30050,
        FieldSource.read,
        reasons: {ReviewReason.normalizedDigits},
      );
      expectValue(
        result.totalCentavos,
        30050,
        FieldSource.read,
        reasons: {ReviewReason.normalizedDigits},
      );
    });

    test('look-alikes inside a description are left as printed', () {
      final ocr = (receipt()..item(300, 'SOAP lO PCS BOX', total: '6O.00'))
          .build();
      final line = parse(ocr).lines.single;
      expect(line.description, 'SOAP lO PCS BOX');
      expect(line.lineTotalCentavos.value, 6000);
      expect(line.lineTotalCentavos.reasons, {ReviewReason.normalizedDigits});
    });

    test('a look-alike token outside the amount column is not repaired', () {
      final ocr =
          (receipt()
                ..item(300, 'SUGAR 1KG', total: '85.00')
                ..left('BOX lO', y: 340))
              .build();
      final lines = parse(ocr).lines;
      expect(lines, hasLength(1));
      expect(lines.single.description, 'SUGAR 1KG');
    });
  });

  group('receipt-level totals', () {
    test('discount row in the footer', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE 25KG', total: '1,450.00')
                ..item(340, 'OIL 1L', total: '95.00')
                ..labelled('SUBTOTAL', '1,545.00', y: 420)
                ..labelled('LESS: DISCOUNT', '(45.00)', y: 460)
                ..labelled('TOTAL', '1,500.00', y: 500))
              .build();
      final result = parse(ocr);
      expectValue(result.subtotalCentavos, 154500, FieldSource.read);
      expectValue(result.discountCentavos, 4500, FieldSource.read);
      expectValue(result.totalCentavos, 150000, FieldSource.read);
      expect(result.reasons, isEmpty);
    });

    test('item-level discount rows are added to the receipt discount', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE 25KG', total: '1,450.00')
                ..labelled('ITEM DISC', '-50.00', y: 340)
                ..item(380, 'OIL 1L', total: '95.00')
                ..labelled('LESS', '5.00', y: 420)
                ..labelled('TOTAL', '1,490.00', y: 500))
              .build();
      final result = parse(ocr);
      expect(result.lines.map((l) => l.description), ['RICE 25KG', 'OIL 1L']);
      expectValue(
        result.discountCentavos,
        5500,
        FieldSource.derived,
        reasons: {ReviewReason.derivedValue},
      );
      expect(result.reasons, isEmpty);
    });

    test('a footer discount equal to the item discounts is not doubled', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE 25KG', total: '1,450.00')
                ..labelled('ITEM DISC', '-50.00', y: 340)
                ..labelled('TOTAL DISCOUNT', '50.00', y: 420)
                ..labelled('TOTAL', '1,400.00', y: 460))
              .build();
      final result = parse(ocr);
      expectValue(result.discountCentavos, 5000, FieldSource.read);
      expect(result.reasons, isEmpty);
    });

    test('VAT-inclusive breakdown is informational', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE 25KG', total: '1,120.00')
                ..item(340, 'EGGS TRAY', total: '230.00')
                ..labelled('TOTAL', '1,350.00', y: 420)
                ..labelled('VATable Sales', '1,000.00', y: 460)
                ..labelled('VAT Amount', '120.00', y: 500)
                ..labelled('VAT-Exempt Sales', '230.00', y: 540)
                ..labelled('Zero-Rated Sales', '0.00', y: 580))
              .build();
      final result = parse(ocr);
      expect(result.totalCentavos.value, 135000);
      expect(result.vatableSalesCentavos.value, 100000);
      expect(result.taxCentavos.value, 12000);
      expect(result.vatExemptSalesCentavos.value, 23000);
      expect(result.zeroRatedSalesCentavos.value, 0);
      expect(result.exclusiveVatCentavos, 0);
      expect(result.reasons, isEmpty);
      expect(result.lines, hasLength(2));
    });

    test('VAT added on top is detected and flagged', () {
      final ocr =
          (receipt()
                ..item(300, 'CEMENT 40KG', quantity: '4', total: '1,000.00')
                ..labelled('SUBTOTAL', '1,000.00', y: 420)
                ..labelled('12% VAT', '120.00', y: 460)
                ..labelled('TOTAL AMOUNT DUE', '1,120.00', y: 500))
              .build();
      final result = parse(ocr);
      expect(result.exclusiveVatCentavos, 12000);
      expect(result.reasons, {ReviewReason.vatAddedOnTop});
    });

    test('inconsistent totals are flagged totalMismatch', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE 25KG', total: '1,450.00')
                ..item(340, 'OIL 1L', total: '95.00')
                ..labelled('SUBTOTAL', '1,600.00', y: 420)
                ..labelled('TOTAL', '1,600.00', y: 460))
              .build();
      expect(parse(ocr).reasons, {ReviewReason.totalMismatch});
    });

    test('plain TOTAL before AMOUNT DUE is used as the subtotal', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE 25KG', total: '1,000.00')
                ..labelled('TOTAL', '1,000.00', y: 420)
                ..labelled('LESS 5%', '50.00', y: 460)
                ..labelled('AMOUNT DUE', '950.00', y: 500))
              .build();
      final result = parse(ocr);
      expect(result.subtotalCentavos.value, 100000);
      expect(result.discountCentavos.value, 5000);
      expect(result.totalCentavos.value, 95000);
      expect(result.reasons, isEmpty);
    });

    test('payment lines are ignored', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE 25KG', total: '1,450.00')
                ..labelled('TOTAL', '1,450.00', y: 400)
                ..labelled('CASH', '2,000.00', y: 440)
                ..labelled('CHANGE', '550.00', y: 480)
                ..labelled('AMOUNT PAID', '1,450.00', y: 520)
                ..labelled('GCASH', '0.00', y: 560))
              .build();
      final result = parse(ocr);
      expect(result.lines, hasLength(1));
      expect(result.totalCentavos.value, 145000);
      expect(result.reasons, isEmpty);
    });

    test('payment rows between items are not items', () {
      final ocr =
          (OcrFixtureBuilder()
                ..left('ABC STORE', y: 10)
                ..item(100, 'RICE 25KG', total: '1,450.00')
                ..labelled('CASH TENDERED', '2,000.00', y: 140))
              .build();
      expect(parse(ocr).lines, hasLength(1));
    });
  });

  group('dates', () {
    test('missing date', () {
      final ocr =
          (OcrFixtureBuilder()
                ..left('ABC STORE', y: 10)
                ..item(100, 'RICE 25KG', total: '1,450.00'))
              .build();
      final result = parse(ocr);
      expectValue(
        result.receiptDate,
        null,
        FieldSource.missing,
        reasons: {ReviewReason.missingDate},
      );
      expect(result.reasons, {ReviewReason.missingDate});
    });

    test('ambiguous date is month-first and flagged on field and receipt', () {
      final result = parse(receipt(date: '03/04/2026').build());
      expectValue(
        result.receiptDate,
        '2026-03-04',
        FieldSource.read,
        reasons: {ReviewReason.ambiguousDate},
      );
      expect(result.receiptDate.rawText, '03/04/2026');
      expect(result.reasons, contains(ReviewReason.ambiguousDate));
    });

    test('future date is flagged on field and receipt', () {
      final result = parse(receipt(date: 'Jan 5, 2027').build());
      expect(result.receiptDate.value, '2027-01-05');
      expect(result.receiptDate.reasons, {ReviewReason.futureDate});
      expect(result.reasons, contains(ReviewReason.futureDate));
    });

    test('written-month date', () {
      final result = parse(receipt(date: '05 DEC 2026').build());
      expectValue(result.receiptDate, '2026-12-05', FieldSource.read);
    });
  });

  group('OCR geometry', () {
    OcrFixtureBuilder twoColumnReceipt() => receipt()
      ..item(300, 'RICE DINORADO 25KG', quantity: '2', total: '2,900.00')
      ..item(340, 'COOKING OIL 1L', quantity: '6', total: '570.00')
      ..left('KOPIKO BLACK 30G', y: 380)
      ..left('24 @ 12.50', y: 420, x: 80)
      ..right('300.00', y: 420)
      ..item(460, 'SUGAR 1KG', total: '85.00')
      ..labelled('TOTAL', '3,855.00', y: 540);

    void expectTwoColumnResult(ParsedReceipt result) {
      expect(result.supplierName.value, 'GOLDEN HARVEST TRADING');
      expect(result.receiptDate.value, '2026-12-20');
      expect(result.lines.map((l) => l.description), [
        'RICE DINORADO 25KG',
        'COOKING OIL 1L',
        'KOPIKO BLACK 30G',
        'SUGAR 1KG',
      ]);
      expect(result.lines.map((l) => l.lineTotalCentavos.value), [
        290000,
        57000,
        30000,
        8500,
      ]);
      expect(result.lines.map((l) => l.quantity.value), [2, 6, 24, null]);
      expect(result.totalCentavos.value, 385500);
      expect(result.reasons, isEmpty);
    }

    test('column-split blocks are rejoined into rows', () {
      final ocr = twoColumnReceipt().build(splitColumns: true);
      expect(ocr.blocks, hasLength(2));
      expectTwoColumnResult(parse(ocr));
    });

    test('out-of-order lines are put back in reading order', () {
      for (final seed in [1, 2, 3, 42]) {
        final ocr = twoColumnReceipt().build(
          splitColumns: true,
          shuffleSeed: seed,
        );
        expectTwoColumnResult(parse(ocr));
      }
    });

    test('skewed photo is straightened using the median line angle', () {
      for (final degrees in [-4.0, -2.0, 2.0, 4.0]) {
        final ocr = twoColumnReceipt().build(
          splitColumns: true,
          shuffleSeed: 5,
          skewDegrees: degrees,
        );
        expect(ReceiptRowBuilder.medianLineAngle(ocr), closeTo(degrees, 1e-9));
        expectTwoColumnResult(parse(ocr));
      }
    });

    test('skew without row reconstruction would mix rows', () {
      // Sanity check that the skew test is meaningful: at 4° the amount
      // column drifts more than one row height.
      final ocr = twoColumnReceipt().build(skewDegrees: 4);
      final rice = ocr.elements.firstWhere((e) => e.text == 'RICE');
      final amount = ocr.elements.firstWhere((e) => e.text == '2,900.00');
      expect(
        (amount.boundingBox.centerY - rice.boundingBox.centerY).abs(),
        greaterThan(40),
      );
    });

    test('low ML Kit confidence is flagged only when reported', () {
      final ocr =
          (receipt()
                ..item(300, 'RICE 25KG', total: '1,450.00', confidence: 0.3)
                ..item(340, 'OIL 1L', total: '95.00', confidence: 0.95)
                ..item(380, 'SALT 1KG', total: '20.00'))
              .build();
      final lines = parse(ocr).lines;
      expect(lines[0].reasons, {ReviewReason.lowOcrConfidence});
      expect(lines[0].ocrConfidence, 0.3);
      expect(lines[1].reasons, isEmpty);
      expect(lines[2].reasons, isEmpty);
      expect(lines[2].ocrConfidence, isNull);
      expect(kLowOcrConfidence, inInclusiveRange(0, 1));
    });
  });

  group('synthetic whole receipts (uncalibrated against real receipts)', () {
    test('grocery wholesaler with VATable / VAT / VAT-Exempt breakdown', () {
      final ocr =
          (OcrFixtureBuilder()
                ..left('PUREGOLD PRICE CLUB INC.', y: 20)
                ..left('Km 22 National Highway, Brgy. Pulong Sta. Cruz', y: 60)
                ..left('VAT REG TIN 000-321-654-00012', y: 100)
                ..left('MIN: 140912345 SN: X8812', y: 140)
                ..left('OFFICIAL RECEIPT', y: 180)
                ..left('OR# 0098123', y: 220)
                ..left('12/18/2026 14:05', y: 260)
                ..left('QTY DESCRIPTION AMOUNT', y: 300)
                ..item(
                  340,
                  '4800016644290 SKYFLAKES 250G',
                  quantity: '10',
                  unitPrice: '58.00',
                  total: '580.00V',
                )
                ..item(
                  380,
                  'ALASKA EVAP 370ML',
                  quantity: '48',
                  unitPrice: '35.00',
                  total: '1,680.00V',
                )
                ..item(420, 'EGGS LARGE 30S', quantity: '2', total: '460.00X')
                ..labelled('ITEMS: 3', '', y: 460)
                ..labelled('TOTAL', '2,720.00', y: 500)
                ..labelled('CASH', '3,000.00', y: 540)
                ..labelled('CHANGE', '280.00', y: 580)
                ..labelled('VATable Sales', '2,000.00', y: 620)
                ..labelled('VAT Amount', '260.00', y: 660)
                ..labelled('VAT-Exempt Sales', '460.00', y: 700)
                ..labelled('Zero-Rated Sales', '0.00', y: 740)
                ..left('THANK YOU, COME AGAIN!', y: 780))
              .build(splitColumns: true, shuffleSeed: 11);
      final result = parse(ocr);
      expect(result.supplierName.value, 'PUREGOLD PRICE CLUB INC.');
      expect(result.receiptNumber.value, '0098123');
      expect(result.receiptDate.value, '2026-12-18');
      expect(result.lines, hasLength(3));
      final skyflakes = result.lines[0];
      expect(skyflakes.code, '4800016644290');
      expect(skyflakes.description, 'SKYFLAKES 250G');
      expect(skyflakes.quantity.value, 10);
      expect(skyflakes.unitPriceCentavos.value, 5800);
      expect(skyflakes.lineTotalCentavos.value, 58000);
      expect(result.lines[1].quantity.value, 48);
      expect(result.lines[2].quantity.value, 2);
      expect(result.lines[2].unitPriceCentavos.value, 23000);
      expect(result.lines[2].unitPriceCentavos.source, FieldSource.derived);
      expect(result.totalCentavos.value, 272000);
      expect(result.vatableSalesCentavos.value, 200000);
      expect(result.taxCentavos.value, 26000);
      expect(result.vatExemptSalesCentavos.value, 46000);
      expect(result.zeroRatedSalesCentavos.value, 0);
      expect(result.exclusiveVatCentavos, 0);
      expect(result.reasons, isEmpty);
    });

    test('sari-sari supplier with "@" two-row items and a discount', () {
      final ocr =
          (OcrFixtureBuilder()
                ..left("ALING NENA'S WHOLESALE", y: 20)
                ..left('Purok 3, Brgy. Malinta, Valenzuela City', y: 60)
                ..left('NON-VAT REG TIN 222-333-444-000', y: 100)
                ..left('Date: Dec 19, 2026', y: 140)
                ..left('Invoice No. 2026-0457', y: 180)
                ..left('NESCAFE CLASSIC STICK 2G', y: 240)
                ..left('48 @ 2.25', y: 280, x: 80)
                ..right('108.00', y: 280)
                ..left('BEAR BRAND 33G', y: 320)
                ..left('24 x 18.75', y: 360, x: 80)
                ..right('450.00', y: 360)
                ..left('CHAMPION DETERGENT 70G', y: 400)
                ..left('72X7.50', y: 440, x: 80)
                ..right('540.00', y: 440)
                ..labelled('SUB TOTAL', '1,098.00', y: 500)
                ..labelled('LESS: SUKI DISCOUNT', '18.00-', y: 540)
                ..labelled('GRAND TOTAL', 'P1,080.00', y: 580)
                ..labelled('AMOUNT PAID', '1,100.00', y: 620)
                ..labelled('CHANGE', '20.00', y: 660))
              .build();
      final result = parse(ocr);
      expect(result.supplierName.value, "ALING NENA'S WHOLESALE");
      expect(result.receiptNumber.value, '2026-0457');
      expect(result.receiptDate.value, '2026-12-19');
      expect(result.receiptDate.reasons, isEmpty);
      expect(result.lines.map((l) => l.description), [
        'NESCAFE CLASSIC STICK 2G',
        'BEAR BRAND 33G',
        'CHAMPION DETERGENT 70G',
      ]);
      expect(result.lines.map((l) => l.quantity.value), [48, 24, 72]);
      expect(result.lines.map((l) => l.unitPriceCentavos.value), [
        225,
        1875,
        750,
      ]);
      for (final line in result.lines) {
        expect(line.allReasons, isEmpty, reason: line.description);
      }
      expect(result.subtotalCentavos.value, 109800);
      expect(result.discountCentavos.value, 1800);
      expect(result.totalCentavos.value, 108000);
      expect(result.reasons, isEmpty);
    });

    test('skewed, column-split, shuffled distributor receipt', () {
      final builder = OcrFixtureBuilder()
        ..left('MEGA SARDINES DISTRIBUTOR', y: 20)
        ..left('Tel. 0917-555-1234', y: 60)
        ..left('CHARGE INVOICE', y: 100)
        ..left('Ref: CI-88123', y: 140)
        ..left('2026-12-15', y: 180)
        ..item(
          240,
          'MEGA SARDINES TOMATO 155G',
          quantity: '100',
          unitPrice: '21.50',
          total: '2,150.00',
        )
        ..item(
          280,
          'MEGA SARDINES HOT 155G',
          quantity: '50',
          unitPrice: '22.00',
          total: '1,100.00',
        )
        ..item(320, 'FREE CALENDAR', quantity: '1', total: '0.00')
        ..labelled('TOTAL DUE', '3,250.00', y: 400);
      final result = parse(
        builder.build(splitColumns: true, shuffleSeed: 3, skewDegrees: 3),
      );
      expect(result.supplierName.value, 'MEGA SARDINES DISTRIBUTOR');
      expect(result.receiptNumber.value, 'CI-88123');
      expect(result.receiptDate.value, '2026-12-15');
      expect(result.lines, hasLength(3));
      expect(result.lines[0].quantity.value, 100);
      expect(result.lines[0].unitPriceCentavos.value, 2150);
      expect(result.lines[1].lineTotalCentavos.value, 110000);
      expect(result.lines[2].reasons, contains(ReviewReason.zeroPrice));
      expect(result.totalCentavos.value, 325000);
      expect(result.reasons, isEmpty);
    });

    test('hardware supplier that adds VAT on top', () {
      final ocr =
          (OcrFixtureBuilder()
                ..left('BUILDRITE HARDWARE', y: 20)
                ..left('SI No: 7781', y: 60)
                ..left('Date 12/01/2026', y: 100)
                ..item(
                  160,
                  'NAILS CWN 2"',
                  quantity: '10',
                  unitPrice: '65.00',
                  total: '650.00',
                )
                ..item(
                  200,
                  'GI WIRE #16',
                  quantity: '5',
                  unitPrice: '70.00',
                  total: '350.00',
                )
                ..labelled('SUBTOTAL', '1,000.00', y: 260)
                ..labelled('VAT 12%', '120.00', y: 300)
                ..labelled('TOTAL', '1,120.00', y: 340))
              .build();
      final result = parse(ocr);
      expect(result.lines, hasLength(2));
      expect(result.receiptDate.reasons, {ReviewReason.ambiguousDate});
      expect(result.exclusiveVatCentavos, 12000);
      expect(result.reasons, {
        ReviewReason.vatAddedOnTop,
        ReviewReason.ambiguousDate,
      });
    });
  });
}
