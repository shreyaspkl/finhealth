import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../core/app_info.dart';
import '../data/backup_files.dart';
import '../data/backup_service.dart';
import '../data/entry_repository.dart';
import '../data/rates_repository.dart';
import '../data/sample_data.dart';
import '../data/settings_repository.dart';
import '../data/settings_store.dart';
import '../data/snapshot_repository.dart';
import '../domain/app_settings.dart';
import '../domain/entry.dart';
import '../domain/metal_rate.dart';
import '../domain/net_worth_summary.dart';
import '../domain/snapshot.dart';

/// Overridden in `main()` with the opened database.
final databaseProvider = Provider<Database>((ref) {
  throw StateError('databaseProvider must be overridden at startup');
});

final snapshotRepositoryProvider = Provider<SnapshotRepository>((ref) {
  return SnapshotRepository(ref.watch(databaseProvider));
});

final ratesRepositoryProvider = Provider<RatesRepository>((ref) {
  return RatesRepository(ref.watch(databaseProvider));
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(databaseProvider));
});

final entryRepositoryProvider = Provider<EntryRepository>((ref) {
  return EntryRepository(
    ref.watch(databaseProvider),
    ref.watch(snapshotRepositoryProvider),
    ref.watch(ratesRepositoryProvider),
  );
});

final settingsStoreProvider = Provider<SettingsStore>((ref) {
  return createSettingsStore(ref.watch(databaseProvider));
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    ref.watch(databaseProvider),
    ref.watch(entryRepositoryProvider),
    ref.watch(snapshotRepositoryProvider),
    ref.watch(ratesRepositoryProvider),
    ref.watch(settingsRepositoryProvider),
  );
});

final backupFilesProvider = Provider<BackupFiles>((ref) {
  return createBackupFiles();
});

final appVersionProvider = FutureProvider<String>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return '${info.version} (${info.buildNumber})';
  } catch (_) {
    return '$finHealthVersion ($finHealthBuildNumber)';
  }
});

final entriesProvider = AsyncNotifierProvider<EntriesNotifier, List<Entry>>(
  EntriesNotifier.new,
);

class EntriesNotifier extends AsyncNotifier<List<Entry>> {
  @override
  Future<List<Entry>> build() {
    return ref.watch(entryRepositoryProvider).getAll();
  }

  Future<void> add(Entry entry) async {
    await ref.read(entryRepositoryProvider).create(entry);
    await _reload();
  }

  Future<void> updateEntry(Entry entry) async {
    await ref.read(entryRepositoryProvider).update(entry);
    await _reload();
  }

  Future<void> delete(String id) async {
    final previous = state.value ?? const <Entry>[];
    state = AsyncData(previous.where((entry) => entry.id != id).toList());
    try {
      await ref.read(entryRepositoryProvider).delete(id);
      await _reload();
    } catch (_) {
      state = AsyncData(previous);
      rethrow;
    }
  }

  Future<void> restore(Entry entry) async {
    await ref.read(entryRepositoryProvider).restore(entry);
    await _reload();
  }

  /// Marks a stale manual value as still correct without changing the amount.
  Future<void> confirmValue(Entry entry) async {
    await ref
        .read(entryRepositoryProvider)
        .update(entry.copyWith(valueUpdatedAt: DateTime.now()));
    await _reload();
  }

  Future<void> deleteAll() async {
    await ref.read(entryRepositoryProvider).deleteAllData();
    state = const AsyncData([]);
    ref.invalidate(snapshotsProvider);
    ref.invalidate(ratesProvider);
    ref.invalidate(appSettingsProvider);
  }

  /// Writes today's snapshot from effective values. Called after a rate change
  /// and on app start (from main).
  Future<void> refreshTodaySnapshot() async {
    await ref.read(entryRepositoryProvider).refreshTodaySnapshot();
    ref.invalidate(snapshotsProvider);
  }

  Future<void> loadSampleData() async {
    await SampleData.load(ref.read(databaseProvider));
    await _reload();
    ref.invalidate(ratesProvider);
    ref.invalidate(appSettingsProvider);
  }

  Future<void> _reload() async {
    state = AsyncData(await ref.read(entryRepositoryProvider).getAll());
    ref.invalidate(snapshotsProvider);
  }
}

final snapshotsProvider =
    AsyncNotifierProvider<SnapshotsNotifier, List<Snapshot>>(
      SnapshotsNotifier.new,
    );

class SnapshotsNotifier extends AsyncNotifier<List<Snapshot>> {
  @override
  Future<List<Snapshot>> build() {
    return ref.watch(snapshotRepositoryProvider).getAll();
  }
}

final ratesProvider = AsyncNotifierProvider<RatesNotifier, List<MetalRate>>(
  RatesNotifier.new,
);

class RatesNotifier extends AsyncNotifier<List<MetalRate>> {
  @override
  Future<List<MetalRate>> build() {
    return ref.watch(ratesRepositoryProvider).getAll();
  }

  Future<void> setRate(Metal metal, double perGram) async {
    await ref
        .read(ratesRepositoryProvider)
        .upsert(
          MetalRate(metal: metal, perGram: perGram, updatedAt: DateTime.now()),
        );
    state = AsyncData(await ref.read(ratesRepositoryProvider).getAll());
    await ref.read(entriesProvider.notifier).refreshTodaySnapshot();
  }
}

final metalRatesProvider = Provider<Map<String, double>>((ref) {
  final rates = ref.watch(ratesProvider).value ?? const <MetalRate>[];
  return {for (final rate in rates) rate.metal.id: rate.perGram};
});

final appSettingsProvider =
    AsyncNotifierProvider<AppSettingsNotifier, AppSettings>(
      AppSettingsNotifier.new,
    );

class AppSettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final values = await ref.read(settingsRepositoryProvider).getAll();
    return AppSettings.fromMap(values);
  }

  Future<void> save(AppSettings settings) async {
    await ref.read(settingsRepositoryProvider).setAll(settings.toMap());
    state = AsyncData(settings);
  }
}

final netWorthSummaryProvider = Provider<NetWorthSummary>((ref) {
  final entries = ref.watch(entriesProvider).value ?? const <Entry>[];
  final rates = ref.watch(metalRatesProvider);
  return NetWorthSummary.fromEntries(entries, rates: rates);
});

final allocationProvider = Provider<List<AllocationSlice>>((ref) {
  final entries = ref.watch(entriesProvider).value ?? const <Entry>[];
  final rates = ref.watch(metalRatesProvider);
  return allocationByGroup(entries, rates: rates);
});

final themeModeProvider = AsyncNotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends AsyncNotifier<ThemeMode> {
  @override
  Future<ThemeMode> build() async {
    final stored = await ref.read(settingsStoreProvider).readThemeMode();
    return switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setMode(ThemeMode mode) async {
    state = AsyncData(mode);
    await ref.read(settingsStoreProvider).writeThemeMode(mode.name);
  }
}
