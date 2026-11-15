import 'package:finhealth/core/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatInr', () {
    test('uses Indian digit grouping', () {
      expect(formatInr(1245300), '\u20B912,45,300');
      expect(formatInr(12345678), '\u20B91,23,45,678');
      expect(formatInr(999), '\u20B9999');
      expect(formatInr(100000), '\u20B91,00,000');
      expect(formatInr(0), '\u20B90');
    });

    test('keeps the sign in front of the symbol', () {
      expect(formatInr(-125000), '-\u20B91,25,000');
    });

    test('shows paise only when present', () {
      expect(formatInr(1234.5), '\u20B91,234.50');
      expect(formatInr(0.4), '\u20B90.40');
      expect(formatInr(1234.0), '\u20B91,234');
    });
  });

  group('formatInrCompact', () {
    test('uses lakh and crore above the thresholds', () {
      expect(formatInrCompact(1240000), '\u20B912.4 L');
      expect(formatInrCompact(12000000), '\u20B91.2 Cr');
      expect(formatInrCompact(100000), '\u20B91 L');
      expect(formatInrCompact(25000000), '\u20B92.5 Cr');
    });

    test('falls back to full grouping below a lakh', () {
      expect(formatInrCompact(99999), '\u20B999,999');
      expect(formatInrCompact(4500), '\u20B94,500');
    });
  });

  group('groupIndianDigits', () {
    test('groups digits and leaves short numbers alone', () {
      expect(groupIndianDigits('12345678'), '1,23,45,678');
      expect(groupIndianDigits('1234567'), '12,34,567');
      expect(groupIndianDigits('1234'), '1,234');
      expect(groupIndianDigits('123'), '123');
      expect(groupIndianDigits('100000'), '1,00,000');
    });
  });

  group('parseAmount', () {
    test('ignores grouping commas', () {
      expect(parseAmount('12,45,300'), 1245300);
      expect(parseAmount(' 45.50 '), 45.5);
    });

    test('returns null for empty or junk input', () {
      expect(parseAmount(''), isNull);
      expect(parseAmount('abc'), isNull);
    });
  });

  group('formatAmountInput', () {
    test('prefills with grouping and trims empty decimals', () {
      expect(formatAmountInput(240000), '2,40,000');
      expect(formatAmountInput(450000.5), '4,50,000.5');
      expect(formatAmountInput(1000.25), '1,000.25');
      expect(formatAmountInput(0), '0');
    });
  });

  group('IndianAmountInputFormatter', () {
    const formatter = IndianAmountInputFormatter();

    test('groups digits as they are typed', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '123456'),
        const TextEditingValue(text: '1234567'),
      );
      expect(result.text, '12,34,567');
    });

    test('keeps up to two decimal places', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '12,34,567'),
        const TextEditingValue(text: '1234567.89'),
      );
      expect(result.text, '12,34,567.89');
    });

    test('rejects letters and extra decimals', () {
      const previous = TextEditingValue(text: '1,234');
      expect(
        formatter
            .formatEditUpdate(previous, const TextEditingValue(text: '1,23a'))
            .text,
        '1,234',
      );
      expect(
        formatter
            .formatEditUpdate(
              previous,
              const TextEditingValue(text: '1,234.567'),
            )
            .text,
        '1,234',
      );
    });

    test('caps absurdly long input', () {
      const previous = TextEditingValue(text: '1,23,45,678');
      final result = formatter.formatEditUpdate(
        previous,
        const TextEditingValue(text: '1234567890123456'),
      );
      expect(result.text, previous.text);
    });
  });
}
