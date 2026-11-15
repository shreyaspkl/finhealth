import 'dart:math' as math;

import '../core/constants.dart';
import '../core/dates.dart';
import 'effective_value.dart';
import 'entry.dart';
import 'metal_rate.dart';

class CashFlow {
  const CashFlow({required this.date, required this.amount});

  final DateTime date;

  /// Negative for an outflow, positive for an inflow.
  final double amount;
}

/// CAGR for a lump sum. Returns null below [minDays] (365) so the UI never
/// annualises a short holding.
double? cagr({
  required double invested,
  required double current,
  required DateTime start,
  required DateTime end,
  int minDays = minAnnualiseDays,
}) {
  final days = daysBetween(start, end);
  if (days < minDays || invested <= 0 || current <= 0) return null;
  return (math.pow(current / invested, 365 / days) - 1).toDouble();
}

/// XIRR in decimal form. Outflows negative, inflows positive. Bisection on a
/// safe bracket followed by Newton polish. Returns null without a sign change.
double? xirr(List<CashFlow> flows) {
  if (flows.length < 2) return null;
  final sorted = [...flows]..sort((a, b) => a.date.compareTo(b.date));
  final hasNegative = sorted.any((flow) => flow.amount < 0);
  final hasPositive = sorted.any((flow) => flow.amount > 0);
  if (!hasNegative || !hasPositive) return null;

  final firstDate = dateOnly(sorted.first.date);
  double npv(double rate) {
    var sum = 0.0;
    for (final flow in sorted) {
      final years = daysBetween(firstDate, flow.date) / 365.0;
      sum += flow.amount / math.pow(1 + rate, years);
    }
    return sum;
  }

  var low = -0.99;
  var high = 10.0;
  var lowValue = npv(low);
  var highValue = npv(high);
  if (!lowValue.isFinite || !highValue.isFinite) return null;
  if (lowValue * highValue > 0) return null;

  var mid = 0.0;
  for (var i = 0; i < 200; i++) {
    mid = (low + high) / 2;
    final value = npv(mid);
    if (!value.isFinite) return null;
    if (value.abs() < 1e-10) break;
    if (lowValue * value <= 0) {
      high = mid;
      highValue = value;
    } else {
      low = mid;
      lowValue = value;
    }
  }

  var polished = mid;
  for (var i = 0; i < 4; i++) {
    final value = npv(polished);
    final derivative = _npvDerivative(sorted, firstDate, polished);
    if (!derivative.isFinite || derivative == 0) break;
    final next = polished - value / derivative;
    if (!next.isFinite || next <= -0.999 || next >= 10) break;
    polished = next;
  }
  return npv(polished).abs() <= npv(mid).abs() ? polished : mid;
}

double _npvDerivative(List<CashFlow> flows, DateTime firstDate, double rate) {
  var sum = 0.0;
  for (final flow in flows) {
    final years = daysBetween(firstDate, flow.date) / 365.0;
    sum += -years * flow.amount / math.pow(1 + rate, years + 1);
  }
  return sum;
}

class PortfolioXirrResult {
  const PortfolioXirrResult({
    required this.rate,
    required this.used,
    required this.total,
    required this.tooShort,
  });

  final double? rate;
  final int used;
  final int total;
  final bool tooShort;
}

/// Portfolio XIRR using one lump-sum outflow per eligible holding and its
/// effective value today as the terminal inflow.
PortfolioXirrResult portfolioXirr({
  required List<Entry> entries,
  required List<MetalRate> rates,
  required DateTime today,
}) {
  final rateMap = {for (final rate in rates) rate.metal.id: rate.perGram};
  final eligible = entries
      .where(
        (entry) =>
            entry.isAsset &&
            entry.investedAmount != null &&
            entry.startDate != null,
      )
      .toList();
  final total = entries
      .where((entry) => entry.isAsset && entry.investedAmount != null)
      .length;

  final flows = <CashFlow>[];
  DateTime? firstDate;
  for (final entry in eligible) {
    final invested = entry.investedAmount!;
    final start = dateOnly(entry.startDate!);
    if (invested <= 0 || start.isAfter(today)) continue;
    final value = effectiveValue(entry, rateMap, today: today);
    if (!value.isFinite || value <= 0) continue;
    flows.add(CashFlow(date: start, amount: -invested));
    flows.add(CashFlow(date: dateOnly(today), amount: value));
    if (firstDate == null || start.isBefore(firstDate)) firstDate = start;
  }

  if (flows.isEmpty || firstDate == null) {
    return PortfolioXirrResult(
      rate: null,
      used: 0,
      total: total,
      tooShort: false,
    );
  }
  if (daysBetween(firstDate, today) < minAnnualiseDays) {
    return PortfolioXirrResult(
      rate: null,
      used: flows.length ~/ 2,
      total: total,
      tooShort: true,
    );
  }
  return PortfolioXirrResult(
    rate: xirr(flows),
    used: flows.length ~/ 2,
    total: total,
    tooShort: false,
  );
}
