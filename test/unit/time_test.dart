import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/time/manila_time.dart';

void main() {
  test('Manila day boundary is UTC 16:00 the previous day', () {
    // 2026-12-19 15:59 UTC = 23:59 Manila on Dec 19
    final before = DateTime.utc(2026, 12, 19, 15, 59);
    // 16:00 UTC = 00:00 Manila on Dec 20
    final after = DateTime.utc(2026, 12, 19, 16, 0);
    expect(startOfManilaDay(before), DateTime.utc(2026, 12, 18, 16));
    expect(startOfNextManilaDay(before), DateTime.utc(2026, 12, 19, 16));
    expect(startOfManilaDay(after), DateTime.utc(2026, 12, 19, 16));
    expect(startOfNextManilaDay(after), DateTime.utc(2026, 12, 20, 16));
  });

  test('week starts Monday in Manila', () {
    // 2026-12-20 is a Sunday in Manila (Dec 19 16:00 UTC+)
    final sunday = DateTime.utc(2026, 12, 20, 4, 0);
    expect(startOfManilaWeek(sunday), DateTime.utc(2026, 12, 13, 16));
    expect(startOfNextManilaWeek(sunday), DateTime.utc(2026, 12, 20, 16));
  });

  test('month boundaries convert through Manila', () {
    // 2026-12-31 16:00 UTC = 2027-01-01 00:00 Manila
    final newYearManila = DateTime.utc(2026, 12, 31, 16, 0);
    expect(startOfManilaMonth(newYearManila), DateTime.utc(2026, 12, 31, 16));
    expect(
      startOfNextManilaMonth(newYearManila),
      DateTime.utc(2027, 1, 31, 16),
    );
    // Just before midnight Dec 31 Manila is Dec 30 16:00 UTC
    expect(
      startOfManilaMonth(DateTime.utc(2026, 12, 31, 15, 59)),
      DateTime.utc(2026, 11, 30, 16),
    );
  });

  test('formatManilaDate uses local date', () {
    expect(formatManilaDate(DateTime.utc(2026, 12, 19, 16, 30)), '2026-12-20');
  });
}
