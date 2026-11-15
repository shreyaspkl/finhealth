class Snapshot {
  const Snapshot({
    required this.date,
    required this.totalAssets,
    required this.totalLiabilities,
    required this.netWorth,
  });

  /// Local date at midnight; one row per day.
  final DateTime date;
  final double totalAssets;
  final double totalLiabilities;
  final double netWorth;

  factory Snapshot.fromTotals({
    required DateTime date,
    required double totalAssets,
    required double totalLiabilities,
  }) {
    return Snapshot(
      date: DateTime(date.year, date.month, date.day),
      totalAssets: totalAssets,
      totalLiabilities: totalLiabilities,
      netWorth: totalAssets - totalLiabilities,
    );
  }

  static String dateKey(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  Map<String, Object?> toMap() {
    return {
      'date': dateKey(date),
      'total_assets': totalAssets,
      'total_liabilities': totalLiabilities,
      'net_worth': netWorth,
    };
  }

  factory Snapshot.fromMap(Map<String, Object?> map) {
    return Snapshot(
      date: DateTime.parse(map['date']! as String),
      totalAssets: (map['total_assets']! as num).toDouble(),
      totalLiabilities: (map['total_liabilities']! as num).toDouble(),
      netWorth: (map['net_worth']! as num).toDouble(),
    );
  }
}
