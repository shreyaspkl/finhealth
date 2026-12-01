import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/budget.dart';
import '../domain/entry.dart';
import '../domain/metal_rate.dart';
import '../domain/owed.dart';
import '../domain/snapshot.dart';
import 'budget_repository.dart';
import 'entry_repository.dart';
import 'owed_repository.dart';
import 'rates_repository.dart';
import 'settings_repository.dart';
import 'snapshot_repository.dart';

class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class BackupData {
  const BackupData({
    required this.schemaVersion,
    required this.entries,
    required this.snapshots,
    required this.rates,
    required this.settings,
    this.owed = const [],
    this.budgetMonths = const [],
    this.budgetItems = const [],
    this.exportedAt,
  });

  final int schemaVersion;
  final DateTime? exportedAt;
  final List<Entry> entries;
  final List<Snapshot> snapshots;
  final List<MetalRate> rates;
  final Map<String, Object?> settings;
  final List<Owed> owed;
  final List<BudgetMonth> budgetMonths;
  final List<BudgetItem> budgetItems;

  int get entryCount => entries.length;
  int get snapshotCount => snapshots.length;
  int get owedCount => owed.length;
  int get budgetItemCount => budgetItems.length;
}

class BackupService {
  BackupService(
    this._db,
    this._entries,
    this._snapshots,
    this._rates,
    this._settings,
    this._owed,
    this._budget,
  );

  final Database _db;
  final EntryRepository _entries;
  final SnapshotRepository _snapshots;
  final RatesRepository _rates;
  final SettingsRepository _settings;
  final OwedRepository _owed;
  final BudgetRepository _budget;

  static const int schemaVersion = 4;

  Future<String> exportJson({required String appVersion}) async {
    final entries = await _entries.getAll();
    final snapshots = await _snapshots.getAll();
    final rates = await _rates.getAll();
    final settings = await _settings.getAll();
    // The tour flag is a device preference, not financial data: keep it out of
    // backups so restoring on a new phone still shows the tour.
    settings.remove('tour_completed');
    final owed = await _owed.getAll();
    final budgetMonths = await _budget.getAllMonths();
    final budgetItems = await _budget.getAllItems();
    final payload = <String, Object?>{
      'app': 'finhealth',
      'schemaVersion': schemaVersion,
      'appVersion': appVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'entries': [for (final entry in entries) entry.toMap()],
      'snapshots': [for (final snapshot in snapshots) snapshot.toMap()],
      'rates': [for (final rate in rates) rate.toMap()],
      'owed': [for (final item in owed) item.toMap()],
      'budgetMonths': [for (final month in budgetMonths) month.toMap()],
      'budgetItems': [for (final item in budgetItems) item.toMap()],
      'settings': settings,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Parses and validates before any database write. Accepts the current
  /// schema and the legacy v1 clipboard export.
  BackupData parse(String text) {
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw const BackupException('This file is not valid JSON.');
    }
    if (decoded is! Map) {
      throw const BackupException('This file is not a FinHealth backup.');
    }
    final map = Map<String, Object?>.from(decoded);

    final app = map['app'];
    if (app != 'finhealth' && app != 'FinHealth') {
      throw const BackupException('This file is not a FinHealth backup.');
    }

    final version = map['schemaVersion'] as int? ?? 1;
    if (version > schemaVersion) {
      throw BackupException(
        'This backup was created by a newer version of FinHealth. '
        'Update the app before restoring it.',
      );
    }

    final rawEntries = map['entries'];
    final rawSnapshots = map['snapshots'];
    if (rawEntries is! List || rawSnapshots is! List) {
      throw const BackupException(
        'This backup is missing entries or snapshots.',
      );
    }

    final entries = <Entry>[];
    try {
      for (final item in rawEntries) {
        if (item is! Map) {
          throw const FormatException('entry is not an object');
        }
        entries.add(Entry.fromMap(Map<String, Object?>.from(item)));
      }
    } catch (_) {
      throw const BackupException('This backup contains an invalid holding.');
    }

    final snapshots = <Snapshot>[];
    try {
      for (final item in rawSnapshots) {
        if (item is! Map) {
          throw const FormatException('snapshot is not an object');
        }
        snapshots.add(Snapshot.fromMap(Map<String, Object?>.from(item)));
      }
    } catch (_) {
      throw const BackupException('This backup contains an invalid snapshot.');
    }

    final rates = <MetalRate>[];
    final rawRates = map['rates'];
    if (rawRates is List) {
      try {
        for (final item in rawRates) {
          if (item is! Map) continue;
          rates.add(MetalRate.fromMap(Map<String, Object?>.from(item)));
        }
      } catch (_) {
        throw const BackupException(
          'This backup contains an invalid metal rate.',
        );
      }
    }

    final settings = <String, Object?>{};
    final rawSettings = map['settings'];
    if (rawSettings is Map) {
      for (final item in rawSettings.entries) {
        settings[item.key.toString()] = item.value;
      }
    }

    // v1/v2 backups predate the owed ledger, so a missing list is valid.
    final owed = <Owed>[];
    final rawOwed = map['owed'];
    if (rawOwed is List) {
      try {
        for (final item in rawOwed) {
          if (item is! Map) {
            throw const FormatException('owed record is not an object');
          }
          owed.add(Owed.fromMap(Map<String, Object?>.from(item)));
        }
      } catch (_) {
        throw const BackupException(
          'This backup contains an invalid owed record.',
        );
      }
    }

    // v1–v3 backups predate the budget planner, so missing lists are valid.
    final budgetMonths = <BudgetMonth>[];
    final rawMonths = map['budgetMonths'];
    if (rawMonths is List) {
      try {
        for (final item in rawMonths) {
          if (item is! Map) {
            throw const FormatException('budget month is not an object');
          }
          budgetMonths.add(
            BudgetMonth.fromMap(Map<String, Object?>.from(item)),
          );
        }
      } catch (_) {
        throw const BackupException(
          'This backup contains an invalid budget month.',
        );
      }
    }

    final budgetItems = <BudgetItem>[];
    final rawBudgetItems = map['budgetItems'];
    if (rawBudgetItems is List) {
      try {
        for (final item in rawBudgetItems) {
          if (item is! Map) {
            throw const FormatException('budget item is not an object');
          }
          budgetItems.add(BudgetItem.fromMap(Map<String, Object?>.from(item)));
        }
      } catch (_) {
        throw const BackupException(
          'This backup contains an invalid budget line.',
        );
      }
    }

    DateTime? exportedAt;
    final rawExportedAt = map['exportedAt'];
    if (rawExportedAt is String) {
      exportedAt = DateTime.tryParse(rawExportedAt);
    }

    final ids = <String>{};
    for (final entry in entries) {
      if (!ids.add(entry.id)) {
        throw const BackupException(
          'This backup contains duplicate holding IDs.',
        );
      }
    }

    final owedIds = <String>{};
    for (final item in owed) {
      if (!owedIds.add(item.id)) {
        throw const BackupException('This backup contains duplicate owed IDs.');
      }
      if (item.party.isEmpty || item.amount <= 0) {
        throw const BackupException(
          'This backup contains an invalid owed record.',
        );
      }
    }

    final monthKeys = <String>{};
    for (final month in budgetMonths) {
      if (!monthKeys.add(month.month)) {
        throw const BackupException(
          'This backup contains duplicate budget months.',
        );
      }
      if (month.salary < 0) {
        throw const BackupException(
          'This backup contains an invalid budget month.',
        );
      }
    }

    final budgetIds = <String>{};
    for (final item in budgetItems) {
      if (!budgetIds.add(item.id)) {
        throw const BackupException(
          'This backup contains duplicate budget line IDs.',
        );
      }
      if (item.label.isEmpty || item.amount < 0) {
        throw const BackupException(
          'This backup contains an invalid budget line.',
        );
      }
    }

    return BackupData(
      schemaVersion: version,
      exportedAt: exportedAt,
      entries: entries,
      snapshots: snapshots,
      rates: rates,
      settings: settings,
      owed: owed,
      budgetMonths: budgetMonths,
      budgetItems: budgetItems,
    );
  }

  /// Replaces all data in one transaction. The theme choice is deliberately
  /// left alone; it is a device preference, not financial data.
  Future<void> restore(BackupData data) async {
    final keepTour = (await _settings.getAll())['tour_completed'] == true;
    await _db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('snapshots');
      await txn.delete('rates');
      await txn.delete('settings');
      await txn.delete('owed');
      await txn.delete('budget_items');
      await txn.delete('budget_months');

      for (final entry in data.entries) {
        await txn.insert('entries', entry.toMap());
      }
      for (final snapshot in data.snapshots) {
        await txn.insert('snapshots', snapshot.toMap());
      }
      for (final rate in data.rates) {
        await txn.insert('rates', rate.toMap());
      }
      for (final item in data.owed) {
        await txn.insert('owed', item.toMap());
      }
      for (final month in data.budgetMonths) {
        await txn.insert('budget_months', month.toMap());
      }
      for (final item in data.budgetItems) {
        await txn.insert('budget_items', item.toMap());
      }
      if (data.settings.isNotEmpty) {
        await _settings.setAll(data.settings, txn);
      }
    });
    if (keepTour) {
      await _settings.set('tour_completed', true);
    }
    await _entries.refreshTodaySnapshot();
  }
}

String backupFileName(DateTime now) {
  String two(int value) => value.toString().padLeft(2, '0');
  return 'finhealth-backup-${now.year}${two(now.month)}${two(now.day)}-'
      '${two(now.hour)}${two(now.minute)}.json';
}
