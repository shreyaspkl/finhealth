import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/categories.dart';
import '../domain/entry.dart';
import '../domain/snapshot.dart';

/// Debug-only fixture that matches the screenshot brief. It replaces all
/// existing data. Never call this from a release build.
abstract final class SampleData {
  static const List<
    ({String name, Category category, double value, double? invested})
  >
  _seed = [
    (
      name: 'HDFC Savings',
      category: Category.savingsAccount,
      value: 240000,
      invested: null,
    ),
    (
      name: 'HDFC FD',
      category: Category.fixedDeposit,
      value: 500000,
      invested: 450000,
    ),
    (name: 'PPF — SBI', category: Category.ppf, value: 310000, invested: null),
    (
      name: 'Nifty 50 Index Fund',
      category: Category.mutualFunds,
      value: 680000,
      invested: 550000,
    ),
    (
      name: 'Zerodha Holdings',
      category: Category.stocks,
      value: 220000,
      invested: 250000,
    ),
    (
      name: 'Gold — 22K jewellery',
      category: Category.gold,
      value: 160000,
      invested: null,
    ),
    (
      name: 'CoinDCX portfolio',
      category: Category.crypto,
      value: 45000,
      invested: 30000,
    ),
    (
      name: 'Plot — Kanakapura',
      category: Category.plot,
      value: 1800000,
      invested: null,
    ),
    (
      name: 'Home loan — HDFC',
      category: Category.homeLoan,
      value: 1200000,
      invested: null,
    ),
    (
      name: 'HDFC credit card',
      category: Category.creditCard,
      value: 35000,
      invested: null,
    ),
  ];

  static Future<void> load(Database db) async {
    final now = DateTime.now();
    final entries = _buildEntries(now);
    final totalAssets = entries
        .where((entry) => entry.isAsset)
        .fold(0.0, (sum, entry) => sum + entry.currentValue);
    final totalLiabilities = entries
        .where((entry) => !entry.isAsset)
        .fold(0.0, (sum, entry) => sum + entry.currentValue);

    await db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('snapshots');
      for (final entry in entries) {
        await txn.insert('entries', entry.toMap());
      }
      for (final snapshot in _buildSnapshots(
        totalAssets: totalAssets,
        totalLiabilities: totalLiabilities,
        today: now,
      )) {
        await txn.insert('snapshots', snapshot.toMap());
      }
    });
  }

  static List<Entry> _buildEntries(DateTime now) {
    const uuid = Uuid();
    final createdAt = now.subtract(const Duration(days: 210));
    return [
      for (final seed in _seed)
        Entry(
          id: uuid.v4(),
          name: seed.name,
          category: seed.category,
          currentValue: seed.value,
          investedAmount: seed.invested,
          createdAt: createdAt,
          updatedAt: now,
        ),
    ];
  }

  /// Roughly six months of weekly points, trending up with a gentle wobble so
  /// the line chart looks like a real net-worth history.
  static List<Snapshot> _buildSnapshots({
    required double totalAssets,
    required double totalLiabilities,
    required DateTime today,
  }) {
    final snapshots = <Snapshot>[];
    final endOfDay = DateTime(today.year, today.month, today.day);

    for (var weeksAgo = 26; weeksAgo >= 1; weeksAgo--) {
      final progress = 1 - weeksAgo / 27;
      final factor =
          0.80 + (0.20 * progress) + (math.sin(weeksAgo * 0.8) * 0.006);
      final assets = _round2(totalAssets * factor);
      final liabilities = _round2(
        totalLiabilities * (1 + 0.03 * (1 - progress)),
      );
      snapshots.add(
        Snapshot.fromTotals(
          date: endOfDay.subtract(Duration(days: weeksAgo * 7)),
          totalAssets: assets,
          totalLiabilities: liabilities,
        ),
      );
    }

    snapshots.add(
      Snapshot.fromTotals(
        date: endOfDay,
        totalAssets: totalAssets,
        totalLiabilities: totalLiabilities,
      ),
    );
    return snapshots;
  }

  static double _round2(double value) => (value * 100).round() / 100;
}
