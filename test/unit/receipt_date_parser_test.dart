import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_date_parser.dart';

final _today = DateTime(2026, 12, 21, 15, 30);

ParsedReceiptDate? find(String text) =>
    ReceiptDateParser.find(text, today: _today);

void main() {
  group('ReceiptDateParser numeric forms', () {
    test('MM/DD/YYYY with a day above 12 is unambiguous', () {
      final date = find('Date: 12/21/2026 10:32 AM')!;
      expect(date.isoDate, '2026-12-21');
      expect(date.ambiguous, isFalse);
      expect(date.future, isFalse);
    });

    test('DD.MM.YYYY with a day above 12 is read day-first', () {
      final date = find('21.12.2026')!;
      expect(date.isoDate, '2026-12-21');
      expect(date.ambiguous, isFalse);
    });

    test('YYYY-MM-DD', () {
      expect(find('2026-03-04')!.isoDate, '2026-03-04');
      expect(find('2026-03-04')!.ambiguous, isFalse);
      expect(find('2026/3/4')!.isoDate, '2026-03-04');
    });

    test('two-digit years are 20xx', () {
      expect(find('12-05-26')!.isoDate, '2026-12-05');
      expect(find('5-Jan-26')!.isoDate, '2026-01-05');
    });

    test('a date readable both ways is month-first and ambiguous', () {
      final date = find('03/04/2026')!;
      expect(date.isoDate, '2026-03-04');
      expect(date.ambiguous, isTrue);
    });

    test('equal day and month is not ambiguous', () {
      expect(find('04/04/2026')!.ambiguous, isFalse);
    });

    test('impossible dates are rejected', () {
      expect(find('02/30/2026'), isNull);
      expect(find('13/13/2026'), isNull);
      expect(find('2026-02-30'), isNull);
      expect(find('Feb 30, 2026'), isNull);
    });

    test('leap day is accepted only in leap years', () {
      expect(find('02/29/2028')!.isoDate, '2028-02-29');
      expect(find('02/29/2026'), isNull);
    });

    test('phone numbers, TINs and amounts are not dates', () {
      expect(find('TIN 123-456-789-000'), isNull);
      expect(find('Tel 0917-123-4567'), isNull);
      expect(find('TOTAL 1,250.00'), isNull);
      expect(find(''), isNull);
    });
  });

  group('ReceiptDateParser written months', () {
    test('Jan 5, 2026', () {
      final date = find('Jan 5, 2026')!;
      expect(date.isoDate, '2026-01-05');
      expect(date.ambiguous, isFalse);
    });

    test('05 JAN 2026', () {
      expect(find('DATE: 05 JAN 2026')!.isoDate, '2026-01-05');
    });

    test('January 5 2026', () {
      expect(find('January 5 2026')!.isoDate, '2026-01-05');
    });

    test('5-Jan-26 and Sept. 30, 2026', () {
      expect(find('5-Jan-26')!.isoDate, '2026-01-05');
      expect(find('Sept. 30, 2026')!.isoDate, '2026-09-30');
    });

    test('words that start like months are not months', () {
      expect(find('MARKET 12 2026'), isNull);
      expect(find('JUNK 5 2026'), isNull);
    });
  });

  group('future dates', () {
    test('after today is flagged; today is not', () {
      expect(find('12/22/2026')!.future, isTrue);
      expect(find('12/21/2026')!.future, isFalse);
      expect(find('Jan 2, 2027')!.future, isTrue);
    });
  });
}
