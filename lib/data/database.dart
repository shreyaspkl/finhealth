import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'migrations.dart';

const String _databaseName = 'finhealth.db';

Future<Database> openFinHealthDatabase({String? path}) async {
  final databasePath = path ?? p.join(await getDatabasesPath(), _databaseName);
  return openDatabase(
    databasePath,
    version: finHealthDatabaseVersion,
    onCreate: (db, version) => createV4Schema(db),
    onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) {
        await migrateV1ToV2(db);
      }
      if (oldVersion < 3) {
        await migrateV2ToV3(db);
      }
      if (oldVersion < 4) {
        await migrateV3ToV4(db);
      }
    },
  );
}
