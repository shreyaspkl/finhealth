import 'dart:math' as math;

import '../core/dates.dart';

class LoanPayoff {
  const LoanPayoff({
    required this.emi,
    required this.monthsLeft,
    required this.totalInterest,
    required this.payoffDate,
    this.warning,
  });

  final double emi;
  final double? monthsLeft;
  final double? totalInterest;
  final DateTime? payoffDate;
  final String? warning;

  bool get isPayable => payoffDate != null && warning == null;
}

/// EMI from the outstanding principal, annual rate and months left.
double? emiForMonths({
  required double principal,
  required double annualRatePercent,
  required double months,
}) {
  if (principal <= 0 || months <= 0) return null;
  final monthlyRate = annualRatePercent / 1200;
  if (monthlyRate == 0) return principal / months;
  final growth = math.pow(1 + monthlyRate, months).toDouble();
  final denominator = growth - 1;
  if (denominator == 0) return null;
  return principal * monthlyRate * growth / denominator;
}

/// Payoff estimate from an existing EMI. If the EMI does not cover monthly
/// interest, returns a warning and no date.
LoanPayoff? payoffFromEmi({
  required double principal,
  required double annualRatePercent,
  required double emi,
  required DateTime today,
}) {
  if (principal <= 0 || emi <= 0) return null;
  final monthlyRate = annualRatePercent / 1200;

  double months;
  if (monthlyRate == 0) {
    months = principal / emi;
  } else {
    final interest = principal * monthlyRate;
    if (emi <= interest) {
      return LoanPayoff(
        emi: emi,
        monthsLeft: null,
        totalInterest: null,
        payoffDate: null,
        warning:
            'This EMI is not enough to cover the monthly interest, so the loan '
            'would never be repaid.',
      );
    }
    months = -math.log(1 - interest / emi) / math.log(1 + monthlyRate);
  }

  if (!months.isFinite || months <= 0) return null;
  final payoffDate = addMonthsClamped(dateOnly(today), months.ceil());
  return LoanPayoff(
    emi: emi,
    monthsLeft: months,
    totalInterest: emi * months - principal,
    payoffDate: payoffDate,
  );
}

/// Payoff estimate from a chosen tenure; calculates the EMI.
LoanPayoff? payoffFromMonths({
  required double principal,
  required double annualRatePercent,
  required double months,
  required DateTime today,
}) {
  final emi = emiForMonths(
    principal: principal,
    annualRatePercent: annualRatePercent,
    months: months,
  );
  if (emi == null) return null;
  return LoanPayoff(
    emi: emi,
    monthsLeft: months,
    totalInterest: emi * months - principal,
    payoffDate: addMonthsClamped(dateOnly(today), months.ceil()),
  );
}
