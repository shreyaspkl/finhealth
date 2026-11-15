import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/entry_repository.dart';
import 'data/rates_repository.dart';
import 'data/snapshot_repository.dart';
import 'data/web_database.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureWebDatabase();
  final database = await openFinHealthDatabase();

  // Weight and accrual values drift between edits. Refresh today's snapshot
  // before the first frame so Home never shows a stale net worth.
  final rates = RatesRepository(database);
  final entries = EntryRepository(
    database,
    SnapshotRepository(database),
    rates,
  );
  await entries.refreshTodaySnapshot();

  runApp(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(database)],
      child: const FinHealthApp(),
    ),
  );
}
