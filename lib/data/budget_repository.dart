import 'package:sqflite/sqflite.dart';

import '../domain/budget.dart';

class BudgetRepository {
  BudgetRepository(this._db);

  final Database _db;

  Future<BudgetMonth?> getMonth(String month) async {
    final rows = await _db.query(
      'budget_months',
      where: 'month = ?',
      whereArgs: [month],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return BudgetMonth.fromMap(rows.single);
  }

  Future<List<BudgetItem>> getItems(String month) async {
    final rows = await _db.query(
      'budget_items',
      where: 'month = ?',
      whereArgs: [month],
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map(BudgetItem.fromMap).toList();
  }

  Future<List<BudgetMonth>> getAllMonths() async {
    final rows = await _db.query('budget_months', orderBy: 'month ASC');
    return rows.map(BudgetMonth.fromMap).toList();
  }

  Future<List<BudgetItem>> getAllItems() async {
    final rows = await _db.query(
      'budget_items',
      orderBy: 'month ASC, sort_order ASC, created_at ASC',
    );
    return rows.map(BudgetItem.fromMap).toList();
  }

  /// Inserts or updates the salary row for a month.
  Future<void> setSalary(String month, double salary) async {
    final now = DateTime.now();
    final existing = await getMonth(month);
    if (existing == null) {
      await _db.insert('budget_months', {
        'month': month,
        'salary': salary,
        'created_at': now.millisecondsSinceEpoch,
        'updated_at': now.millisecondsSinceEpoch,
      });
    } else {
      await _db.update(
        'budget_months',
        {'salary': salary, 'updated_at': now.millisecondsSinceEpoch},
        where: 'month = ?',
        whereArgs: [month],
      );
    }
  }

  Future<void> createItem(BudgetItem item) async {
    await _db.insert('budget_items', item.toMap());
  }

  Future<void> updateItem(BudgetItem item) async {
    await _db.update(
      'budget_items',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteItem(String id) async {
    await _db.delete('budget_items', where: 'id = ?', whereArgs: [id]);
  }

  /// Re-inserts after an undo. The id is preserved.
  Future<void> restoreItem(BudgetItem item) async {
    await _db.insert('budget_items', item.toMap());
  }

  /// Removes only this month's rows, leaving every other month untouched.
  Future<void> deleteMonth(String month) async {
    await _db.transaction((txn) async {
      await txn.delete('budget_items', where: 'month = ?', whereArgs: [month]);
      await txn.delete('budget_months', where: 'month = ?', whereArgs: [month]);
    });
  }

  Future<void> deleteAll() async {
    await _db.transaction((txn) async {
      await txn.delete('budget_items');
      await txn.delete('budget_months');
    });
  }
}
