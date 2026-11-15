const Object _unset = Object();

/// Typed view over the JSON values in the `settings` table.
class AppSettings {
  const AppSettings({
    this.allocationTargets = const {},
    this.excludeRealAssetsFromAllocation = true,
    this.monthlyExpenses,
    this.amountsHidden = false,
    this.notificationsEnabled = false,
    this.lastBackupAt,
  });

  /// Percent targets keyed by CategoryGroup.name. Values are 0..100.
  final Map<String, double> allocationTargets;
  final bool excludeRealAssetsFromAllocation;
  final double? monthlyExpenses;
  final bool amountsHidden;
  final bool notificationsEnabled;
  final DateTime? lastBackupAt;

  AppSettings copyWith({
    Map<String, double>? allocationTargets,
    bool? excludeRealAssetsFromAllocation,
    Object? monthlyExpenses = _unset,
    bool? amountsHidden,
    bool? notificationsEnabled,
    Object? lastBackupAt = _unset,
  }) {
    return AppSettings(
      allocationTargets: allocationTargets ?? this.allocationTargets,
      excludeRealAssetsFromAllocation:
          excludeRealAssetsFromAllocation ??
          this.excludeRealAssetsFromAllocation,
      monthlyExpenses: identical(monthlyExpenses, _unset)
          ? this.monthlyExpenses
          : monthlyExpenses as double?,
      amountsHidden: amountsHidden ?? this.amountsHidden,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      lastBackupAt: identical(lastBackupAt, _unset)
          ? this.lastBackupAt
          : lastBackupAt as DateTime?,
    );
  }

  factory AppSettings.fromMap(Map<String, Object?> map) {
    final rawTargets = map['allocation_targets'];
    final targets = <String, double>{};
    if (rawTargets is Map) {
      for (final item in rawTargets.entries) {
        final value = item.value;
        if (value is num) targets[item.key.toString()] = value.toDouble();
      }
    }

    return AppSettings(
      allocationTargets: targets,
      excludeRealAssetsFromAllocation:
          map['exclude_real_assets_from_allocation'] as bool? ?? true,
      monthlyExpenses: (map['monthly_expenses'] as num?)?.toDouble(),
      amountsHidden: map['amounts_hidden'] as bool? ?? false,
      notificationsEnabled: map['notifications_enabled'] as bool? ?? false,
      lastBackupAt: map['last_backup_at'] is String
          ? DateTime.tryParse(map['last_backup_at']! as String)
          : null,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'allocation_targets': allocationTargets,
      'exclude_real_assets_from_allocation': excludeRealAssetsFromAllocation,
      'monthly_expenses': monthlyExpenses,
      'amounts_hidden': amountsHidden,
      'notifications_enabled': notificationsEnabled,
      'last_backup_at': lastBackupAt?.toIso8601String(),
    };
  }
}
