import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/formatters.dart';
import '../../domain/budget.dart';
import '../../state/providers.dart';

enum _BudgetMenu { thisMonth, nextMonth, deleteMonth }

class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  Future<void> _editSalary(
    BuildContext context,
    WidgetRef ref,
    BudgetData data,
  ) async {
    final controller = TextEditingController(
      text: data.salary == 0 ? '' : formatAmountInput(data.salary),
    );
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Salary this month'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [IndianAmountInputFormatter()],
            decoration: const InputDecoration(labelText: 'Take-home salary'),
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

  Future<void> _openItemSheet(
    BuildContext context,
    WidgetRef ref, {
    required String monthKey,
    required BudgetKind initialKind,
    BudgetItem? item,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          _ItemSheet(monthKey: monthKey, initialKind: initialKind, item: item),
    );
  }

  Future<void> _deleteMonth(
    BuildContext context,
    WidgetRef ref,
    DateTime month,
  ) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${budgetMonthLabel(month)}?'),
        content: const Text(
          'This removes the salary and every row for this month. Other '
          'months are not touched.',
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final month = ref.watch(selectedBudgetMonthProvider);
    final dataAsync = ref.watch(budgetProvider);
    final monthKey = budgetMonthKey(month);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final isFuture =
        month.year > currentMonth.year ||
        (month.year == currentMonth.year && month.month > currentMonth.month);
    final defaultKind = isFuture ? BudgetKind.planned : BudgetKind.spent;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Budget'),
        actions: [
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
                  _deleteMonth(context, ref, month);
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
      body: SafeArea(
        top: false,
        child: dataAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              _LoadError(onRetry: () => ref.invalidate(budgetProvider)),
          data: (data) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () =>
                        ref.read(budgetProvider.notifier).shiftMonth(-1),
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        budgetMonthLabel(month),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () =>
                        ref.read(budgetProvider.notifier).shiftMonth(1),
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              _SummaryCard(
                data: data,
                onEditSalary: () => _editSalary(context, ref, data),
              ),
              const SizedBox(height: 18),
              _Section(
                kind: BudgetKind.spent,
                total: data.spent,
                items: data.ofKind(BudgetKind.spent),
                emptyHint: 'Nothing spent yet. Add what you spent this month.',
                onAdd: () => _openItemSheet(
                  context,
                  ref,
                  monthKey: monthKey,
                  initialKind: defaultKind,
                ),
                onEdit: (item) => _openItemSheet(
                  context,
                  ref,
                  monthKey: monthKey,
                  initialKind: item.kind,
                  item: item,
                ),
                onDelete: (item) => _deleteItem(context, ref, item),
              ),
              const SizedBox(height: 18),
              _Section(
                kind: BudgetKind.planned,
                total: data.planned,
                items: data.ofKind(BudgetKind.planned),
                emptyHint: 'Nothing planned yet. Add where the rest will go.',
                onAdd: () => _openItemSheet(
                  context,
                  ref,
                  monthKey: monthKey,
                  initialKind: defaultKind,
                ),
                onEdit: (item) => _openItemSheet(
                  context,
                  ref,
                  monthKey: monthKey,
                  initialKind: item.kind,
                  item: item,
                ),
                onDelete: (item) => _deleteItem(context, ref, item),
              ),
              const SizedBox(height: 10),
              Text(
                'Budget rows stay here; they are not added to holdings or net '
                'worth.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteItem(
    BuildContext context,
    WidgetRef ref,
    BudgetItem item,
  ) async {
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
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data, required this.onEditSalary});

  final BudgetData data;
  final VoidCallback onEditSalary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final committed = data.spent + data.planned;
    final ratio = data.salary > 0
        ? (committed / data.salary).clamp(0.0, 1.0)
        : 0.0;
    final over = data.isOverCommitted;
    final leftColor = over
        ? theme.colorScheme.error
        : theme.colorScheme.onSurface;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Salary', style: theme.textTheme.bodySmall),
                ),
                Text(
                  formatInr(data.salary),
                  style: theme.textTheme.titleMedium,
                ),
                IconButton(
                  onPressed: onEditSalary,
                  tooltip: 'Edit salary',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _Stat(
                    label: 'Spent',
                    value: data.spent,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Expanded(
                  child: _Stat(
                    label: 'Planned',
                    value: data.planned,
                    color: theme.colorScheme.onSurface,
                    alignEnd: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                color: over
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  over ? 'Over by' : 'Left',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(width: 6),
                Text(
                  formatInr(data.left.abs()),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: leftColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (data.salary == 0)
                  Text('Set your salary', style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.color,
    this.alignEnd = false,
  });

  final String label;
  final double value;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            formatInr(value),
            style: theme.textTheme.titleLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.kind,
    required this.total,
    required this.items,
    required this.emptyHint,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetKind kind;
  final double total;
  final List<BudgetItem> items;
  final String emptyHint;
  final VoidCallback onAdd;
  final void Function(BudgetItem item) onEdit;
  final void Function(BudgetItem item) onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = kind == BudgetKind.planned;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              kind.label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatInr(total),
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('Add'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Text(emptyHint, style: theme.textTheme.bodySmall),
          )
        else
          Card(
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _BudgetRow(
                    item: items[i],
                    muted: muted,
                    onEdit: () => onEdit(items[i]),
                    onDelete: () => onDelete(items[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({
    required this.item,
    required this.muted,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetItem item;
  final bool muted;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onEdit,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: muted
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatInr(item.amount),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            PopupMenuButton<_RowAction>(
              tooltip: 'Row actions',
              icon: Icon(
                Icons.more_vert_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onSelected: (action) {
                switch (action) {
                  case _RowAction.edit:
                    onEdit();
                  case _RowAction.delete:
                    onDelete();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: _RowAction.edit, child: Text('Edit')),
                PopupMenuItem(value: _RowAction.delete, child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _RowAction { edit, delete }

class _ItemSheet extends ConsumerStatefulWidget {
  const _ItemSheet({
    required this.monthKey,
    required this.initialKind,
    this.item,
  });

  final String monthKey;
  final BudgetKind initialKind;
  final BudgetItem? item;

  @override
  ConsumerState<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<_ItemSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _label = TextEditingController(
    text: widget.item?.label ?? '',
  );
  late final TextEditingController _amount = TextEditingController(
    text: widget.item == null ? '' : formatAmountInput(widget.item!.amount),
  );
  late BudgetKind _kind = widget.item?.kind ?? widget.initialKind;
  bool _saving = false;

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final notifier = ref.read(budgetProvider.notifier);
    final amount = parseAmount(_amount.text) ?? 0;
    final label = _label.text.trim();
    try {
      if (widget.item == null) {
        await notifier.addItem(
          BudgetItem(
            id: const Uuid().v4(),
            month: widget.monthKey,
            kind: _kind,
            label: label,
            amount: amount,
            createdAt: DateTime.now(),
          ),
        );
      } else {
        await notifier.updateItem(
          widget.item!.copyWith(kind: _kind, label: label, amount: amount),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not save this row.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    // Bottom sheets are anchored to the bottom edge, so the keyboard inset has
    // to be applied here. The scroll view keeps the focused field reachable;
    // without it the fields were pushed above the top of the screen.
    final maxHeight =
        (media.size.height - media.viewInsets.bottom - media.padding.top - 32)
            .clamp(280.0, media.size.height);
    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        widget.item == null
                            ? 'Add budget row'
                            : 'Edit budget row',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16),
                      SegmentedButton<BudgetKind>(
                        segments: const [
                          ButtonSegment(
                            value: BudgetKind.spent,
                            label: Text('Spent'),
                            icon: Icon(Icons.receipt_long_outlined),
                          ),
                          ButtonSegment(
                            value: BudgetKind.planned,
                            label: Text('Planned'),
                            icon: Icon(Icons.event_outlined),
                          ),
                        ],
                        selected: {_kind},
                        showSelectedIcon: false,
                        expandedInsets: EdgeInsets.zero,
                        onSelectionChanged: (selection) {
                          setState(() => _kind = selection.first);
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _label,
                        autofocus: widget.item == null,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'What was it for?',
                          hintText: 'e.g. groceries, rent, petrol',
                        ),
                        validator: (value) {
                          if ((value ?? '').trim().isEmpty) {
                            return 'Add a description.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _amount,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: const [IndianAmountInputFormatter()],
                        decoration: const InputDecoration(labelText: 'Amount'),
                        validator: (value) {
                          final amount = parseAmount(value ?? '');
                          if (amount == null || amount <= 0) {
                            return 'Enter an amount above zero.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Save row'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
