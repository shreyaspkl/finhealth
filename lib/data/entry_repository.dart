import 'package:sqflite/sqflite.dart';

import '../domain/entry.dart';
import 'snapshot_repository.dart';

class EntryRepository {
  EntryRepository(this._db, this._snapshots);

  final Database _db;
  final SnapshotRepository _snapshots;

  Future<List<Entry>> getAll() async {
    final rows = await _db.query('entries', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(Entry.fromMap).toList();
  }

  Future<void> create(Entry entry) async {
    await _db.transaction((txn) async {
      await txn.insert('entries', entry.toMap());
      await _snapshots.refreshForToday(txn);
    });
  }

  Future<void> update(Entry entry) async {
    final row = entry.copyWith(updatedAt: DateTime.now()).toMap();
    await _db.transaction((txn) async {
      await txn.update('entries', row, where: 'id = ?', whereArgs: [entry.id]);
      await _snapshots.refreshForToday(txn);
    });
  }

  Future<void> delete(String id) async {
    await _db.transaction((txn) async {
      await txn.delete('entries', where: 'id = ?', whereArgs: [id]);
      await _snapshots.refreshForToday(txn);
    });
  }

  /// Reinserts an entry after an undo. The id is preserved.
  Future<void> restore(Entry entry) async {
    await create(entry.copyWith(updatedAt: DateTime.now()));
  }

  /// Clears entries and the snapshot history together, used by Settings.
  Future<void> deleteAllData() async {
    await _db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('snapshots');
    });
  }
}
