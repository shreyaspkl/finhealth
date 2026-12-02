import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../domain/budget.dart';
import '../../state/providers.dart';
import '../common/masked_inr.dart';
import 'budget_item_screen.dart';

enum _BudgetMenu { thisMonth, nextMonth, deleteMonth }

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  BudgetKind _kind = BudgetKind.spent;

  Future<void> _editIncome(BudgetData data) async {
    final controller = TextEditingController(
      text: data.salary == 0 ? '' : formatAmountInput(data.salary),
    );
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Monthly income'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [IndianAmountInputFormatter()],
            decoration: const InputDecoration(
              labelText: 'Amount',
              hintText: 'e.g. take-home pay',
            ),
            validator: (value) {
              final amount = parseAmount(value ?? '');
              if (amount == null || amount < 0) {
                return 'Enter a valid amount.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.of(dialogContext).pop(true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await ref
          .read(budgetProvider.notifier)
          .setSalary(parseAmount(controller.text) ?? 0);
    }
    controller.dispose();
  }

  void _openItem({BudgetItem? item}) {
    final month = ref.read(selectedBudgetMonthProvider);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BudgetItemScreen(
          monthKey: budgetMonthKey(month),
          initialKind: item?.kind ?? _kind,
          item: item,
        ),
      ),
    );
  }

  Future<void> _deleteMonth(DateTime month) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${budgetMonthLabel(month)}?'),
        content: const Text(
          'This removes the income and every row for this month. Other months '
          'are not touched.',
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
    if (confirmed != true) return;
    await ref.read(budgetProvider.notifier).deleteMonth();
  }

  Future<void> _deleteItem(BudgetItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(budgetProvider.notifier).deleteItem(item.id);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Deleted "${item.label}"'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () =>
                  ref.read(budgetProvider.notifier).restoreItem(item),
            ),
          ),
        );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete this row.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final month = ref.watch(selectedBudgetMonthProvider);
    final dataAsync = ref.watch(budgetProvider);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final hidden = ref.watch(amountsHiddenProvider);
    final budgetData = dataAsync.value;
    final showFab = budgetData != null && budgetData.ofKind(_kind).isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Budget'),
        actions: [
          const PrivacyButton(),
          PopupMenuButton<_BudgetMenu>(
            tooltip: 'Budget actions',
            onSelected: (action) {
              switch (action) {
                case _BudgetMenu.thisMonth:
                  ref.read(budgetProvider.notifier).showMonth(currentMonth);
                case _BudgetMenu.nextMonth:
                  ref
                      .read(budgetProvider.notifier)
                      .showMonth(
                        DateTime(currentMonth.year, currentMonth.month + 1),
                      );
                case _BudgetMenu.deleteMonth:
                  _deleteMonth(month);
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _BudgetMenu.thisMonth,
                child: Text('Go to this month'),
              ),
              PopupMenuItem(
                value: _BudgetMenu.nextMonth,
                child: Text('Go to next month'),
              ),
              PopupMenuItem(
                value: _BudgetMenu.deleteMonth,
                child: Text('Delete this month'),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: showFab
          ? Semantics(
              label: _kind == BudgetKind.spent
                  ? 'Add expense row'
                  : 'Add planned row',
              button: true,
              child: FloatingActionButton.extended(
                onPressed: () => _openItem(),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  _kind == BudgetKind.spent ? 'Add expense' : 'Add planned',
                ),
              ),
            )
          : null,
      body: SafeArea(
        top: false,
        child: dataAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              _LoadError(onRetry: () => ref.invalidate(budgetProvider)),
          data: (data) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
            children: [
              Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: () =>
                        ref.read(budgetProvider.notifier).shiftMonth(-1),
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        budgetMonthLabel(month),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: () =>
                        ref.read(budgetProvider.notifier).shiftMonth(1),
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _SummaryCard(
                data: data,
                hidden: hidden,
                onEditIncome: () => _editIncome(data),
              ),
              const SizedBox(height: 18),
              _KindSwitch(
                selected: _kind,
                data: data,
                hidden: hidden,
                onChanged: (kind) => setState(() => _kind = kind),
              ),
              const SizedBox(height: 12),
              _ItemList(
                kind: _kind,
                items: data.ofKind(_kind),
                hidden: hidden,
                onAdd: () => _openItem(),
                onEdit: (item) => _openItem(item: item),
                onDelete: _deleteItem,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.data,
    required this.hidden,
    required this.onEditIncome,
  });

  final BudgetData data;
  final bool hidden;
  final VoidCallback onEditIncome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final committed = data.spent + data.planned;
    final ratio = data.salary > 0
        ? (committed / data.salary).clamp(0.0, 1.0)
        : 0.0;
    final over = data.isOverCommitted;
    final accent = over ? theme.colorScheme.error : theme.colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onEditIncome,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Monthly income',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 2),
                        MaskedInr(
                          data.salary,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: onEditIncome,
                    tooltip: 'Edit monthly income',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              over ? 'Over by' : 'Left this month',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: MaskedInr(
                  data.left.abs(),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Income − spent − planned',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KindSwitch extends StatelessWidget {
  const _KindSwitch({
    required this.selected,
    required this.data,
    required this.hidden,
    required this.onChanged,
  });

  final BudgetKind selected;
  final BudgetData data;
  final bool hidden;
  final ValueChanged<BudgetKind> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _KindCard(
            kind: BudgetKind.spent,
            total: data.spent,
            count: data.ofKind(BudgetKind.spent).length,
            selected: selected == BudgetKind.spent,
            hidden: hidden,
            onTap: () => onChanged(BudgetKind.spent),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _KindCard(
            kind: BudgetKind.planned,
            total: data.planned,
            count: data.ofKind(BudgetKind.planned).length,
            selected: selected == BudgetKind.planned,
            hidden: hidden,
            onTap: () => onChanged(BudgetKind.planned),
          ),
        ),
      ],
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.kind,
    required this.total,
    required this.count,
    required this.selected,
    required this.hidden,
    required this.onTap,
  });

  final BudgetKind kind;
  final double total;
  final int count;
  final bool selected;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spent = kind == BudgetKind.spent;
    final color = spent
        ? theme.colorScheme.primary
        : theme.colorScheme.tertiary;
    return Material(
      color: selected
          ? color.withValues(alpha: 0.14)
          : theme.colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? color
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    spent
                        ? Icons.receipt_long_outlined
                        : Icons.event_available_outlined,
                    size: 20,
                    color: color,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    kind.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: selected ? color : theme.colorScheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$count',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  displayInrCompact(total, hidden: hidden),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: selected ? color : theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemList extends StatelessWidget {
  const _ItemList({
    required this.kind,
    required this.items,
    required this.hidden,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetKind kind;
  final List<BudgetItem> items;
  final bool hidden;
  final VoidCallback onAdd;
  final void Function(BudgetItem item) onEdit;
  final void Function(BudgetItem item) onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spent = kind == BudgetKind.spent;
    final color = spent
        ? theme.colorScheme.primary
        : theme.colorScheme.tertiary;

    if (items.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
          child: Column(
            children: [
              Container(
                height: 48,
                width: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  spent
                      ? Icons.receipt_long_outlined
                      : Icons.event_available_outlined,
                  color: color,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                spent ? 'No spends yet' : 'Nothing planned yet',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                spent
                    ? 'Add what you have spent this month.'
                    : 'Add what the rest of your income is for.',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              Semantics(
                label: spent ? 'Add expense row' : 'Add planned row',
                button: true,
                excludeSemantics: true,
                child: FilledButton.tonalIcon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(spent ? 'Add expense' : 'Add planned'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            InkWell(
              onTap: () => onEdit(items[i]),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                child: Row(
                  children: [
                    Container(
                      height: 42,
                      width: 42,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        spent
                            ? Icons.receipt_long_outlined
                            : Icons.event_available_outlined,
                        size: 20,
                        color: color,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        items[i].label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      displayInr(items[i].amount, hidden: hidden),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    PopupMenuButton<_RowAction>(
                      tooltip: 'Row actions',
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onSelected: (action) {
                        switch (action) {
                          case _RowAction.edit:
                            onEdit(items[i]);
                          case _RowAction.delete:
                            onDelete(items[i]);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: _RowAction.edit,
                          child: Text('Edit'),
                        ),
                        PopupMenuItem(
                          value: _RowAction.delete,
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _RowAction { edit, delete }

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Could not load this month.'),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
