import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/platform_features.dart';
import '../../core/theme.dart';
import '../../domain/budget.dart';
import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../budget/budget_item_screen.dart';
import '../common/masked_inr.dart';
import '../entry_form/entry_form_screen.dart';
import '../owed/owed_form_screen.dart';
import '../settings/backup_actions.dart';

/// A calm overview: one balance-sheet card with equally weighted rows. Net
/// worth, the two directions of owed money and this month's budget each open
/// the tab that owns them.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _go(WidgetRef ref, AppTab tab) {
    ref.read(selectedTabProvider.notifier).select(tab);
  }

  void _openHoldingForm(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const EntryFormScreen()));
  }

  void _openBudgetRow(BuildContext context) {
    final now = DateTime.now();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BudgetItemScreen(
          monthKey: budgetMonthKey(now),
          initialKind: BudgetKind.spent,
        ),
      ),
    );
  }

  void _openOwedForm(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const OwedFormScreen()));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final entriesAsync = ref.watch(entriesProvider);
    final summary = ref.watch(netWorthSummaryProvider);
    final owed = ref.watch(owedTotalsProvider);
    final budget = ref.watch(currentMonthBudgetProvider).value;
    final lastBackup = ref.watch(appSettingsProvider).value?.lastBackupAt;
    final hidden = ref.watch(amountsHiddenProvider);
    final entries = entriesAsync.value ?? const [];

    final isFresh =
        entries.isEmpty && owed.isEmpty && (budget == null || budget.isEmpty);
    final welcome = isFresh ? 'Welcome to FinTrack' : 'Welcome back';

    final month = _monthRow(budget, hidden);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/branding/fintrack-logo.png',
                height: 26,
                width: 26,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.show_chart_rounded, size: 26),
              ),
            ),
            const SizedBox(width: 8),
            const Text('FinTrack'),
          ],
        ),
        actions: const [PrivacyButton(), SizedBox(width: 4)],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Text(
              welcome,
              style: theme.textTheme.displaySmall?.copyWith(
                fontSize: 34,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              formatFullDate(DateTime.now()),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            Card(
              child: Column(
                children: [
                  _MoneyRow(
                    label: 'Net worth',
                    caption: hidden
                        ? 'Assets and liabilities hidden'
                        : 'Assets ${formatInrCompact(summary.totalAssets)}  ·  '
                              'Liabilities ${formatInrCompact(summary.totalLiabilities)}',
                    value: displayInr(summary.netWorth, hidden: hidden),
                    icon: Icons.show_chart_rounded,
                    color: theme.colorScheme.primary,
                    onTap: () => _go(ref, AppTab.holdings),
                  ),
                  const Divider(height: 1),
                  _MoneyRow(
                    label: 'I will get',
                    caption: 'money you lent out',
                    value: displayInr(owed.receivable, hidden: hidden),
                    icon: Icons.south_west_rounded,
                    color: AppTheme.gainColor(theme.brightness),
                    onTap: () => _go(ref, AppTab.owed),
                  ),
                  const Divider(height: 1),
                  _MoneyRow(
                    label: 'I need to pay',
                    caption: 'money you borrowed',
                    value: displayInr(owed.payable, hidden: hidden),
                    icon: Icons.north_east_rounded,
                    color: AppTheme.lossColor(theme.brightness),
                    onTap: () => _go(ref, AppTab.owed),
                  ),
                  const Divider(height: 1),
                  _MoneyRow(
                    label: month.label,
                    caption: month.caption,
                    value: month.value,
                    icon: Icons.calendar_month_outlined,
                    color: month.over
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                    onTap: () => _go(ref, AppTab.budget),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text('Quick add', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Expense'),
                  onPressed: () => _openBudgetRow(context),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Holding'),
                  onPressed: () => _openHoldingForm(context),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Money'),
                  onPressed: () => _openOwedForm(context),
                ),
              ],
            ),
            if (isWebBackupNudgeEnabled &&
                entries.isNotEmpty &&
                _backupDue(lastBackup))
              _BackupNudge(
                lastBackup: lastBackup,
                onTap: () => exportBackup(context, ref),
              ),
            const SizedBox(height: 18),
            Text(
              'Your data stays on this device. Back up from Settings before '
              'switching phones.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  static _MonthRow _monthRow(BudgetData? data, bool hidden) {
    if (data == null || (data.month == null && data.items.isEmpty)) {
      return const _MonthRow(
        label: 'This month',
        value: 'Not set',
        caption: 'Plan this month',
        over: false,
      );
    }
    if (data.salary <= 0) {
      return _MonthRow(
        label: 'This month',
        value: hidden ? hiddenAmountText : formatInr(data.spent),
        caption: 'spent · no income set',
        over: false,
      );
    }
    return _MonthRow(
      label: data.isOverCommitted ? 'Over by' : 'Left this month',
      value: hidden ? hiddenAmountText : formatInr(data.left.abs()),
      caption: 'income − spent − planned',
      over: data.isOverCommitted,
    );
  }
}

class _MonthRow {
  const _MonthRow({
    required this.label,
    required this.value,
    required this.caption,
    required this.over,
  });

  final String label;
  final String value;
  final String caption;
  final bool over;
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow({
    required this.label,
    required this.caption,
    required this.value,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String caption;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            Container(
              height: 36,
              width: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 1),
                  Text(
                    caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

bool _backupDue(DateTime? lastBackup) {
  if (lastBackup == null) return true;
  return DateTime.now().difference(lastBackup).inDays >= 30;
}

class _BackupNudge extends StatelessWidget {
  const _BackupNudge({required this.lastBackup, required this.onTap});

  final DateTime? lastBackup;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = lastBackup == null
        ? 'Last backup: never'
        : 'Last backup: ${DateTime.now().difference(lastBackup!).inDays} days ago';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          Icon(
            Icons.backup_outlined,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Back up now'),
          ),
        ],
      ),
    );
  }
}
