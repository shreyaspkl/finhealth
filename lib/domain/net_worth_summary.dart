import '../core/categories.dart';
import 'effective_value.dart';
import 'entry.dart';

class NetWorthSummary {
  const NetWorthSummary({
    required this.totalAssets,
    required this.totalLiabilities,
    required this.totalInvested,
    required this.investedCurrentValue,
  });

  const NetWorthSummary.empty()
    : totalAssets = 0,
      totalLiabilities = 0,
      totalInvested = 0,
      investedCurrentValue = 0;

  final double totalAssets;
  final double totalLiabilities;

  /// Sum of invested amounts across assets that have one.
  final double totalInvested;

  /// Current value of the same subset of assets.
  final double investedCurrentValue;

  double get netWorth => totalAssets - totalLiabilities;

  double? get gain =>
      totalInvested > 0 ? investedCurrentValue - totalInvested : null;

  double? get gainPercent => totalInvested > 0
      ? (investedCurrentValue - totalInvested) / totalInvested
      : null;

  factory NetWorthSummary.fromEntries(
    Iterable<Entry> entries, {
    Map<String, double> rates = const {},
    DateTime? today,
  }) {
    var assets = 0.0;
    var liabilities = 0.0;
    var invested = 0.0;
    var investedCurrent = 0.0;

    for (final entry in entries) {
      if (entry.isAsset) {
        assets += effectiveValue(entry, rates, today: today);
        final investedAmount = effectiveInvested(entry, today: today);
        if (investedAmount != null) {
          invested += investedAmount;
          investedCurrent += effectiveValue(entry, rates, today: today);
        }
      } else {
        liabilities += effectiveValue(entry, rates, today: today);
      }
    }

    return NetWorthSummary(
      totalAssets: assets,
      totalLiabilities: liabilities,
      totalInvested: invested,
      investedCurrentValue: investedCurrent,
    );
  }
}

class AllocationSlice {
  const AllocationSlice({
    required this.group,
    required this.amount,
    required this.share,
  });

  final CategoryGroup group;
  final double amount;

  /// Fraction of total assets, 0..1.
  final double share;
}

/// Asset allocation by category group, largest first. Empty when there are no
/// assets (or only zero-value assets). Values are effective values, so weight
/// and accrual entries are included correctly.
List<AllocationSlice> allocationByGroup(
  Iterable<Entry> entries, {
  Map<String, double> rates = const {},
  DateTime? today,
  bool excludeRealAssets = false,
}) {
  final totals = <CategoryGroup, double>{};
  var total = 0.0;

  for (final entry in entries) {
    if (!entry.isAsset) continue;
    if (excludeRealAssets && entry.category.group == CategoryGroup.realAssets) {
      continue;
    }
    final amount = effectiveValue(entry, rates, today: today);
    if (amount <= 0) continue;
    totals.update(
      entry.category.group,
      (value) => value + amount,
      ifAbsent: () => amount,
    );
    total += amount;
  }

  if (total <= 0) return const [];

  final slices =
      totals.entries
          .map(
            (entry) => AllocationSlice(
              group: entry.key,
              amount: entry.value,
              share: entry.value / total,
            ),
          )
          .toList()
        ..sort((a, b) {
          final byAmount = b.amount.compareTo(a.amount);
          return byAmount != 0
              ? byAmount
              : a.group.index.compareTo(b.group.index);
        });

  return slices;
}
