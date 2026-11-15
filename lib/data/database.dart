import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const String _databaseName = 'finhealth.db';
const int _databaseVersion = 1;

Future<Database> openFinHealthDatabase({String? path}) async {
  final databasePath = path ?? p.join(await getDatabasesPath(), _databaseName);
  return openDatabase(
    databasePath,
    version: _databaseVersion,
    onCreate: (db, version) async {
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
    },
  );
}
