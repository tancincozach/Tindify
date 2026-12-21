/// Finds and parses receipt dates in numeric and written-month forms.
library;

/// One date found in receipt text.
class ParsedReceiptDate {
  const ParsedReceiptDate({
    required this.isoDate,
    required this.rawText,
    this.ambiguous = false,
    this.future = false,
  });

  /// The calendar date as `YYYY-MM-DD`.
  final String isoDate;

  /// The matched text, for display and debugging.
  final String rawText;

  /// An all-numeric date whose day and month could be swapped (both ≤ 12 and
  /// different). It was read month-first; flag `ReviewReason.ambiguousDate`.
  final bool ambiguous;

  /// The date is after `today`; flag `ReviewReason.futureDate`.
  final bool future;

  @override
  String toString() =>
      'ParsedReceiptDate($isoDate, raw: $rawText, ambiguous: $ambiguous, '
      'future: $future)';
}

/// Receipt date parsing. Pure Dart.
abstract final class ReceiptDateParser {
  /// Earliest and latest years accepted. Two-digit years map to 20xx.
  static const int minYear = 2000;
  static const int maxYear = 2099;

  static const String _month =
      r'(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
      r'aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|'
      r'dec(?:ember)?)';

  /// 2026-01-05, 2026/1/5, 2026.01.05
  static final RegExp _yearFirst = RegExp(
    r'(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)',
  );

  /// 01/05/2026, 1-5-26, 05.01.2026
  static final RegExp _yearLast = RegExp(
    r'(?<![\d/.-])(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})(?![\d/.-]*\d)',
  );

  /// 5 Jan 2026, 05-JAN-26, 5 January, 2026
  static final RegExp _dayMonthYear = RegExp(
    '(?<![A-Za-z0-9])(\\d{1,2})(?:st|nd|rd|th)?[\\s.-]*$_month\\.?'
    r'[\s.,-]*(\d{4}|\d{2})(?!\d)',
    caseSensitive: false,
  );

  /// Jan 5, 2026, January 5 2026, Jan-05-26
  static final RegExp _monthDayYear = RegExp(
    '(?<![A-Za-z])$_month\\.?[\\s.-]*(\\d{1,2})(?:st|nd|rd|th)?'
    r'[\s.,-]+(\d{4}|\d{2})(?!\d)',
    caseSensitive: false,
  );

  /// Finds the first valid date in [text]. Written-month forms are tried
  /// first because they are never ambiguous. Returns null when [text] holds
  /// no valid date (an impossible date such as Feb 30 is rejected).
  ///
  /// [today] is compared as a calendar date only.
  static ParsedReceiptDate? find(String text, {required DateTime today}) {
    return _findWritten(text, today) ?? _findNumeric(text, today);
  }

  static ParsedReceiptDate? _findWritten(String text, DateTime today) {
    for (final match in _dayMonthYear.allMatches(text)) {
      final date = _build(
        year: _year(match.group(3)!),
        month: _monthNumber(match.group(2)!),
        day: int.parse(match.group(1)!),
        raw: match.group(0)!,
        today: today,
      );
      if (date != null) return date;
    }
    for (final match in _monthDayYear.allMatches(text)) {
      final date = _build(
        year: _year(match.group(3)!),
        month: _monthNumber(match.group(1)!),
        day: int.parse(match.group(2)!),
        raw: match.group(0)!,
        today: today,
      );
      if (date != null) return date;
    }
    return null;
  }

  static ParsedReceiptDate? _findNumeric(String text, DateTime today) {
    for (final match in _yearFirst.allMatches(text)) {
      final date = _build(
        year: int.parse(match.group(1)!),
        month: int.parse(match.group(2)!),
        day: int.parse(match.group(3)!),
        raw: match.group(0)!,
        today: today,
      );
      if (date != null) return date;
    }
    for (final match in _yearLast.allMatches(text)) {
      final date = _numericYearLast(match, today);
      if (date != null) return date;
    }
    return null;
  }

  /// Month-first unless only the day-first reading is possible. When both
  /// readings are valid and differ, the result is flagged ambiguous.
  static ParsedReceiptDate? _numericYearLast(Match match, DateTime today) {
    final first = int.parse(match.group(1)!);
    final second = int.parse(match.group(2)!);
    final year = _year(match.group(3)!);
    final raw = match.group(0)!;
    final monthFirst = _build(
      year: year,
      month: first,
      day: second,
      raw: raw,
      today: today,
    );
    final dayFirst = _build(
      year: year,
      month: second,
      day: first,
      raw: raw,
      today: today,
    );
    if (monthFirst != null && dayFirst != null && first != second) {
      return ParsedReceiptDate(
        isoDate: monthFirst.isoDate,
        rawText: raw,
        ambiguous: true,
        future: monthFirst.future,
      );
    }
    return monthFirst ?? dayFirst;
  }

  static ParsedReceiptDate? _build({
    required int year,
    required int month,
    required int day,
    required String raw,
    required DateTime today,
  }) {
    if (year < minYear || year > maxYear) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime.utc(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    final todayDate = DateTime.utc(today.year, today.month, today.day);
    return ParsedReceiptDate(
      isoDate: _iso(year, month, day),
      rawText: raw.trim(),
      future: date.isAfter(todayDate),
    );
  }

  static int _year(String digits) {
    final value = int.parse(digits);
    return digits.length == 2 ? 2000 + value : value;
  }

  static int _monthNumber(String name) {
    const prefixes = [
      'jan',
      'feb',
      'mar',
      'apr',
      'may',
      'jun',
      'jul',
      'aug',
      'sep',
      'oct',
      'nov',
      'dec',
    ];
    return prefixes.indexOf(name.substring(0, 3).toLowerCase()) + 1;
  }

  static String _iso(int year, int month, int day) =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}
