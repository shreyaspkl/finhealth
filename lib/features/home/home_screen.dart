import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/platform_features.dart';
import '../../domain/budget.dart';
import '../../domain/net_worth_summary.dart';
import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../budget/budget_item_screen.dart';
import '../common/masked_inr.dart';
import '../entry_form/entry_form_screen.dart';
import '../owed/owed_form_screen.dart';
import '../settings/backup_actions.dart';

/// Overview of everything the app tracks. The detailed dashboard lives on the
/// Holdings tab; each tile here jumps to the tab that owns the number.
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

    final budgetValue = _budgetValue(budget, hidden);
    final budgetCaption = _budgetCaption(budget);
    final owedValue = owed.net == 0
        ? 'Settled'
        : hidden
        ? hiddenAmountText
        : formatInrCompact(owed.net.abs());
    final owedCaption = owed.net == 0
        ? (owed.settled == 0 ? 'Nothing owed' : 'All settled')
        : owed.net > 0
        ? 'in your favour'
        : 'you owe';
    final isFresh =
        entries.isEmpty && owed.isEmpty && (budget == null || budget.isEmpty);
    final welcome = isFresh ? 'Welcome to FinTrack' : 'Welcome back';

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
            const SizedBox(height: 16),
            _NetWorthTile(
              summary: summary,
              hidden: hidden,
              onTap: () => _go(ref, AppTab.holdings),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _OverviewTile(
                    label: 'Owed',
                    value: owedValue,
                    caption: owedCaption,
                    icon: Icons.handshake_outlined,
                    color: owed.net < 0
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                    onTap: () => _go(ref, AppTab.owed),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _OverviewTile(
                    label: 'This month',
                    value: budgetValue,
                    caption: budgetCaption,
                    icon: Icons.calendar_month_outlined,
                    color: budget != null && budget.isOverCommitted
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                    onTap: () => _go(ref, AppTab.budget),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _OverviewTile(
              label: 'Holdings',
              value: '${entries.length}',
              caption: entries.length == 1
                  ? 'entry · tap for the dashboard'
                  : 'entries · tap for the dashboard',
              icon: Icons.account_balance_wallet_outlined,
              color: theme.colorScheme.primary,
              onTap: () => _go(ref, AppTab.holdings),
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
                  label: const Text('Holding'),
                  onPressed: () => _openHoldingForm(context),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Budget row'),
                  onPressed: () => _openBudgetRow(context),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Owed'),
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

  static String _budgetValue(BudgetData? data, bool hidden) {
    if (data == null || (data.month == null && data.items.isEmpty)) {
      return 'Not set';
    }
    if (data.salary <= 0) {
      return hidden ? hiddenAmountText : formatInrCompact(data.spent);
    }
    return hidden ? hiddenAmountText : formatInrCompact(data.left.abs());
  }

  static String _budgetCaption(BudgetData? data) {
    if (data == null || (data.month == null && data.items.isEmpty)) {
      return 'Plan this month';
    }
    if (data.salary <= 0) return 'spent · no income';
    if (data.isOverCommitted) return 'over income';
    return 'left this month';
  }
}

class _NetWorthTile extends StatelessWidget {
  const _NetWorthTile({
    required this.summary,
    required this.hidden,
    required this.onTap,
  });

  final NetWorthSummary summary;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    height: 28,
                    width: 28,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.show_chart_rounded,
                      size: 17,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('Net worth', style: theme.textTheme.bodySmall),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    displayInr(summary.netWorth, hidden: hidden),
                    style: theme.textTheme.displaySmall,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hidden
                    ? 'Assets and liabilities hidden'
                    : 'Assets ${formatInrCompact(summary.totalAssets)}  ·  '
                          'Liabilities ${formatInrCompact(summary.totalLiabilities)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewTile extends StatelessWidget {
  const _OverviewTile({
    required this.label,
    required this.value,
    required this.caption,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String value;
  final String caption;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    height: 26,
                    width: 26,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 16, color: color),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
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
