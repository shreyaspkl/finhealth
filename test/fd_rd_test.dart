import 'package:finhealth/domain/fd_rd.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FD', () {
    test('1,00,000 at 7% for one year is 1,07,185.90', () {
      final value = fdValue(
        principal: 100000,
        annualRatePercent: 7,
        start: DateTime(2025, 1, 1),
        valuation: DateTime(2026, 1, 1),
        maturity: DateTime(2026, 1, 1),
      );
      expect(value, closeTo(107185.90, 1));
    });

    test('value is capped at maturity', () {
      final atMaturity = fdMaturityValue(
        principal: 100000,
        annualRatePercent: 7,
        start: DateTime(2025, 1, 1),
        maturity: DateTime(2026, 1, 1),
      );
      final later = fdValue(
        principal: 100000,
        annualRatePercent: 7,
        start: DateTime(2025, 1, 1),
        valuation: DateTime(2028, 1, 1),
        maturity: DateTime(2026, 1, 1),
      );
      expect(later, closeTo(atMaturity, 0.01));
    });

    test('zero rate returns principal', () {
      expect(
        fdValue(
          principal: 50000,
          annualRatePercent: 0,
          start: DateTime(2025, 1, 1),
          valuation: DateTime(2026, 1, 1),
        ),
        closeTo(50000, 0.01),
      );
    });
  });

  group('RD', () {
    final start = DateTime(2025, 1, 15);
    final maturity = DateTime(2026, 1, 15);

    test('independent 5,000/month 7% 12-month vector is 62,320.04', () {
      final value = rdMaturityValue(
        installment: 5000,
        annualRatePercent: 7,
        start: start,
        maturity: maturity,
      );
      expect(value, closeTo(62320.04, 1));
    });

    test('mid-tenure value and instalments paid', () {
      final mid = DateTime(2025, 7, 15);
      expect(
        rdInstallmentsPaid(start: start, maturity: maturity, valuation: mid),
        7,
      );
      expect(
        rdValue(
          installment: 5000,
          annualRatePercent: 7,
          start: start,
          maturity: maturity,
          valuation: mid,
        ),
        closeTo(35611.21, 1),
      );
      expect(
        rdInvested(
          installment: 5000,
          start: start,
          maturity: maturity,
          valuation: mid,
        ),
        35000,
      );
    });

    test('instalments are bounded and value is never below deposits', () {
      expect(
        rdInstallmentsPaid(
          start: start,
          maturity: maturity,
          valuation: start.subtract(const Duration(days: 1)),
        ),
        0,
      );
      expect(
        rdInstallmentsPaid(
          start: start,
          maturity: maturity,
          valuation: DateTime(2027, 1, 15),
        ),
        12,
      );
      final maturityValue = rdMaturityValue(
        installment: 5000,
        annualRatePercent: 7,
        start: start,
        maturity: maturity,
      );
      expect(maturityValue, greaterThan(60000));
    });

    test('zero instalment returns zero', () {
      expect(
        rdValue(
          installment: 0,
          annualRatePercent: 7,
          start: start,
          maturity: maturity,
          valuation: maturity,
        ),
        0,
      );
    });
  });
}
