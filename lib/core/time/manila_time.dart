/// Asia/Manila period helpers. INV-18: storage is UTC, periods are Manila local.
///
/// Asia/Manila is UTC+8 with no DST; the offset lives here so callers never
/// hard-code it.
const Duration manilaUtcOffset = Duration(hours: 8);

/// Converts a UTC instant to its Manila wall-clock representation (as a UTC
/// DateTime carrying local components).
DateTime toManilaWall(DateTime utc) => utc.toUtc().add(manilaUtcOffset);

/// Converts Manila wall-clock components back to a UTC instant.
DateTime fromManilaWall(
  int year,
  int month,
  int day, [
  int hour = 0,
  int minute = 0,
  int second = 0,
  int millisecond = 0,
]) {
  return DateTime.utc(
    year,
    month,
    day,
    hour,
    minute,
    second,
    millisecond,
  ).subtract(manilaUtcOffset);
}

DateTime startOfManilaDay(DateTime utc) {
  final wall = toManilaWall(utc);
  return fromManilaWall(wall.year, wall.month, wall.day);
}

DateTime startOfNextManilaDay(DateTime utc) {
  final wall = toManilaWall(utc);
  return fromManilaWall(wall.year, wall.month, wall.day + 1);
}

/// Manila week starts on Monday.
DateTime startOfManilaWeek(DateTime utc) {
  final dayStart = startOfManilaDay(utc);
  final wall = toManilaWall(dayStart);
  final weekday = wall.weekday; // 1 = Monday
  return dayStart.subtract(Duration(days: weekday - 1));
}

DateTime startOfNextManilaWeek(DateTime utc) =>
    startOfManilaWeek(utc).add(const Duration(days: 7));

DateTime startOfManilaMonth(DateTime utc) {
  final wall = toManilaWall(utc);
  return fromManilaWall(wall.year, wall.month, 1);
}

DateTime startOfNextManilaMonth(DateTime utc) {
  final wall = toManilaWall(utc);
  return fromManilaWall(wall.year, wall.month + 1, 1);
}

/// Formats a UTC instant as a Manila date/time string for display.
String formatManilaDate(DateTime utc) {
  final w = toManilaWall(utc);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${w.year}-${two(w.month)}-${two(w.day)}';
}

String formatManilaDateTime(DateTime utc) {
  final w = toManilaWall(utc);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${formatManilaDate(utc)} ${two(w.hour)}:${two(w.minute)}';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Dec 18" in Manila time, for compact tables (brand board statement).
String formatManilaShortDate(DateTime utc) {
  final w = toManilaWall(utc);
  return '${_months[w.month - 1]} ${w.day.toString().padLeft(2, '0')}';
}

/// "Dec 18, 2026" in Manila time, for ledger rows.
String formatManilaMediumDate(DateTime utc) {
  final w = toManilaWall(utc);
  return '${_months[w.month - 1]} ${w.day}, ${w.year}';
}
