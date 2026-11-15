import '../core/dates.dart';
import 'snapshot.dart';

enum TrendRange {
  oneMonth('1M', 1),
  sixMonths('6M', 6),
  oneYear('1Y', 12),
  all('All', 0);

  const TrendRange(this.label, this.months);

  final String label;
  final int months;
}

class TrendPoint {
  const TrendPoint({required this.date, required this.netWorth});

  final DateTime date;
  final double netWorth;
}

/// Builds a step-function series. Starts at the range boundary using the last
/// snapshot before it (carried forward), includes snapshots inside the range,
/// and always appends today's live net worth.
List<TrendPoint> buildTrendSeries({
  required List<Snapshot> snapshots,
  required double currentNetWorth,
  required TrendRange range,
  required DateTime today,
}) {
  final end = dateOnly(today);
  final sorted = [...snapshots]..sort((a, b) => a.date.compareTo(b.date));

  DateTime start;
  if (range == TrendRange.all) {
    start = sorted.isEmpty ? end : dateOnly(sorted.first.date);
  } else {
    start = addMonthsClamped(end, -range.months);
  }

  final points = <TrendPoint>[];

  if (range != TrendRange.all) {
    Snapshot? carried;
    for (final snapshot in sorted) {
      if (dateOnly(snapshot.date).isAfter(start)) break;
      carried = snapshot;
    }
    if (carried != null) {
      points.add(TrendPoint(date: start, netWorth: carried.netWorth));
    }
  }

  for (final snapshot in sorted) {
    final date = dateOnly(snapshot.date);
    if (date.isBefore(start) || date.isAfter(end)) continue;
    if (date == end) continue; // today's live value replaces the stored row
    if (points.isNotEmpty && points.last.date == date) continue;
    points.add(TrendPoint(date: date, netWorth: snapshot.netWorth));
  }

  if (points.isEmpty || points.last.date != end) {
    points.add(TrendPoint(date: end, netWorth: currentNetWorth));
  } else {
    points[points.length - 1] = TrendPoint(
      date: end,
      netWorth: currentNetWorth,
    );
  }

  return points;
}

class MonthChange {
  const MonthChange({
    required this.referenceDate,
    required this.referenceNetWorth,
    required this.delta,
    required this.percent,
  });

  final DateTime referenceDate;
  final double referenceNetWorth;
  final double delta;
  final double? percent;
}

/// Net worth change against the same day one month back, using the last
/// snapshot on or before that reference date. Returns null without history.
MonthChange? monthChange({
  required List<Snapshot> snapshots,
  required double currentNetWorth,
  required DateTime today,
}) {
  final referenceDate = addMonthsClamped(dateOnly(today), -1);
  Snapshot? reference;
  for (final snapshot in snapshots) {
    if (dateOnly(snapshot.date).isAfter(referenceDate)) break;
    reference = snapshot;
  }
  if (reference == null) return null;
  final delta = currentNetWorth - reference.netWorth;
  return MonthChange(
    referenceDate: referenceDate,
    referenceNetWorth: reference.netWorth,
    delta: delta,
    percent: reference.netWorth > 0 ? delta / reference.netWorth : null,
  );
}
