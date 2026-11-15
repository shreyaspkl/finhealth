import 'package:finhealth/domain/snapshot.dart';
import 'package:finhealth/domain/trend.dart';
import 'package:flutter_test/flutter_test.dart';

Snapshot snapshot(DateTime date, double netWorth) {
  return Snapshot.fromTotals(
    date: date,
    totalAssets: netWorth,
    totalLiabilities: 0,
  );
}

void main() {
  final today = DateTime(2026, 11, 15);
  final snapshots = [
    snapshot(DateTime(2026, 1, 15), 100000),
    snapshot(DateTime(2026, 5, 1), 120000),
    snapshot(DateTime(2026, 10, 15), 140000),
    snapshot(DateTime(2026, 11, 1), 145000),
  ];

  test('1M carries forward the last snapshot before the boundary', () {
    final points = buildTrendSeries(
      snapshots: snapshots,
      currentNetWorth: 150000,
      range: TrendRange.oneMonth,
      today: today,
    );
    expect(points.map((point) => point.date).toList(), [
      DateTime(2026, 10, 15),
      DateTime(2026, 11, 1),
      DateTime(2026, 11, 15),
    ]);
    expect(points.last.netWorth, 150000);
  });

  test('6M and 1Y carry forward and include sparse points', () {
    final sixMonths = buildTrendSeries(
      snapshots: snapshots,
      currentNetWorth: 150000,
      range: TrendRange.sixMonths,
      today: today,
    );
    expect(sixMonths.first.date, DateTime(2026, 5, 15));
    expect(sixMonths.first.netWorth, 120000);
    expect(sixMonths.last.netWorth, 150000);

    final year = buildTrendSeries(
      snapshots: snapshots,
      currentNetWorth: 150000,
      range: TrendRange.oneYear,
      today: today,
    );
    expect(year.first.date, DateTime(2026, 1, 15));
    expect(year.first.netWorth, 100000);
  });

  test('All starts at the first snapshot and appends today', () {
    final points = buildTrendSeries(
      snapshots: snapshots,
      currentNetWorth: 150000,
      range: TrendRange.all,
      today: today,
    );
    expect(points.first.date, DateTime(2026, 1, 15));
    expect(points.last.date, today);
    expect(points.last.netWorth, 150000);
  });

  test('empty history yields only today', () {
    final points = buildTrendSeries(
      snapshots: const [],
      currentNetWorth: 0,
      range: TrendRange.oneMonth,
      today: today,
    );
    expect(points, hasLength(1));
  });

  test(
    'month change uses the last snapshot on or before the reference date',
    () {
      final change = monthChange(
        snapshots: snapshots,
        currentNetWorth: 150000,
        today: today,
      );
      expect(change, isNotNull);
      expect(change!.referenceDate, DateTime(2026, 10, 15));
      expect(change.referenceNetWorth, 140000);
      expect(change.delta, 10000);
      expect(change.percent, closeTo(10000 / 140000, 0.0001));
    },
  );

  test('month change is null without history or a zero base', () {
    expect(
      monthChange(snapshots: const [], currentNetWorth: 100, today: today),
      isNull,
    );
    final zeroBase = monthChange(
      snapshots: [snapshot(DateTime(2026, 10, 1), 0)],
      currentNetWorth: 100,
      today: today,
    );
    expect(zeroBase!.percent, isNull);
  });
}
