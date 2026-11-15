import 'package:sqflite/sqflite.dart';

import '../domain/snapshot.dart';

class SnapshotRepository {
  SnapshotRepository(this._db);

  final Database _db;

  Future<List<Snapshot>> getAll() async {
    final rows = await _db.query('snapshots', orderBy: 'date ASC');
    return rows.map(Snapshot.fromMap).toList();
  }

  /// Recomputes the totals from the entries table and writes (or overwrites)
  /// today's one-row-per-day snapshot. Pass [executor] to take part in a caller's
  /// transaction.
  Future<Snapshot> refreshForToday([DatabaseExecutor? executor]) async {
    final db = executor ?? _db;
    final rows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'asset' THEN current_value END), 0) AS total_assets,
        COALESCE(SUM(CASE WHEN type = 'liability' THEN current_value END), 0) AS total_liabilities
      FROM entries
    ''');
    final row = rows.single;
    final snapshot = Snapshot.fromTotals(
      date: DateTime.now(),
      totalAssets: (row['total_assets']! as num).toDouble(),
      totalLiabilities: (row['total_liabilities']! as num).toDouble(),
    );
    await db.insert(
      'snapshots',
      snapshot.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return snapshot;
  }
}
