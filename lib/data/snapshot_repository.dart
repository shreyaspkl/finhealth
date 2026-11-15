import 'package:sqflite/sqflite.dart';

import '../domain/snapshot.dart';

class SnapshotRepository {
  SnapshotRepository(this._db);

  final Database _db;

  Future<List<Snapshot>> getAll() async {
    final rows = await _db.query('snapshots', orderBy: 'date ASC');
    return rows.map(Snapshot.fromMap).toList();
  }

  /// Writes (or replaces) the one snapshot for [date]. The caller computes
  /// totals from effective values and passes them in, so this repository never
  /// needs to know about FD/RD/weight logic.
  Future<Snapshot> upsertTotals(
    DatabaseExecutor executor, {
    required DateTime date,
    required double totalAssets,
    required double totalLiabilities,
  }) async {
    final snapshot = Snapshot.fromTotals(
      date: date,
      totalAssets: totalAssets,
      totalLiabilities: totalLiabilities,
    );
    await executor.insert(
      'snapshots',
      snapshot.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return snapshot;
  }
}
