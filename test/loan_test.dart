import 'package:finhealth/domain/loan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('EMI for 10,00,000 at 9% over 240 months is 8,997.26', () {
    final emi = emiForMonths(
      principal: 1000000,
      annualRatePercent: 9,
      months: 240,
    );
    expect(emi, isNotNull);
    expect(emi!, closeTo(8997.26, 0.01));
  });

  test('the reverse payoff from EMI gives back 240 months', () {
    final payoff = payoffFromEmi(
      principal: 1000000,
      annualRatePercent: 9,
      emi: 8997.26,
      today: DateTime(2026, 1, 1),
    );
    expect(payoff, isNotNull);
    expect(payoff!.monthsLeft!, closeTo(240, 0.1));
    expect(payoff.payoffDate, DateTime(2046, 1, 1));
  });

  test('zero-interest loan uses principal / EMI', () {
    final payoff = payoffFromEmi(
      principal: 120000,
      annualRatePercent: 0,
      emi: 10000,
      today: DateTime(2026, 1, 1),
    );
    expect(payoff!.monthsLeft, 12);
    expect(payoff.totalInterest, 0);
  });

  test('EMI below monthly interest shows a warning and no date', () {
    final payoff = payoffFromEmi(
      principal: 1000000,
      annualRatePercent: 9,
      emi: 5000,
      today: DateTime(2026, 1, 1),
    );
    expect(payoff, isNotNull);
    expect(payoff!.warning, isNotNull);
    expect(payoff.payoffDate, isNull);
    expect(payoff.monthsLeft, isNull);
  });

  test('months left calculates the EMI and payoff date', () {
    final payoff = payoffFromMonths(
      principal: 120000,
      annualRatePercent: 0,
      months: 12,
      today: DateTime(2026, 1, 1),
    );
    expect(payoff!.emi, closeTo(10000, 0.01));
    expect(payoff.payoffDate, DateTime(2027, 1, 1));
  });
}
