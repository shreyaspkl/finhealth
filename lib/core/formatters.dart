import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final NumberFormat _inrWhole = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '\u20B9',
  decimalDigits: 0,
);

final NumberFormat _inrPaise = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '\u20B9',
  decimalDigits: 2,
);

const List<String> _monthNames = [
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

/// Full Indian-grouped rupee amount, e.g. `₹12,45,300`. Amounts with paise show
/// two decimals; whole-rupee amounts stay clean.
String formatInr(num value) {
  final rounded = (value * 100).round() / 100;
  if (rounded.abs() < 0.005) return '\u20B90';
  final hasPaise = (rounded * 100).round() % 100 != 0;
  return (hasPaise ? _inrPaise : _inrWhole).format(rounded);
}

/// Signed amount for gain/loss labels, e.g. `+₹12,000` or `-₹4,000`.
String formatSignedInr(num value) {
  final prefix = value > 0 ? '+' : '';
  return '$prefix${formatInr(value)}';
}

/// Compact amount for small cards, e.g. `₹12.4 L`, `₹1.2 Cr`.
String formatInrCompact(num value) {
  final abs = value.abs();
  final sign = value < 0 ? '-' : '';
  if (abs >= 10000000) {
    return '$sign\u20B9${_trimFixed(abs / 10000000)} Cr';
  }
  if (abs >= 100000) {
    return '$sign\u20B9${_trimFixed(abs / 100000)} L';
  }
  return formatInr(value);
}

/// Shown instead of any amount when the user hides amounts.
const String hiddenAmountText = '\u20B9\u2022\u2022\u2022\u2022';

String displayInr(num value, {required bool hidden}) =>
    hidden ? hiddenAmountText : formatInr(value);

String displayInrCompact(num value, {required bool hidden}) =>
    hidden ? hiddenAmountText : formatInrCompact(value);

String displaySignedInr(num value, {required bool hidden}) =>
    hidden ? hiddenAmountText : formatSignedInr(value);

String _trimFixed(double value) {
  final fixed = value.toStringAsFixed(1);
  return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
}

/// Formats a fraction as a percentage, e.g. `4.8%`.
String formatPercent(double fraction) {
  return '${(fraction * 100).toStringAsFixed(1)}%';
}

/// Groups the integer part using the Indian convention: `1,23,45,678`.
String groupIndianDigits(String digits) {
  if (digits.isEmpty) return '';
  final negative = digits.startsWith('-');
  final body = negative ? digits.substring(1) : digits;
  final sign = negative ? '-' : '';
  if (body.length <= 3) return '$sign$body';

  final lastThree = body.substring(body.length - 3);
  var rest = body.substring(0, body.length - 3);
  final chunks = <String>[];
  while (rest.length > 2) {
    chunks.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) chunks.insert(0, rest);
  return '$sign${chunks.join(',')},$lastThree';
}

/// Pre-fills an amount field with Indian grouping and no trailing `.00`.
String formatAmountInput(double value) {
  if (value == 0) return '0';
  final negative = value < 0;
  var fixed = value.abs().toStringAsFixed(2);
  fixed = fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  final parts = fixed.split('.');
  final grouped = groupIndianDigits(parts.first);
  final sign = negative ? '-' : '';
  return parts.length > 1 ? '$sign$grouped.${parts[1]}' : '$sign$grouped';
}

/// Parses a user-entered rupee string, ignoring grouping commas.
double? parseAmount(String text) {
  final cleaned = text.replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  return double.tryParse(cleaned);
}

/// Short date for charts and subtitles, e.g. `12 Sep`.
String formatShortDate(DateTime date) {
  return '${date.day} ${_monthNames[date.month - 1]}';
}

/// Full date for dialogs, e.g. `12 Sep 2026`.
String formatFullDate(DateTime date) {
  return '${date.day} ${_monthNames[date.month - 1]} ${date.year}';
}

/// Short date with a two-digit year, e.g. `12 Sep 26`.
String formatShortDateWithYear(DateTime date) {
  final year = date.year.toString().substring(2);
  return '${date.day} ${_monthNames[date.month - 1]} $year';
}

/// Human relative age for the value-updated label.
String relativeUpdated(DateTime date, DateTime now) {
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(date.year, date.month, date.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return '1d ago';
  if (days < 30) return '${days}d ago';
  if (days < 365) return '${days ~/ 30} mo ago';
  return '${days ~/ 365} yr ago';
}

/// Three-letter month label for chart axes.
String monthLabel(DateTime date) => _monthNames[date.month - 1];

/// Formats the integer part of a typed amount live, keeping up to two decimals.
class IndianAmountInputFormatter extends TextInputFormatter {
  const IndianAmountInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.replaceAll(',', '').trim();
    if (raw.isEmpty) return const TextEditingValue();

    if (!RegExp(r'^\d*\.?\d{0,2}$').hasMatch(raw)) return oldValue;

    var integerPart = raw.split('.').first;
    final hasDecimalPoint = raw.contains('.');
    final decimalPart = hasDecimalPoint ? raw.split('.').last : '';

    integerPart = integerPart.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (integerPart.isEmpty) integerPart = '0';
    if (integerPart.length > 15) return oldValue;

    final grouped = groupIndianDigits(integerPart);
    final text = hasDecimalPoint ? '$grouped.$decimalPart' : grouped;

    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
