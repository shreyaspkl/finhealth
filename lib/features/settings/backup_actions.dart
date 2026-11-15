import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../data/backup_service.dart';
import '../../state/providers.dart';

/// Shared by Settings and the web Home backup nudge.
Future<bool> exportBackup(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final version =
        ref.read(appVersionProvider).value ??
        '$finHealthVersion ($finHealthBuildNumber)';
    final json = await ref
        .read(backupServiceProvider)
        .exportJson(appVersion: version);
    final saved = await ref
        .read(backupFilesProvider)
        .save(
          Uint8List.fromList(utf8.encode(json)),
          backupFileName(DateTime.now()),
        );
    if (!saved) return false;
    final settings = ref.read(appSettingsProvider).value;
    if (settings != null) {
      await ref
          .read(appSettingsProvider.notifier)
          .save(settings.copyWith(lastBackupAt: DateTime.now()));
    }
    messenger.showSnackBar(const SnackBar(content: Text('Backup saved.')));
    return true;
  } on BackupException catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(error.message)));
    return false;
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not export your backup.')),
    );
    return false;
  }
}
