import 'package:sqflite/sqflite.dart';

import '../domain/owed.dart';

class OwedRepository {
  OwedRepository(this._db);

  final Database _db;

  Future<List<Owed>> getAll() async {
    final rows = await _db.query('owed', orderBy: 'created_at DESC');
    return rows.map(Owed.fromMap).toList();
  }

  Future<void> create(Owed item) async {
    await _db.insert('owed', item.toMap());
  }

  Future<void> update(Owed item) async {
    await _db.update(
      'owed',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> delete(String id) async {
    await _db.delete('owed', where: 'id = ?', whereArgs: [id]);
  }

  /// Re-inserts after an undo. The id is preserved.
  Future<void> restore(Owed item) async {
    await _db.insert('owed', item.toMap());
  }

  Future<void> deleteAll() async {
    await _db.delete('owed');
  }
}
