import '../core/categories.dart';
import '../core/constants.dart';
import 'effective_value.dart';
import 'entry.dart';
import 'metal_rate.dart';

class AllocationRow {
  const AllocationRow({
    required this.group,
    required this.actualPercent,
    required this.targetPercent,
    required this.driftPp,
    required this.amountToMove,
  });

  final CategoryGroup group;
  final double actualPercent;
  final double targetPercent;

  /// Percentage points; positive means overweight.
  final double driftPp;

  /// Rupees to move out (positive) or in (negative).
  final double amountToMove;

  bool get isDrifting => driftPp.abs() >= allocationDriftWarning;
}

class AllocationComparison {
  const AllocationComparison({
    required this.investableTotal,
    required this.rows,
    required this.excludeRealAssets,
  });

  final double investableTotal;
  final List<AllocationRow> rows;
  final bool excludeRealAssets;
}

/// Returns null when no targets have been configured.
AllocationComparison? compareAllocation({
  required List<Entry> entries,
  required List<MetalRate> rates,
  required Map<String, double> targets,
  required bool excludeRealAssets,
  DateTime? today,
}) {
  if (targets.isEmpty) return null;
  final rateMap = {for (final rate in rates) rate.metal.id: rate.perGram};
  final totals = <CategoryGroup, double>{};
  var total = 0.0;

  for (final entry in entries) {
    if (!entry.isAsset) continue;
    if (excludeRealAssets && entry.category.group == CategoryGroup.realAssets) {
      continue;
    }
    final value = effectiveValue(entry, rateMap, today: today);
    if (value <= 0) continue;
    totals.update(
      entry.category.group,
      (current) => current + value,
      ifAbsent: () => value,
    );
    total += value;
  }

  final groups = <CategoryGroup>{};
  for (final key in targets.keys) {
    for (final group in CategoryGroup.values) {
      if (group.isAssetGroup && group.name == key) groups.add(group);
    }
  }
  groups.addAll(totals.keys);

  final rows = <AllocationRow>[];
  for (final group in groups) {
    final actual = total > 0 ? (totals[group] ?? 0) / total * 100 : 0.0;
    final target = targets[group.name] ?? 0.0;
    final drift = actual - target;
    rows.add(
      AllocationRow(
        group: group,
        actualPercent: actual,
        targetPercent: target,
        driftPp: drift,
        amountToMove: drift / 100 * total,
      ),
    );
  }
  rows.sort((a, b) => a.group.index.compareTo(b.group.index));

  return AllocationComparison(
    investableTotal: total,
    rows: rows,
    excludeRealAssets: excludeRealAssets,
  );
}

double targetsTotal(Map<String, double> targets) =>
    targets.values.fold(0.0, (sum, value) => sum + value);
