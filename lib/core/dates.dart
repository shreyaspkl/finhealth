import 'dart:math' as math;

/// Date-only helpers shared by the database, UI and calculation engine.
DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String dateKey(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}

DateTime? parseDateKey(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}

/// Adds calendar months, clamping the day to the target month's length.
DateTime addMonthsClamped(DateTime date, int months) {
  // DateTime normalizes out-of-range months, including negative values.
  final firstOfTarget = DateTime(date.year, date.month + months, 1);
  final lastDay = DateTime(firstOfTarget.year, firstOfTarget.month + 1, 0).day;
  return DateTime(
    firstOfTarget.year,
    firstOfTarget.month,
    math.min(date.day, lastDay),
  );
}

/// Whole months between two dates, measured on their day-of-month.
int monthsBetween(DateTime start, DateTime end) {
  if (end.isBefore(start)) return 0;
  var months = (end.year - start.year) * 12 + end.month - start.month;
  if (end.day < start.day) months -= 1;
  return math.max(0, months);
}

int daysBetween(DateTime start, DateTime end) =>
    dateOnly(end).difference(dateOnly(start)).inDays;

DateTime clampDate(DateTime value, DateTime min, DateTime max) {
  if (value.isBefore(min)) return min;
  if (value.isAfter(max)) return max;
  return value;
}
