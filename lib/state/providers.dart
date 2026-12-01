import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../core/app_info.dart';
import '../data/backup_files.dart';
import '../data/backup_service.dart';
import '../data/budget_repository.dart';
import '../data/entry_repository.dart';
import '../data/owed_repository.dart';
import '../data/rates_repository.dart';
import '../data/sample_data.dart';
import '../data/settings_repository.dart';
import '../data/settings_store.dart';
import '../data/snapshot_repository.dart';
import '../domain/app_settings.dart';
import '../domain/budget.dart';
import '../domain/entry.dart';
import '../domain/metal_rate.dart';
import '../domain/net_worth_summary.dart';
import '../domain/owed.dart';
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

final owedRepositoryProvider = Provider<OwedRepository>((ref) {
  return OwedRepository(ref.watch(databaseProvider));
});

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  return BudgetRepository(ref.watch(databaseProvider));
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
    ref.watch(owedRepositoryProvider),
    ref.watch(budgetRepositoryProvider),
  );
});

final backupFilesProvider = Provider<BackupFiles>((ref) {
  return createBackupFiles();
});

/// Whether the first-run tour has been completed on this device. Stored in the
/// SQLite settings table so it survives reloads on web and Android.
final tourCompletedProvider = FutureProvider<bool>((ref) async {
  final values = await ref.read(settingsRepositoryProvider).getAll();
  return values['tour_completed'] == true;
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
    ref.invalidate(owedProvider);
    ref.invalidate(budgetProvider);
    ref.invalidate(currentMonthBudgetProvider);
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

final owedProvider = AsyncNotifierProvider<OwedNotifier, List<Owed>>(
  OwedNotifier.new,
);

class OwedNotifier extends AsyncNotifier<List<Owed>> {
  @override
  Future<List<Owed>> build() {
    return ref.watch(owedRepositoryProvider).getAll();
  }

  Future<void> add(Owed item) async {
    await ref.read(owedRepositoryProvider).create(item);
    await _reload();
  }

  Future<void> updateItem(Owed item) async {
    await ref.read(owedRepositoryProvider).update(item);
    await _reload();
  }

  Future<void> delete(String id) async {
    final previous = state.value ?? const <Owed>[];
    state = AsyncData(previous.where((item) => item.id != id).toList());
    try {
      await ref.read(owedRepositoryProvider).delete(id);
      await _reload();
    } catch (_) {
      state = AsyncData(previous);
      rethrow;
    }
  }

  Future<void> restore(Owed item) async {
    await ref.read(owedRepositoryProvider).restore(item);
    await _reload();
  }

  /// Applies a partial or full repayment. Passing the outstanding amount
  /// settles the record; a smaller amount keeps it open with a lower balance.
  Future<void> recordPayment(Owed item, double amount) async {
    final paid = (item.paidAmount + amount).clamp(0, item.amount).toDouble();
    final settled = paid >= item.amount - 0.005;
    await updateItem(
      item.copyWith(
        paidAmount: paid,
        status: settled ? OwedStatus.settled : OwedStatus.open,
        settledAt: settled ? DateTime.now() : null,
      ),
    );
  }

  Future<void> setSettled(Owed item, bool settled) async {
    await updateItem(
      item.copyWith(
        status: settled ? OwedStatus.settled : OwedStatus.open,
        paidAmount: settled ? item.amount : item.paidAmount,
        settledAt: settled ? DateTime.now() : null,
      ),
    );
  }

  Future<void> _reload() async {
    state = AsyncData(await ref.read(owedRepositoryProvider).getAll());
  }
}

final owedTotalsProvider = Provider<OwedTotals>((ref) {
  final items = ref.watch(owedProvider).value ?? const <Owed>[];
  return OwedTotals.from(items);
});

/// The current month's budget, independent of the month being browsed on the
/// Budget tab. Home reads this so its tile always reflects today.
final currentMonthBudgetProvider = FutureProvider<BudgetData>((ref) async {
  final repo = ref.watch(budgetRepositoryProvider);
  final key = budgetMonthKey(DateTime.now());
  return BudgetData(
    month: await repo.getMonth(key),
    items: await repo.getItems(key),
  );
});

/// The month the Budget tab is showing. Defaults to the current month.
final selectedBudgetMonthProvider =
    NotifierProvider<SelectedBudgetMonthNotifier, DateTime>(
      SelectedBudgetMonthNotifier.new,
    );

class SelectedBudgetMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void set(DateTime month) => state = normalizeBudgetMonth(month);

  void shift(int delta) {
    state = DateTime(state.year, state.month + delta);
  }
}

final budgetProvider = AsyncNotifierProvider<BudgetNotifier, BudgetData>(
  BudgetNotifier.new,
);

class BudgetNotifier extends AsyncNotifier<BudgetData> {
  String get _monthKey => budgetMonthKey(ref.read(selectedBudgetMonthProvider));

  @override
  Future<BudgetData> build() async {
    final month = ref.watch(selectedBudgetMonthProvider);
    return _load(budgetMonthKey(month));
  }

  Future<BudgetData> _load(String key) async {
    final repo = ref.read(budgetRepositoryProvider);
    return BudgetData(
      month: await repo.getMonth(key),
      items: await repo.getItems(key),
    );
  }

  Future<void> setSalary(double salary) async {
    await ref.read(budgetRepositoryProvider).setSalary(_monthKey, salary);
    await _reload();
  }

  Future<void> addItem(BudgetItem item) async {
    await ref.read(budgetRepositoryProvider).createItem(item);
    await _reload();
  }

  Future<void> updateItem(BudgetItem item) async {
    await ref.read(budgetRepositoryProvider).updateItem(item);
    await _reload();
  }

  Future<void> deleteItem(String id) async {
    final previous = state.value?.items ?? const <BudgetItem>[];
    state = AsyncData(
      BudgetData(
        month: state.value?.month,
        items: previous.where((item) => item.id != id).toList(),
      ),
    );
    try {
      await ref.read(budgetRepositoryProvider).deleteItem(id);
      await _reload();
    } catch (_) {
      state = AsyncData(BudgetData(month: state.value?.month, items: previous));
      rethrow;
    }
  }

  Future<void> restoreItem(BudgetItem item) async {
    await ref.read(budgetRepositoryProvider).restoreItem(item);
    await _reload();
  }

  Future<void> deleteMonth() async {
    await ref.read(budgetRepositoryProvider).deleteMonth(_monthKey);
    await _reload();
  }

  void showMonth(DateTime month) {
    ref.read(selectedBudgetMonthProvider.notifier).set(month);
  }

  void shiftMonth(int delta) {
    ref.read(selectedBudgetMonthProvider.notifier).shift(delta);
  }

  Future<void> _reload() async {
    state = AsyncData(await _load(_monthKey));
    ref.invalidate(currentMonthBudgetProvider);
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

/// Privacy toggle shared by every amount in the UI.
final amountsHiddenProvider = Provider<bool>((ref) {
  return ref.watch(appSettingsProvider).value?.amountsHidden ?? false;
});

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
