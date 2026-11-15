import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'app.dart';
import 'core/platform_features.dart';
import 'data/database.dart';
import 'data/entry_repository.dart';
import 'data/rates_repository.dart';
import 'data/snapshot_repository.dart';
import 'data/web_database.dart';
import 'features/startup/startup_failure_app.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureWebDatabase();

  try {
    final database = await _openDatabaseWithFallback();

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
  } catch (error) {
    runApp(StartupFailureApp(message: '$error'));
  }
}

/// Web storage can stall rather than throw, which leaves the app on its splash
/// screen forever. Bound the attempt, then retry with the alternative factory.
Future<Database> _openDatabaseWithFallback() async {
  try {
    return await openFinHealthDatabase().timeout(const Duration(seconds: 20));
  } catch (_) {
    if (!isWebPlatform) rethrow;
    configureWebDatabaseFallback();
    return openFinHealthDatabase().timeout(const Duration(seconds: 20));
  }
}
