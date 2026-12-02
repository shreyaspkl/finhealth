import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/platform_features.dart';
import '../../core/formatters.dart';
import '../../data/backup_files.dart';
import '../../data/backup_service.dart';
import '../../state/providers.dart';
import '../onboarding/app_tour_screen.dart';
import 'backup_actions.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mode = ref.watch(themeModeProvider).value ?? ThemeMode.system;
    final version =
        ref.watch(appVersionProvider).value ??
        '$finHealthVersion ($finHealthBuildNumber)';
    final appSettings = ref.watch(appSettingsProvider).value;
    final lastBackup = appSettings?.lastBackupAt;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            _SettingsCard(
              title: 'Appearance',
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('System'),
                    icon: Icon(Icons.brightness_auto_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Light'),
                    icon: Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Dark'),
                    icon: Icon(Icons.dark_mode_outlined),
                  ),
                ],
                selected: {mode},
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                onSelectionChanged: (selection) async {
                  try {
                    await ref
                        .read(themeModeProvider.notifier)
                        .setMode(selection.first);
                  } catch (_) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Could not save the theme setting.'),
                      ),
                    );
                  }
                },
              ),
            ),
            const SizedBox(height: 16),
            _SettingsCard(
              title: 'Data',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ActionTile(
                    icon: Icons.save_alt_rounded,
                    title: 'Export backup',
                    subtitle: 'Save all entries and history as a JSON file',
                    onTap: () => _exportBackup(context, ref),
                  ),
                  const Divider(height: 1),
                  _ActionTile(
                    icon: Icons.file_open_outlined,
                    title: 'Restore backup',
                    subtitle: 'Import a backup file and replace current data',
                    onTap: () => _restoreBackup(context, ref),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 56, bottom: 4),
                      child: TextButton.icon(
                        onPressed: () => _restoreFromText(context, ref),
                        icon: const Icon(Icons.content_paste_rounded, size: 18),
                        label: const Text('Paste backup text'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Backup files are not encrypted. Keep them somewhere safe.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (isWebPlatform) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Last backup: ${lastBackup == null ? 'never' : formatFullDate(lastBackup)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (kDebugMode) ...[
                    const Divider(height: 1),
                    _ActionTile(
                      icon: Icons.science_outlined,
                      title: 'Load sample data',
                      subtitle: 'Debug only — replaces all current data',
                      onTap: () => _loadSampleData(context, ref),
                    ),
                  ],
                  const Divider(height: 1),
                  _ActionTile(
                    icon: Icons.delete_outline_rounded,
                    title: 'Delete all data',
                    subtitle:
                        'Remove every entry, snapshot, rate and preference',
                    color: theme.colorScheme.error,
                    onTap: () => _deleteAllData(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _SettingsCard(
              title: 'About',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _InfoRow(
                    icon: Icons.verified_outlined,
                    label: 'Version',
                    value: version,
                  ),
                  const Divider(height: 24),
                  _ActionTile(
                    icon: Icons.explore_outlined,
                    title: 'App tour',
                    subtitle: 'See what each tab does',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AppTourScreen(
                            onDone: () => Navigator.of(context).pop(),
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 24),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your data stays on this device.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'FinTrack works offline. No account, no sync, no analytics.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportBackup(BuildContext context, WidgetRef ref) async {
    await exportBackup(context, ref);
  }

  Future<void> _restoreBackup(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await ref.read(backupFilesProvider).pick();
      if (bytes == null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'No file selected. If the picker closed on its own, try again '
              'or use "Paste backup text".',
            ),
          ),
        );
        return;
      }
      if (!context.mounted) return;
      await _applyBackup(context, ref, utf8.decode(bytes), messenger);
    } on BackupFileReadException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${error.message} You can also use "Paste backup text" below.',
          ),
        ),
      );
    } on FormatException {
      _showRestoreFailure(messenger, 'That file is not a text backup.');
    } on BackupException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      _showRestoreFailure(messenger, 'Could not restore this backup.');
    }
  }

  /// Lets the user paste the JSON directly. Works even when the OS file picker
  /// hands the app a file it cannot read (iCloud placeholders, some providers).
  Future<void> _restoreFromText(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Paste backup text'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Open the backup .json file in any viewer, copy everything, and '
              'paste it here.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              minLines: 5,
              maxLines: 9,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                hintText: '{"app":"finhealth", ...}',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    if (!context.mounted) return;
    try {
      await _applyBackup(context, ref, text, messenger);
    } on FormatException {
      _showRestoreFailure(messenger, 'That text is not a backup.');
    } on BackupException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      _showRestoreFailure(messenger, 'Could not restore this backup.');
    }
  }

  void _showRestoreFailure(ScaffoldMessengerState messenger, String message) {
    messenger.showSnackBar(
      SnackBar(content: Text('$message Your data is unchanged.')),
    );
  }

  Future<void> _applyBackup(
    BuildContext context,
    WidgetRef ref,
    String text,
    ScaffoldMessengerState messenger,
  ) async {
    final service = ref.read(backupServiceProvider);
    final data = service.parse(text);

    if (!context.mounted) return;
    final exported = data.exportedAt == null
        ? 'an unknown date'
        : formatFullDate(data.exportedAt!);
    final owedSummary = data.owedCount == 0
        ? ''
        : ', ${data.owedCount} owed record'
              '${data.owedCount == 1 ? '' : 's'}';
    final budgetSummary = data.budgetItemCount == 0
        ? ''
        : ' and ${data.budgetItemCount} budget row'
              '${data.budgetItemCount == 1 ? '' : 's'}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: Text(
          '${data.entryCount} holdings and ${data.snapshotCount} snapshots'
          '$owedSummary$budgetSummary, exported $exported.\n\n'
          'This replaces all current data on this device. Backup files are '
          'not encrypted; keep them somewhere safe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await service.restore(data);
    ref.invalidate(entriesProvider);
    ref.invalidate(snapshotsProvider);
    ref.invalidate(ratesProvider);
    ref.invalidate(appSettingsProvider);
    ref.invalidate(owedProvider);
    ref.invalidate(budgetProvider);
    ref.invalidate(currentMonthBudgetProvider);
    final restoredParts = <String>[
      '${data.entryCount} holdings',
      '${data.snapshotCount} snapshots',
      if (data.owedCount > 0) '${data.owedCount} owed records',
      if (data.budgetItemCount > 0) '${data.budgetItemCount} budget rows',
    ];
    messenger.showSnackBar(
      SnackBar(content: Text('Restored ${restoredParts.join(', ')}.')),
    );
  }

  Future<void> _deleteAllData(BuildContext context, WidgetRef ref) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete all data?'),
        content: const Text(
          'This removes every asset, liability, owed record, budget row, '
          'snapshot, metal rate and preference from this device. Your theme '
          'choice is kept. It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(entriesProvider.notifier).deleteAll();
      messenger.showSnackBar(
        const SnackBar(content: Text('All data deleted.')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete your data.')),
      );
    }
  }

  Future<void> _loadSampleData(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Load sample data?'),
        content: const Text(
          'This replaces every entry and snapshot on this device with the '
          'demo portfolio.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Load'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(entriesProvider.notifier).loadSampleData();
      messenger.showSnackBar(
        const SnackBar(content: Text('Sample data loaded.')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not load sample data.')),
      );
    }
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Icon(icon, color: color ?? theme.colorScheme.primary),
      title: Text(
        title,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
      subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
        Text(value, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
