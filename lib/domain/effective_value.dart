import '../core/categories.dart';
import 'entry.dart';
import 'fd_rd.dart';
import 'metal_rate.dart';

/// The value the user should see and the value used for totals, charts and
/// backups. Manual mode returns the cached `current_value`; weight mode uses
/// the metal rate; accrual mode uses FD/RD maths.
double effectiveValue(
  Entry entry,
  Map<String, double> rates, {
  DateTime? today,
}) {
  final valuation = today ?? DateTime.now();
  switch (entry.valueMode) {
    case ValueMode.manual:
      return entry.currentValue;

    case ValueMode.weight:
      final metal = _metalForCategory(entry.category);
      final grams = entry.quantityGrams;
      final rate = metal == null ? null : rates[metal.id];
      if (grams == null || grams <= 0 || rate == null || rate <= 0) {
        return entry.currentValue;
      }
      return grams * rate;

    case ValueMode.accrual:
      if (entry.category == Category.fixedDeposit) {
        final principal = entry.investedAmount ?? entry.currentValue;
        final start = entry.startDate;
        final rate = entry.interestRate;
        if (start == null || rate == null || rate < 0) {
          return entry.currentValue;
        }
        return fdValue(
          principal: principal,
          annualRatePercent: rate,
          start: start,
          valuation: valuation,
          maturity: entry.maturityDate,
        );
      }
      if (entry.category == Category.recurringDeposit) {
        final installment = entry.installmentAmount;
        final start = entry.startDate;
        final maturity = entry.maturityDate;
        final rate = entry.interestRate;
        if (installment == null ||
            start == null ||
            maturity == null ||
            rate == null ||
            rate < 0) {
          return entry.currentValue;
        }
        return rdValue(
          installment: installment,
          annualRatePercent: rate,
          start: start,
          maturity: maturity,
          valuation: valuation,
        );
      }
      return entry.currentValue;
  }
}

/// The invested amount used for gain/loss and returns. RD invested grows with
/// the number of instalments paid; every other mode uses the stored amount.
double? effectiveInvested(Entry entry, {DateTime? today}) {
  if (entry.valueMode == ValueMode.accrual &&
      entry.category == Category.recurringDeposit) {
    final installment = entry.installmentAmount;
    final start = entry.startDate;
    final maturity = entry.maturityDate;
    if (installment != null && start != null && maturity != null) {
      return rdInvested(
        installment: installment,
        start: start,
        maturity: maturity,
        valuation: today ?? DateTime.now(),
      );
    }
  }
  return entry.investedAmount;
}

double? effectiveGain(
  Entry entry,
  Map<String, double> rates, {
  DateTime? today,
}) {
  final invested = effectiveInvested(entry, today: today);
  if (invested == null) return null;
  return effectiveValue(entry, rates, today: today) - invested;
}

double? effectiveGainPercent(
  Entry entry,
  Map<String, double> rates, {
  DateTime? today,
}) {
  final invested = effectiveInvested(entry, today: today);
  if (invested == null || invested <= 0) return null;
  return (effectiveValue(entry, rates, today: today) - invested) / invested;
}

Metal? _metalForCategory(Category category) {
  return switch (category) {
    Category.gold => Metal.gold,
    Category.silver => Metal.silver,
    _ => null,
  };
}

