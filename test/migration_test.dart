import 'dart:io';

import 'package:finhealth/data/database.dart';
import 'package:finhealth/data/migrations.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _createV1Schema(Database db) async {
  await db.execute('''
    CREATE TABLE entries(
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      category TEXT NOT NULL,
      type TEXT NOT NULL,
      current_value REAL NOT NULL,
      invested_amount REAL,
      notes TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE snapshots(
      date TEXT PRIMARY KEY,
      total_assets REAL NOT NULL,
      total_liabilities REAL NOT NULL,
      net_worth REAL NOT NULL
    )
  ''');
}

Future<List<Map<String, Object?>>> _columns(Database db, String table) {
  return db.rawQuery('PRAGMA table_info($table)');
}

Future<void> _expectSameSchema(Database a, Database b) async {
  for (final table in [
    'entries',
    'snapshots',
    'rates',
    'settings',
    'owed',
    'budget_months',
    'budget_items',
  ]) {
    final left = await _columns(a, table);
    final right = await _columns(b, table);
    expect(
      left.map((row) => row['name']).toList(),
      right.map((row) => row['name']).toList(),
      reason: '$table column order',
    );
    expect(
      left
          .map(
            (row) =>
                '${row['name']}|${row['type']}|${row['notnull']}|'
                '${row['dflt_value']}',
          )
          .toList(),
      right
          .map(
            (row) =>
                '${row['name']}|${row['type']}|${row['notnull']}|'
                '${row['dflt_value']}',
          )
          .toList(),
      reason: '$table column definitions',
    );
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('v1 database upgrades in place without losing rows', () async {
    final directory = await Directory.systemTemp.createTemp('finhealth_v1');
    final path = p.join(directory.path, 'finhealth.db');

    final v1 = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) => _createV1Schema(db),
    );
    const updatedAt = 1730000000000;
    await v1.insert('entries', {
      'id': 'legacy-1',
      'name': 'Old FD',
      'category': 'fixedDeposit',
      'type': 'asset',
      'current_value': 125000.0,
      'invested_amount': 100000.0,
      'notes': 'legacy note',
      'created_at': 1720000000000,
      'updated_at': updatedAt,
    });
    await v1.insert('snapshots', {
      'date': '2026-01-01',
      'total_assets': 125000.0,
      'total_liabilities': 0.0,
      'net_worth': 125000.0,
    });
    await v1.close();

    final upgraded = await openFinHealthDatabase(path: path);
    final rows = await upgraded.query('entries');
    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row['name'], 'Old FD');
    expect(row['current_value'], 125000.0);
    expect(row['value_mode'], 'manual');
    expect(row['value_updated_at'], updatedAt);
    expect(row['remind'], 0);
    expect(row['start_date'], isNull);
    expect(row['interest_rate'], isNull);

    final snapshots = await upgraded.query('snapshots');
    expect(snapshots, hasLength(1));
    expect(snapshots.single['net_worth'], 125000.0);

    final freshPath = p.join(directory.path, 'fresh.db');
    final fresh = await openFinHealthDatabase(path: freshPath);
    await _expectSameSchema(upgraded, fresh);

    await upgraded.close();
    await fresh.close();
    await directory.delete(recursive: true);
  });

  test('v4 fresh install has the final tables', () async {
    final db = await openFinHealthDatabase(path: inMemoryDatabasePath);
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    final names = tables.map((row) => row['name']).toSet();
    expect(
      names,
      containsAll([
        'entries',
        'snapshots',
        'rates',
        'settings',
        'owed',
        'budget_months',
        'budget_items',
      ]),
    );
    final version = await db.getVersion();
    expect(version, finHealthDatabaseVersion);
    await db.close();
  });

  test(
    'v2 database upgrades to the current schema and keeps its rows',
    () async {
      final directory = await Directory.systemTemp.createTemp('finhealth_v2');
      final path = p.join(directory.path, 'finhealth.db');

      final v2 = await openDatabase(
        path,
        version: 2,
        onCreate: (db, version) => createV2Schema(db),
      );
      const updatedAt = 1760000000000;
      await v2.insert('entries', {
        'id': 'v2-entry',
        'name': 'Existing FD',
        'category': 'fixedDeposit',
        'type': 'asset',
        'current_value': 250000.0,
        'invested_amount': 200000.0,
        'notes': 'kept through the upgrade',
        'created_at': 1750000000000,
        'updated_at': updatedAt,
        'value_mode': 'manual',
        'value_updated_at': updatedAt,
        'start_date': null,
        'maturity_date': null,
        'interest_rate': null,
        'installment_amount': null,
        'quantity_grams': null,
        'emi': null,
        'remind': 0,
        'owner': null,
        'purpose': null,
      });
      await v2.insert('snapshots', {
        'date': '2026-01-01',
        'total_assets': 250000.0,
        'total_liabilities': 0.0,
        'net_worth': 250000.0,
      });
      await v2.close();

      final upgraded = await openFinHealthDatabase(path: path);
      expect(await upgraded.getVersion(), finHealthDatabaseVersion);
      final rows = await upgraded.query('entries');
      expect(rows, hasLength(1));
      expect(rows.single['name'], 'Existing FD');
      expect(rows.single['current_value'], 250000.0);
      expect(await upgraded.query('owed'), isEmpty);

      final freshPath = p.join(directory.path, 'fresh-v3.db');
      final fresh = await openFinHealthDatabase(path: freshPath);
      await _expectSameSchema(upgraded, fresh);

      await upgraded.close();
      await fresh.close();
      await directory.delete(recursive: true);
    },
  );

  test('v3 database upgrades to v4 and keeps owed rows', () async {
    final directory = await Directory.systemTemp.createTemp('finhealth_v3');
    final path = p.join(directory.path, 'finhealth.db');

    final v3 = await openDatabase(
      path,
      version: 3,
      onCreate: (db, version) => createV3Schema(db),
    );
    await v3.insert('owed', {
      'id': 'v3-owed',
      'direction': 'payable',
      'party': 'Anil',
      'note': 'Sofa repair',
      'amount': 9500.0,
      'paid_amount': 2500.0,
      'status': 'open',
      'created_at': 1760000000000,
      'due_date': null,
      'settled_at': null,
    });
    await v3.close();

    final upgraded = await openFinHealthDatabase(path: path);
    expect(await upgraded.getVersion(), 4);
    final owedRows = await upgraded.query('owed');
    expect(owedRows, hasLength(1));
    expect(owedRows.single['party'], 'Anil');
    expect(await upgraded.query('budget_months'), isEmpty);
    expect(await upgraded.query('budget_items'), isEmpty);

    // Budget tables are usable immediately after the upgrade.
    await upgraded.insert('budget_months', {
      'month': '2026-11',
      'salary': 85000.0,
      'created_at': 1760000000000,
      'updated_at': 1760000000000,
    });
    await upgraded.insert('budget_items', {
      'id': 'b1',
      'month': '2026-11',
      'kind': 'spent',
      'label': 'Groceries',
      'amount': 6200.0,
      'created_at': 1760000000000,
      'sort_order': 0,
    });
    expect(await upgraded.query('budget_items'), hasLength(1));

    final freshPath = p.join(directory.path, 'fresh-v4.db');
    final fresh = await openFinHealthDatabase(path: freshPath);
    await _expectSameSchema(upgraded, fresh);

    await upgraded.close();
    await fresh.close();
    await directory.delete(recursive: true);
  });
}
