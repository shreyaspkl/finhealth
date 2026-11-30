import 'package:sqflite/sqflite.dart';

import '../domain/entry.dart';
import '../domain/net_worth_summary.dart';
import 'rates_repository.dart';
import 'snapshot_repository.dart';

class EntryRepository {
  EntryRepository(this._db, this._snapshots, this._rates);

  final Database _db;
  final SnapshotRepository _snapshots;
  final RatesRepository _rates;

  Future<List<Entry>> getAll() async {
    final rows = await _db.query('entries', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(Entry.fromMap).toList();
  }

  Future<void> create(Entry entry) async {
    await _db.transaction((txn) async {
      await txn.insert('entries', entry.toMap());
      await _refreshSnapshot(txn);
    });
  }

  Future<void> update(Entry entry) async {
    final row = entry.copyWith(updatedAt: DateTime.now()).toMap();
    await _db.transaction((txn) async {
      await txn.update('entries', row, where: 'id = ?', whereArgs: [entry.id]);
      await _refreshSnapshot(txn);
    });
  }

  Future<void> delete(String id) async {
    await _db.transaction((txn) async {
      await txn.delete('entries', where: 'id = ?', whereArgs: [id]);
      await _refreshSnapshot(txn);
    });
  }

  /// Reinserts an entry after an undo. The id is preserved.
  Future<void> restore(Entry entry) async {
    await create(entry.copyWith(updatedAt: DateTime.now()));
  }

  /// Recomputes today's snapshot from effective values. Called on app start and
  /// after a metal-rate change, because weight/accrual values drift without an
  /// entry edit.
  Future<void> refreshTodaySnapshot() async {
    await _db.transaction(_refreshSnapshot);
  }

  Future<void> _refreshSnapshot(DatabaseExecutor txn) async {
    final rows = await txn.query('entries');
    final entries = rows.map(Entry.fromMap);
    final rates = await _rates.getRateMap(txn);
    final now = DateTime.now();
    final summary = NetWorthSummary.fromEntries(
      entries,
      rates: rates,
      today: now,
    );
    await _snapshots.upsertTotals(
      txn,
      date: now,
      totalAssets: summary.totalAssets,
      totalLiabilities: summary.totalLiabilities,
    );
  }

  /// Clears entries, snapshots, rates and settings together, used by Settings.
  Future<void> deleteAllData() async {
    await _db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('snapshots');
      await txn.delete('rates');
      await txn.delete('settings');
      await txn.delete('owed');
      await txn.delete('budget_items');
      await txn.delete('budget_months');
    });
  }
}
