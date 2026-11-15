import '../core/categories.dart';
import 'effective_value.dart';
import 'entry.dart';
import 'metal_rate.dart';
import 'net_worth_summary.dart';
import 'staleness.dart';

enum HealthBand {
  healthy('Healthy'),
  fair('Fair'),
  needsAttention('Needs attention');

  const HealthBand(this.label);

  final String label;
}

class HealthScore {
  const HealthScore({
    required this.score,
    required this.band,
    required this.emergencyMonths,
    required this.debtToAsset,
    required this.largestGroupShare,
    required this.tips,
  });

  final int score;
  final HealthBand band;
  final double? emergencyMonths;
  final double debtToAsset;
  final double? largestGroupShare;
  final List<String> tips;
}

HealthScore calculateHealthScore({
  required List<Entry> entries,
  required List<MetalRate> rates,
  required double? monthlyExpenses,
  required DateTime today,
}) {
  final rateMap = {for (final rate in rates) rate.metal.id: rate.perGram};
  var totalAssets = 0.0;
  var totalLiabilities = 0.0;
  var liquid = 0.0;
  var creditCard = 0.0;
  final countedLiquid = <String>{};

  for (final entry in entries) {
    final value = effectiveValue(entry, rateMap, today: today);
    if (entry.isAsset) {
      totalAssets += value;
      final isLiquid =
          entry.category == Category.savingsAccount ||
          entry.category == Category.cashInHand ||
          entry.purpose?.name == 'emergency';
      if (isLiquid && countedLiquid.add(entry.id)) liquid += value;
    } else {
      totalLiabilities += value;
      if (entry.category == Category.creditCard) creditCard += value;
    }
  }

  final debtToAsset = totalAssets > 0
      ? totalLiabilities / totalAssets
      : (totalLiabilities > 0 ? 1.0 : 0.0);
  final emergencyMonths = monthlyExpenses != null && monthlyExpenses > 0
      ? liquid / monthlyExpenses
      : null;

  final slices = allocationByGroup(
    entries,
    rates: rateMap,
    today: today,
    excludeRealAssets: true,
  );
  final investableTotal = slices.fold<double>(
    0,
    (sum, slice) => sum + slice.amount,
  );
  final largestShare = slices.isEmpty
      ? null
      : slices
            .map((slice) => slice.amount / investableTotal)
            .reduce((a, b) => a > b ? a : b);

  var weight = 0.0;
  var points = 0.0;

  if (emergencyMonths != null) {
    weight += 40;
    final factor = (emergencyMonths / 6).clamp(0.0, 1.0);
    points += 40 * factor;
  }

  weight += 30;
  final debtFactor = totalLiabilities == 0
      ? 1.0
      : ((0.60 - debtToAsset) / 0.40).clamp(0.0, 1.0);
  points += 30 * debtFactor;

  if (largestShare != null) {
    weight += 30;
    final diversification = ((0.90 - largestShare) / 0.40).clamp(0.0, 1.0);
    points += 30 * diversification;
  }

  final score = weight == 0 ? 0 : (points / weight * 100).round();
  final band = score >= 80
      ? HealthBand.healthy
      : score >= 60
      ? HealthBand.fair
      : HealthBand.needsAttention;

  final tips = <String>[];
  if (emergencyMonths != null && emergencyMonths < 3) {
    tips.add(
      'Build at least 3 months of emergency fund before locking money in '
      'long-term investments.',
    );
  }
  if (creditCard > 0) {
    tips.add(
      'Pay off the credit card balance first — it is the most '
      'expensive debt for most households.',
    );
  }
  if (debtToAsset > 0.40) {
    tips.add(
      'Debt is a high share of your assets. Prioritise repayment over '
      'new investments.',
    );
  }
  if (largestShare != null && largestShare > 0.60) {
    final largest = slices.reduce((a, b) => a.amount >= b.amount ? a : b);
    tips.add(
      '${largest.group.shortLabel} is over 60% of your investments. Consider '
      'diversifying.',
    );
  }
  final outdated = staleCount(entries, rates, today: today);
  if (outdated > 0) {
    tips.add(
      '$outdated ${outdated == 1 ? 'value has' : 'values have'} not been '
      'updated in 30+ days.',
    );
  }

  return HealthScore(
    score: score,
    band: band,
    emergencyMonths: emergencyMonths,
    debtToAsset: debtToAsset,
    largestGroupShare: largestShare,
    tips: tips.take(3).toList(),
  );
}
