import 'dart:convert';

import 'package:finhealth/core/categories.dart';
import 'package:finhealth/data/backup_service.dart';
import 'package:finhealth/data/database.dart';
import 'package:finhealth/data/entry_repository.dart';
import 'package:finhealth/data/rates_repository.dart';
import 'package:finhealth/data/settings_repository.dart';
import 'package:finhealth/data/snapshot_repository.dart';
import 'package:finhealth/domain/entry.dart';
import 'package:finhealth/domain/metal_rate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Entry entry() {
  final now = DateTime(2026, 1, 1, 10);
  return Entry(
    id: 'entry-1',
    name: 'HDFC FD',
    category: Category.fixedDeposit,
    currentValue: 107185.90,
    investedAmount: 100000,
    valueMode: ValueMode.accrual,
    valueUpdatedAt: now,
    startDate: DateTime(2025, 1, 1),
    maturityDate: DateTime(2026, 1, 1),
    interestRate: 7,
    remind: true,
    owner: null,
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
  late SettingsRepository settings;
  late BackupService service;

  setUp(() async {
    db = await openFinHealthDatabase(path: inMemoryDatabasePath);
    entries = EntryRepository(db, SnapshotRepository(db), RatesRepository(db));
    snapshots = SnapshotRepository(db);
    rates = RatesRepository(db);
    settings = SettingsRepository(db);
    service = BackupService(db, entries, snapshots, rates, settings);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'export → wipe → restore round-trips entries, history, rates and settings',
    () async {
      await entries.create(entry());
      await rates.upsert(
        MetalRate(
          metal: Metal.gold,
          perGram: 7250,
          updatedAt: DateTime(2026, 1, 2),
        ),
      );
      await settings.set('amounts_hidden', true);
      await settings.set('monthly_expenses', 50000);
      await settings.set('allocation_targets', {'marketLinked': 60});

      final json = await service.exportJson(appVersion: '1.1.0');
      final parsed = service.parse(json);
      expect(parsed.entryCount, 1);
      expect(parsed.snapshotCount, 1);
      expect(parsed.rates, hasLength(1));

      final original = (await entries.getAll()).single;
      await entries.deleteAllData();
      expect(await entries.getAll(), isEmpty);

      await service.restore(parsed);

      final restored = (await entries.getAll()).single;
      expect(restored.id, original.id);
      expect(restored.name, original.name);
      expect(restored.currentValue, original.currentValue);
      expect(restored.valueMode, ValueMode.accrual);
      expect(restored.startDate, original.startDate);
      expect(restored.maturityDate, original.maturityDate);
      expect(restored.interestRate, 7);
      expect(restored.remind, isTrue);

      expect(await snapshots.getAll(), hasLength(1));
      final restoredRates = await rates.getAll();
      expect(restoredRates.single.perGram, 7250);
      final restoredSettings = await settings.getAll();
      expect(restoredSettings['amounts_hidden'], isTrue);
      expect(restoredSettings['monthly_expenses'], 50000);
    },
  );

  test('legacy v1 export imports with defaults', () {
    final legacy = jsonEncode({
      'app': 'FinHealth',
      'version': '1.0.0',
      'exportedAt': '2026-01-01T10:00:00',
      'entries': [
        {
          'id': 'legacy-1',
          'name': 'Old FD',
          'category': 'fixedDeposit',
          'type': 'asset',
          'current_value': 125000.0,
          'invested_amount': 100000.0,
          'notes': null,
          'created_at': 1700000000000,
          'updated_at': 1730000000000,
        },
      ],
      'snapshots': [
        {
          'date': '2026-01-01',
          'total_assets': 125000.0,
          'total_liabilities': 0.0,
          'net_worth': 125000.0,
        },
      ],
    });
    final parsed = service.parse(legacy);
    expect(parsed.schemaVersion, 1);
    expect(parsed.entries.single.valueMode, ValueMode.manual);
    expect(
      parsed.entries.single.valueUpdatedAt.millisecondsSinceEpoch,
      1730000000000,
    );
    expect(parsed.entries.single.remind, isFalse);
    expect(parsed.snapshots.single.netWorth, 125000);
  });

  test('rejects malformed, foreign, newer and duplicate files', () {
    expect(() => service.parse('not json'), throwsA(isA<BackupException>()));
    expect(
      () => service.parse(
        jsonEncode({'app': 'Other', 'entries': [], 'snapshots': []}),
      ),
      throwsA(isA<BackupException>()),
    );
    expect(
      () => service.parse(
        jsonEncode({
          'app': 'finhealth',
          'schemaVersion': 3,
          'entries': [],
          'snapshots': [],
        }),
      ),
      throwsA(isA<BackupException>()),
    );
    expect(
      () => service.parse(
        jsonEncode({
          'app': 'finhealth',
          'entries': [entry().toMap(), entry().toMap()],
          'snapshots': [],
        }),
      ),
      throwsA(isA<BackupException>()),
    );
  });

  test('invalid import leaves existing data untouched', () async {
    await entries.create(entry());
    expect(() => service.parse('{bad'), throwsA(isA<BackupException>()));
    expect(await entries.getAll(), hasLength(1));
  });

  test('backup file name has no colons and is sortable', () {
    final name = backupFileName(DateTime(2026, 11, 16, 9, 5));
    expect(name, 'finhealth-backup-20261116-0905.json');
  });
}
