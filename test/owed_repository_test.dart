import 'package:finhealth/core/dates.dart';
import 'package:finhealth/data/database.dart';
import 'package:finhealth/data/owed_repository.dart';
import 'package:finhealth/domain/owed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Owed makeOwed({
  String id = 'owed-1',
  OwedDirection direction = OwedDirection.receivable,
  String party = 'Ravi',
  String? note,
  double amount = 10000,
  double paid = 0,
  OwedStatus status = OwedStatus.open,
  DateTime? createdAt,
  DateTime? dueDate,
  DateTime? settledAt,
}) {
  return Owed(
    id: id,
    direction: direction,
    party: party,
    note: note,
    amount: amount,
    paidAmount: paid,
    status: status,
    createdAt: createdAt ?? DateTime(2026, 1, 1, 10),
    dueDate: dueDate,
    settledAt: settledAt,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late OwedRepository repo;

  setUp(() async {
    db = await openFinHealthDatabase(path: inMemoryDatabasePath);
    repo = OwedRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('creates, reads, updates and deletes records', () async {
    await repo.create(makeOwed(note: 'Weekend trip'));
    final loaded = (await repo.getAll()).single;
    expect(loaded.party, 'Ravi');
    expect(loaded.note, 'Weekend trip');
    expect(loaded.balance, 10000);
    expect(loaded.isSettled, isFalse);

    await repo.update(
      loaded.copyWith(paidAmount: 4000, note: 'Weekend trip, hotel'),
    );
    final updated = (await repo.getAll()).single;
    expect(updated.balance, 6000);
    expect(updated.note, 'Weekend trip, hotel');
    expect(updated.status, OwedStatus.open);

    await repo.delete(updated.id);
    expect(await repo.getAll(), isEmpty);
  });

  test('restore preserves the id after an undo', () async {
    final item = makeOwed(id: 'keep-me');
    await repo.create(item);
    await repo.delete(item.id);
    await repo.restore(item);
    expect((await repo.getAll()).single.id, 'keep-me');
  });

  test('a settled record drops out of the open totals', () async {
    await repo.create(
      makeOwed(id: 'a', amount: 1000, paid: 1000, status: OwedStatus.settled),
    );
    await repo.create(
      makeOwed(id: 'b', direction: OwedDirection.payable, amount: 400),
    );
    await repo.create(makeOwed(id: 'c', amount: 500, paid: 200));

    final totals = OwedTotals.from(await repo.getAll());
    expect(totals.receivable, 300);
    expect(totals.payable, 400);
    expect(totals.net, -100);
    expect(totals.settled, 1);
  });

  test('groups open records by party for one direction', () async {
    await repo.create(makeOwed(id: 'a', party: 'Ravi', amount: 1000));
    await repo.create(makeOwed(id: 'b', party: 'Ravi', amount: 500));
    await repo.create(makeOwed(id: 'c', party: 'Sneha', amount: 2000));
    await repo.create(
      makeOwed(
        id: 'd',
        party: 'Ravi',
        amount: 3000,
        direction: OwedDirection.payable,
      ),
    );
    await repo.create(
      makeOwed(
        id: 'e',
        party: 'Old',
        amount: 1,
        paid: 1,
        status: OwedStatus.settled,
      ),
    );

    final groups = groupOwedByParty(
      await repo.getAll(),
      OwedDirection.receivable,
    );
    expect(groups.map((group) => group.party), ['Sneha', 'Ravi']);
    expect(groups.first.total, 2000);
    expect(groups.last.total, 1500);
    expect(groups.last.items, hasLength(2));
  });

  test('due dates report overdue and upcoming days', () {
    final today = DateTime(2026, 3, 10);
    final item = makeOwed(dueDate: DateTime(2026, 3, 22));
    expect(item.daysUntilDue(today), 12);
    expect(item.isOverdue(today), isFalse);

    final overdue = makeOwed(dueDate: DateTime(2026, 3, 1));
    expect(overdue.daysUntilDue(today), -9);
    expect(overdue.isOverdue(today), isTrue);

    final settled = makeOwed(
      dueDate: DateTime(2026, 3, 1),
      paid: 10000,
      status: OwedStatus.settled,
    );
    expect(settled.isOverdue(today), isFalse);
  });

  test('date-only due dates survive a database round trip', () async {
    await repo.create(makeOwed(dueDate: DateTime(2026, 4, 5, 18, 30)));
    final loaded = (await repo.getAll()).single;
    expect(dateKey(loaded.dueDate!), '2026-04-05');
  });
}
