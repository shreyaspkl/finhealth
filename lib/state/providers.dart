import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../data/entry_repository.dart';
import '../data/sample_data.dart';
import '../data/settings_store.dart';
import '../data/snapshot_repository.dart';
import '../domain/entry.dart';
import '../domain/net_worth_summary.dart';
import '../domain/snapshot.dart';

/// Overridden in `main()` with the opened database.
final databaseProvider = Provider<Database>((ref) {
  throw StateError('databaseProvider must be overridden at startup');
});

final snapshotRepositoryProvider = Provider<SnapshotRepository>((ref) {
  return SnapshotRepository(ref.watch(databaseProvider));
});

final entryRepositoryProvider = Provider<EntryRepository>((ref) {
  return EntryRepository(
    ref.watch(databaseProvider),
    ref.watch(snapshotRepositoryProvider),
  );
});

final settingsStoreProvider = Provider<SettingsStore>((ref) {
  return SettingsStore();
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

  Future<void> deleteAll() async {
    await ref.read(entryRepositoryProvider).deleteAllData();
    state = const AsyncData([]);
    ref.invalidate(snapshotsProvider);
  }

  Future<void> loadSampleData() async {
    await SampleData.load(ref.read(databaseProvider));
    await _reload();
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

final netWorthSummaryProvider = Provider<NetWorthSummary>((ref) {
  final entries = ref.watch(entriesProvider).value ?? const <Entry>[];
  return NetWorthSummary.fromEntries(entries);
});

final allocationProvider = Provider<List<AllocationSlice>>((ref) {
  final entries = ref.watch(entriesProvider).value ?? const <Entry>[];
  return allocationByGroup(entries);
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
