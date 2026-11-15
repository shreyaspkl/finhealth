import 'dart:math' as math;

import '../core/dates.dart';

/// Fixed deposit value using the standard Indian quarterly-compounding
/// convention. `t` is elapsed days / 365, capped at maturity.
double fdValue({
  required double principal,
  required double annualRatePercent,
  required DateTime start,
  required DateTime valuation,
  DateTime? maturity,
}) {
  if (principal <= 0) return 0;
  final end = maturity == null
      ? valuation
      : clampDate(valuation, start, maturity);
  if (!end.isAfter(start)) return principal;
  final years = daysBetween(start, end) / 365.0;
  final growth = math.pow(1 + annualRatePercent / 400, 4 * years);
  return principal * growth;
}

double fdMaturityValue({
  required double principal,
  required double annualRatePercent,
  required DateTime start,
  required DateTime maturity,
}) {
  return fdValue(
    principal: principal,
    annualRatePercent: annualRatePercent,
    start: start,
    valuation: maturity,
    maturity: maturity,
  );
}

/// Total months in an RD tenure. The maturity day can be earlier than the start
/// day because months have different lengths.
int rdTotalMonths({required DateTime start, required DateTime maturity}) {
  final months = monthsBetween(start, maturity);
  return math.max(0, months);
}

/// Number of monthly instalments deposited on or before [valuation].
/// The first instalment is deposited on [start]; the last is capped by tenure.
int rdInstallmentsPaid({
  required DateTime start,
  required DateTime maturity,
  required DateTime valuation,
}) {
  final total = rdTotalMonths(start: start, maturity: maturity);
  if (total == 0 || valuation.isBefore(dateOnly(start))) return 0;
  var paid = 0;
  for (var index = 0; index < total; index++) {
    final deposit = addMonthsClamped(start, index);
    if (deposit.isAfter(valuation)) break;
    paid++;
  }
  return paid;
}

/// RD value: every instalment compounds quarterly from its own deposit date.
/// The valuation is capped at maturity.
double rdValue({
  required double installment,
  required double annualRatePercent,
  required DateTime start,
  required DateTime maturity,
  required DateTime valuation,
}) {
  if (installment <= 0) return 0;
  final total = rdTotalMonths(start: start, maturity: maturity);
  if (total == 0) return 0;
  final end = clampDate(valuation, start, maturity);
  if (!end.isAfter(start) && !end.isAtSameMomentAs(start)) return 0;

  var value = 0.0;
  for (var index = 0; index < total; index++) {
    final deposit = addMonthsClamped(start, index);
    if (deposit.isAfter(end)) break;
    final years = daysBetween(deposit, end) / 365.0;
    value += installment * math.pow(1 + annualRatePercent / 400, 4 * years);
  }
  return value;
}

double rdMaturityValue({
  required double installment,
  required double annualRatePercent,
  required DateTime start,
  required DateTime maturity,
}) {
  return rdValue(
    installment: installment,
    annualRatePercent: annualRatePercent,
    start: start,
    maturity: maturity,
    valuation: maturity,
  );
}

double rdInvested({
  required double installment,
  required DateTime start,
  required DateTime maturity,
  required DateTime valuation,
}) {
  final paid = rdInstallmentsPaid(
    start: start,
    maturity: maturity,
    valuation: valuation,
  );
  return installment * paid;
}
