import 'package:sqflite/sqflite.dart';

import '../domain/metal_rate.dart';

class RatesRepository {
  RatesRepository(this._db);

  final Database _db;

  Future<List<MetalRate>> getAll([DatabaseExecutor? executor]) async {
    final db = executor ?? _db;
    final rows = await db.query('rates', orderBy: 'metal ASC');
    return rows.map(MetalRate.fromMap).toList();
  }

  Future<Map<String, double>> getRateMap([DatabaseExecutor? executor]) async {
    final rates = await getAll(executor);
    return {for (final rate in rates) rate.metal.id: rate.perGram};
  }

  Future<void> upsert(MetalRate rate, [DatabaseExecutor? executor]) async {
    final db = executor ?? _db;
    await db.insert(
      'rates',
      rate.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteAll([DatabaseExecutor? executor]) async {
    final db = executor ?? _db;
    await db.delete('rates');
  }
}
