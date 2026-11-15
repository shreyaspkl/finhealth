import '../core/constants.dart';
import '../core/dates.dart';
import 'entry.dart';
import 'metal_rate.dart';

class StaleInfo {
  const StaleInfo({
    required this.lastUpdated,
    required this.daysSince,
    required this.isStale,
  });

  final DateTime? lastUpdated;
  final int? daysSince;
  final bool isStale;

  static const never = StaleInfo(
    lastUpdated: null,
    daysSince: null,
    isStale: false,
  );
}

MetalRate? metalRateFor(Entry entry, List<MetalRate> rates) {
  for (final rate in rates) {
    if ((entry.category.name == 'gold' && rate.metal == Metal.gold) ||
        (entry.category.name == 'silver' && rate.metal == Metal.silver)) {
      return rate;
    }
  }
  return null;
}

Map<String, double> rateMapOf(List<MetalRate> rates) {
  return {for (final rate in rates) rate.metal.id: rate.perGram};
}

StaleInfo staleInfoFor(Entry entry, List<MetalRate> rates, {DateTime? today}) {
  final now = dateOnly(today ?? DateTime.now());
  if (entry.valueMode == ValueMode.accrual) return StaleInfo.never;

  DateTime? lastUpdated;
  var missingRate = false;
  if (entry.valueMode == ValueMode.weight) {
    final rate = metalRateFor(entry, rates);
    lastUpdated = rate?.updatedAt;
    missingRate = rate == null;
  }
  lastUpdated ??= entry.valueUpdatedAt;
  final days = daysBetween(lastUpdated, now);
  return StaleInfo(
    lastUpdated: lastUpdated,
    daysSince: days,
    isStale: missingRate || days > staleAfterDays,
  );
}

int staleCount(
  Iterable<Entry> entries,
  List<MetalRate> rates, {
  DateTime? today,
}) {
  var count = 0;
  for (final entry in entries) {
    if (entry.isAsset && staleInfoFor(entry, rates, today: today).isStale) {
      count++;
    }
  }
  return count;
}
