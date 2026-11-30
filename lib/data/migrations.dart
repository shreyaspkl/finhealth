import 'package:sqflite/sqflite.dart';

const int finHealthDatabaseVersion = 4;

/// Final v4 schema used by fresh installs. The column order intentionally
/// matches the ALTER TABLE sequence in [migrateV1ToV2], which makes schema
/// comparison tests straightforward.
Future<void> createV4Schema(Database db) async {
  await createV3Schema(db);
  await _createBudgetTables(db);
}

Future<void> createV3Schema(Database db) async {
  await createV2Schema(db);
  await _createOwedTable(db);
}

/// The v2 tables, kept byte-identical so upgraded and fresh databases compare
/// equal column-for-column.
Future<void> createV2Schema(Database db) async {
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
      updated_at INTEGER NOT NULL,
      value_mode TEXT NOT NULL DEFAULT 'manual',
      value_updated_at INTEGER NOT NULL DEFAULT 0,
      start_date TEXT,
      maturity_date TEXT,
      interest_rate REAL,
      installment_amount REAL,
      quantity_grams REAL,
      emi REAL,
      remind INTEGER NOT NULL DEFAULT 0,
      owner TEXT,
      purpose TEXT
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
  await db.execute('''
    CREATE TABLE rates(
      metal TEXT PRIMARY KEY,
      per_gram REAL NOT NULL,
      updated_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE settings(
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
  ''');
}

/// Adds the v2 columns and tables without recreating or dropping anything.
Future<void> migrateV1ToV2(DatabaseExecutor db) async {
  await db.execute(
    "ALTER TABLE entries ADD COLUMN value_mode TEXT NOT NULL DEFAULT 'manual'",
  );
  await db.execute(
    'ALTER TABLE entries ADD COLUMN value_updated_at INTEGER NOT NULL DEFAULT 0',
  );
  await db.execute('ALTER TABLE entries ADD COLUMN start_date TEXT');
  await db.execute('ALTER TABLE entries ADD COLUMN maturity_date TEXT');
  await db.execute('ALTER TABLE entries ADD COLUMN interest_rate REAL');
  await db.execute('ALTER TABLE entries ADD COLUMN installment_amount REAL');
  await db.execute('ALTER TABLE entries ADD COLUMN quantity_grams REAL');
  await db.execute('ALTER TABLE entries ADD COLUMN emi REAL');
  await db.execute(
    'ALTER TABLE entries ADD COLUMN remind INTEGER NOT NULL DEFAULT 0',
  );
  await db.execute('ALTER TABLE entries ADD COLUMN owner TEXT');
  await db.execute('ALTER TABLE entries ADD COLUMN purpose TEXT');

  // Existing rows become manual values confirmed when they were last saved.
  await db.execute(
    'UPDATE entries SET value_updated_at = updated_at '
    'WHERE value_updated_at = 0',
  );

  await db.execute('''
    CREATE TABLE rates(
      metal TEXT PRIMARY KEY,
      per_gram REAL NOT NULL,
      updated_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE settings(
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
  ''');
}

/// Adds the "owed" ledger. Purely additive: no existing table is touched, so a
/// v2 database keeps its entries, snapshots, rates and settings.
Future<void> migrateV2ToV3(DatabaseExecutor db) async {
  await _createOwedTable(db);
}

Future<void> _createOwedTable(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS owed(
      id TEXT PRIMARY KEY,
      direction TEXT NOT NULL CHECK(direction IN ('receivable', 'payable')),
      party TEXT NOT NULL,
      note TEXT,
      amount REAL NOT NULL CHECK(amount > 0),
      paid_amount REAL NOT NULL DEFAULT 0,
      status TEXT NOT NULL CHECK(status IN ('open', 'settled')),
      created_at INTEGER NOT NULL,
      due_date TEXT,
      settled_at INTEGER
    )
  ''');
}

/// Adds the monthly budget planner. Additive like v3: no existing table moves.
Future<void> migrateV3ToV4(DatabaseExecutor db) async {
  await _createBudgetTables(db);
}

Future<void> _createBudgetTables(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS budget_months(
      month TEXT PRIMARY KEY,
      salary REAL NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS budget_items(
      id TEXT PRIMARY KEY,
      month TEXT NOT NULL,
      kind TEXT NOT NULL CHECK(kind IN ('spent', 'planned')),
      label TEXT NOT NULL,
      amount REAL NOT NULL CHECK(amount >= 0),
      created_at INTEGER NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS budget_items_month '
    'ON budget_items(month)',
  );
}
