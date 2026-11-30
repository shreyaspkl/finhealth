import 'package:finhealth/data/budget_repository.dart';
import 'package:finhealth/data/database.dart';
import 'package:finhealth/domain/budget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

BudgetItem makeItem({
  String id = 'item-1',
  String month = '2026-11',
  BudgetKind kind = BudgetKind.spent,
  String label = 'Groceries',
  double amount = 1000,
  int sortOrder = 0,
  DateTime? createdAt,
}) {
  return BudgetItem(
    id: id,
    month: month,
    kind: kind,
    label: label,
    amount: amount,
    createdAt: createdAt ?? DateTime(2026, 11, 1, 10),
    sortOrder: sortOrder,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late BudgetRepository repo;

  setUp(() async {
    db = await openFinHealthDatabase(path: inMemoryDatabasePath);
    repo = BudgetRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('salary is inserted once and updated in place', () async {
    expect(await repo.getMonth('2026-11'), isNull);
    await repo.setSalary('2026-11', 85000);
    expect((await repo.getMonth('2026-11'))?.salary, 85000);

    await repo.setSalary('2026-11', 90000);
    final months = await repo.getAllMonths();
    expect(months, hasLength(1));
    expect(months.single.salary, 90000);
  });

  test('items support create, update, delete and undo', () async {
    await repo.createItem(makeItem());
    final loaded = (await repo.getItems('2026-11')).single;
    expect(loaded.label, 'Groceries');
    expect(loaded.kind, BudgetKind.spent);

    await repo.updateItem(
      loaded.copyWith(kind: BudgetKind.planned, amount: 1500),
    );
    final updated = (await repo.getItems('2026-11')).single;
    expect(updated.kind, BudgetKind.planned);
    expect(updated.amount, 1500);

    await repo.deleteItem(updated.id);
    expect(await repo.getItems('2026-11'), isEmpty);

    await repo.restoreItem(updated);
    expect((await repo.getItems('2026-11')).single.id, 'item-1');
  });

  test('items are ordered by sort order, then creation time', () async {
    await repo.createItem(
      makeItem(
        id: 'b',
        label: 'Second',
        sortOrder: 1,
        createdAt: DateTime(2026, 11, 2),
      ),
    );
    await repo.createItem(
      makeItem(
        id: 'a',
        label: 'First',
        sortOrder: 0,
        createdAt: DateTime(2026, 11, 3),
      ),
    );
    await repo.createItem(
      makeItem(
        id: 'c',
        label: 'Third',
        sortOrder: 2,
        createdAt: DateTime(2026, 11, 1),
      ),
    );

    final items = await repo.getItems('2026-11');
    expect(items.map((item) => item.label), ['First', 'Second', 'Third']);
  });

  test('data totals split spent and planned and leave a remainder', () async {
    await repo.createItem(makeItem(id: '1', amount: 6200));
    await repo.createItem(
      makeItem(id: '2', kind: BudgetKind.planned, label: 'Rent', amount: 18000),
    );
    final month = BudgetMonth(
      month: '2026-11',
      salary: 85000,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );
    final data = BudgetData(
      month: month,
      items: await repo.getItems('2026-11'),
    );

    expect(data.spent, 6200);
    expect(data.planned, 18000);
    expect(data.left, 60800);
    expect(data.isOverCommitted, isFalse);
    expect(data.ofKind(BudgetKind.planned).single.label, 'Rent');
  });

  test('over-committed months go negative', () {
    final over = BudgetData(
      month: BudgetMonth(
        month: '2026-11',
        salary: 5000,
        createdAt: DateTime(2026, 11, 1),
        updatedAt: DateTime(2026, 11, 1),
      ),
      items: [
        makeItem(id: '1', amount: 4000),
        makeItem(id: '2', kind: BudgetKind.planned, amount: 3000),
      ],
    );
    expect(over.left, -2000);
    expect(over.isOverCommitted, isTrue);
  });

  test('deleting a month does not touch other months', () async {
    await repo.setSalary('2026-11', 85000);
    await repo.setSalary('2026-12', 90000);
    await repo.createItem(makeItem(id: 'nov', month: '2026-11'));
    await repo.createItem(makeItem(id: 'dec', month: '2026-12'));

    await repo.deleteMonth('2026-11');

    expect(await repo.getMonth('2026-11'), isNull);
    expect(await repo.getItems('2026-11'), isEmpty);
    expect((await repo.getMonth('2026-12'))?.salary, 90000);
    expect(await repo.getItems('2026-12'), hasLength(1));
  });

  test('month keys survive label and parse round trips', () {
    final key = budgetMonthKey(DateTime(2026, 3, 18));
    expect(key, '2026-03');
    expect(budgetMonthFromKey(key), DateTime(2026, 3));
    expect(budgetMonthLabel(DateTime(2026, 3)), 'Mar 2026');
  });
}
