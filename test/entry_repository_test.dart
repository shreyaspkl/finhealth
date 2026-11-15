import 'dart:io';

import 'package:finhealth/core/categories.dart';
import 'package:finhealth/data/database.dart';
import 'package:finhealth/data/entry_repository.dart';
import 'package:finhealth/data/rates_repository.dart';
import 'package:finhealth/data/snapshot_repository.dart';
import 'package:finhealth/domain/entry.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_test/flutter_test.dart';

Entry makeEntry({
  String id = 'entry-1',
  Category category = Category.savingsAccount,
  double value = 1000,
  double? invested,
}) {
  final now = DateTime(2026, 1, 1, 10);
  return Entry(
    id: id,
    name: 'Test entry',
    category: category,
    currentValue: value,
    investedAmount: invested,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late EntryRepository entries;
  late SnapshotRepository snapshots;
  late RatesRepository rates;

  setUp(() async {
    db = await openFinHealthDatabase(path: inMemoryDatabasePath);
    snapshots = SnapshotRepository(db);
    rates = RatesRepository(db);
    entries = EntryRepository(db, snapshots, rates);
  });

  tearDown(() async {
    await db.close();
  });

  test('creates entries and writes a combined snapshot', () async {
    await entries.create(makeEntry(id: 'a', value: 1000));
    await entries.create(
      makeEntry(id: 'b', category: Category.homeLoan, value: 400),
    );

    expect(await entries.getAll(), hasLength(2));

    final all = await snapshots.getAll();
    expect(all, hasLength(1));
    expect(all.single.totalAssets, 1000);
    expect(all.single.totalLiabilities, 400);
    expect(all.single.netWorth, 600);
  });

  test('updates entry values and refreshes the same daily snapshot', () async {
    final entry = makeEntry();
    await entries.create(entry);

    await entries.update(entry.copyWith(currentValue: 1750));

    final stored = (await entries.getAll()).single;
    expect(stored.currentValue, 1750);

    final all = await snapshots.getAll();
    expect(all, hasLength(1));
    expect(all.single.netWorth, 1750);
  });

  test('deletes an entry and refreshes totals', () async {
    await entries.create(makeEntry(value: 5000));
    await entries.delete('entry-1');

    expect(await entries.getAll(), isEmpty);
    final all = await snapshots.getAll();
    expect(all.single.netWorth, 0);
  });

  test('restores an entry after undo with the same id', () async {
    final entry = makeEntry();
    await entries.create(entry);
    await entries.delete(entry.id);
    await entries.restore(entry);

    final restored = (await entries.getAll()).single;
    expect(restored.id, entry.id);
    expect(restored.currentValue, entry.currentValue);
  });

  test('clears entries and snapshots together', () async {
    await entries.create(makeEntry());
    await entries.deleteAllData();

    expect(await entries.getAll(), isEmpty);
    expect(await snapshots.getAll(), isEmpty);
  });

  test('data survives closing and reopening the database', () async {
    final directory = await Directory.systemTemp.createTemp('finhealth_db');
    final path = p.join(directory.path, 'finhealth.db');

    var fileDb = await openFinHealthDatabase(path: path);
    var fileSnapshots = SnapshotRepository(fileDb);
    var fileEntries = EntryRepository(
      fileDb,
      fileSnapshots,
      RatesRepository(fileDb),
    );
    await fileEntries.create(makeEntry(value: 240000));
    await fileDb.close();

    fileDb = await openFinHealthDatabase(path: path);
    fileSnapshots = SnapshotRepository(fileDb);
    fileEntries = EntryRepository(
      fileDb,
      fileSnapshots,
      RatesRepository(fileDb),
    );
    final reopened = await fileEntries.getAll();

    expect(reopened, hasLength(1));
    expect(reopened.single.currentValue, 240000);
    expect(await fileSnapshots.getAll(), hasLength(1));

    await fileDb.close();
    await directory.delete(recursive: true);
  });
}
