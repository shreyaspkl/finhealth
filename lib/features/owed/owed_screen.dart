import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/empty_state.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../domain/owed.dart';
import '../../state/providers.dart';
import '../common/masked_inr.dart';
import 'owed_form_screen.dart';

enum _OwedSort {
  newest('Newest first'),
  amount('Amount high → low'),
  party('Party A–Z'),
  due('Due soonest');

  const _OwedSort(this.label);

  final String label;
}

class OwedScreen extends ConsumerStatefulWidget {
  const OwedScreen({super.key});

  @override
  ConsumerState<OwedScreen> createState() => _OwedScreenState();
}

class _OwedScreenState extends ConsumerState<OwedScreen> {
  final _searchController = TextEditingController();

  OwedDirection _direction = OwedDirection.receivable;
  _OwedSort _sort = _OwedSort.newest;
  bool _searching = false;
  bool _showSettled = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openForm({Owed? item}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            OwedFormScreen(item: item, initialDirection: _direction),
      ),
    );
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _query = '';
        _searchController.clear();
      }
    });
  }

  Future<void> _delete(Owed item) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(owedProvider.notifier).delete(item.id);
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Deleted "${item.party}" record'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => _undoDelete(item),
            ),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete this record.')),
      );
    }
  }

  Future<void> _undoDelete(Owed item) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(owedProvider.notifier).restore(item);
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not restore this record.')),
      );
    }
  }

  Future<void> _setSettled(Owed item, bool settled) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(owedProvider.notifier).setSettled(item, settled);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(settled ? 'Marked as settled.' : 'Moved back to open.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not update this record.')),
      );
    }
  }

  Future<void> _recordPayment(Owed item) async {
    final amount = await showDialog<double>(
      context: context,
      builder: (_) => _PaymentDialog(item: item),
    );
    if (amount == null || amount <= 0 || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(owedProvider.notifier).recordPayment(item, amount);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Recorded ${formatInr(amount)} paid.')),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not record this payment.')),
      );
    }
  }

  List<Owed> _filtered(List<Owed> items) {
    final query = _query.trim().toLowerCase();
    return items.where((item) {
      if (item.direction != _direction) return false;
      if (query.isEmpty) return true;
      final note = item.note?.toLowerCase() ?? '';
      return item.party.toLowerCase().contains(query) || note.contains(query);
    }).toList();
  }

  void _sortGroups(List<OwedParty> groups) {
    switch (_sort) {
      case _OwedSort.newest:
        groups.sort((a, b) {
          final left = a.items
              .map((item) => item.createdAt)
              .reduce((x, y) => x.isAfter(y) ? x : y);
          final right = b.items
              .map((item) => item.createdAt)
              .reduce((x, y) => x.isAfter(y) ? x : y);
          return right.compareTo(left);
        });
      case _OwedSort.amount:
        groups.sort((a, b) => b.total.compareTo(a.total));
      case _OwedSort.party:
        groups.sort(
          (a, b) => a.party.toLowerCase().compareTo(b.party.toLowerCase()),
        );
      case _OwedSort.due:
        groups.sort((a, b) {
          final left = a.nextDue?.dueDate ?? DateTime(9999);
          final right = b.nextDue?.dueDate ?? DateTime(9999);
          return left.compareTo(right);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final owedAsync = ref.watch(owedProvider);
    final totals = ref.watch(owedTotalsProvider);
    final today = dateOnly(DateTime.now());

    final all = owedAsync.value ?? const <Owed>[];
    final directionCount = all.where((item) => item.direction == _direction);
    final visible = _filtered(all);
    final groups = groupOwedByParty(visible, _direction);
    _sortGroups(groups);
    final settled = visible.where((item) => item.isSettled).toList()
      ..sort((a, b) {
        final left = a.settledAt ?? a.createdAt;
        final right = b.settledAt ?? b.createdAt;
        return right.compareTo(left);
      });

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: theme.textTheme.titleMedium,
                decoration: const InputDecoration(
                  hintText: 'Search person or description',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (value) => setState(() => _query = value),
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
              )
            : const Text('Owed'),
        actions: [
          if (_searching)
            IconButton(
              onPressed: _toggleSearch,
              tooltip: 'Close search',
              icon: const Icon(Icons.close_rounded),
            )
          else ...[
            const PrivacyButton(),
            IconButton(
              onPressed: _toggleSearch,
              tooltip: 'Search',
              icon: const Icon(Icons.search_rounded),
            ),
            PopupMenuButton<_OwedSort>(
              tooltip: 'Sort',
              icon: const Icon(Icons.sort_rounded),
              onSelected: (value) => setState(() => _sort = value),
              itemBuilder: (context) => [
                for (final sort in _OwedSort.values)
                  CheckedPopupMenuItem(
                    value: sort,
                    checked: _sort == sort,
                    child: Text(sort.label),
                  ),
              ],
            ),
          ],
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: SegmentedButton<OwedDirection>(
                segments: const [
                  ButtonSegment(
                    value: OwedDirection.receivable,
                    label: Text('I will get'),
                    icon: Icon(Icons.south_west_rounded),
                  ),
                  ButtonSegment(
                    value: OwedDirection.payable,
                    label: Text('I need to pay'),
                    icon: Icon(Icons.north_east_rounded),
                  ),
                ],
                selected: {_direction},
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                onSelectionChanged: (selection) {
                  setState(() => _direction = selection.first);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _SummaryCard(totals: totals),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                children: [
                  FilterChip(
                    label: Text(
                      totals.settled == 0
                          ? 'Show settled'
                          : 'Show settled (${totals.settled})',
                    ),
                    selected: _showSettled,
                    onSelected: (value) => setState(() => _showSettled = value),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                  ),
                  const Spacer(),
                  Text(
                    '${directionCount.length} record'
                    '${directionCount.length == 1 ? '' : 's'}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Expanded(
              child: owedAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) =>
                    _LoadError(onRetry: () => ref.invalidate(owedProvider)),
                data: (_) {
                  if (directionCount.isEmpty) {
                    return EmptyState(
                      icon: Icons.handshake_outlined,
                      title: _direction == OwedDirection.receivable
                          ? 'Nothing to get yet'
                          : 'Nothing to pay yet',
                      message:
                          'Track money you lend or borrow with a name and a '
                          'short description. It stays separate from your net '
                          'worth.',
                      actionLabel: _direction == OwedDirection.receivable
                          ? 'Add money to get'
                          : 'Add a payment',
                      onAction: () => _openForm(),
                    );
                  }
                  if (groups.isEmpty && settled.isEmpty) {
                    return EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No matches',
                      message: 'Try a different name or description.',
                      actionLabel: 'Clear search',
                      onAction: _toggleSearch,
                    );
                  }
                  if (groups.isEmpty && !_showSettled) {
                    return EmptyState(
                      icon: Icons.check_circle_outline_rounded,
                      title: 'All settled up',
                      message: 'Every record in this direction is settled.',
                      actionLabel: 'Show settled',
                      onAction: () => setState(() => _showSettled = true),
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 120),
                    children: [
                      for (final group in groups)
                        _PartyGroup(
                          group: group,
                          today: today,
                          onEdit: (item) => _openForm(item: item),
                          onDelete: _delete,
                          onSettle: _setSettled,
                          onPayment: _recordPayment,
                        ),
                      if (_showSettled && settled.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Settled',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final item in settled)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _SettledTile(
                              item: item,
                              onEdit: () => _openForm(item: item),
                              onDelete: () => _delete(item),
                              onReopen: () => _setSettled(item, false),
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends ConsumerWidget {
  const _SummaryCard({required this.totals});

  final OwedTotals totals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hidden = ref.watch(amountsHiddenProvider);
    final gain = AppTheme.gainColor(theme.brightness);
    final loss = AppTheme.lossColor(theme.brightness);
    final net = totals.net;
    final netLabel = net == 0
        ? 'Settled up'
        : net > 0
        ? '${displayInr(net, hidden: hidden)} to receive'
        : '${displayInr(net.abs(), hidden: hidden)} to pay';

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _TotalColumn(
                    label: 'I will get',
                    value: totals.receivable,
                    color: gain,
                  ),
                ),
                Container(
                  width: 1,
                  height: 38,
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.6,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _TotalColumn(
                    label: 'I need to pay',
                    value: totals.payable,
                    color: loss,
                    alignEnd: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Net · $netLabel', style: theme.textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalColumn extends StatelessWidget {
  const _TotalColumn({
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
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: MaskedInr(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              color: value == 0 ? theme.colorScheme.onSurface : color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _PartyGroup extends StatelessWidget {
  const _PartyGroup({
    required this.group,
    required this.today,
    required this.onEdit,
    required this.onDelete,
    required this.onSettle,
    required this.onPayment,
  });

  final OwedParty group;
  final DateTime today;
  final void Function(Owed item) onEdit;
  final void Function(Owed item) onDelete;
  final void Function(Owed item, bool settled) onSettle;
  final void Function(Owed item) onPayment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final receivable = group.direction == OwedDirection.receivable;
    final color = receivable
        ? AppTheme.gainColor(theme.brightness)
        : AppTheme.lossColor(theme.brightness);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    group.party,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const SizedBox(width: 8),
                MaskedInr(
                  group.total,
                  style: theme.textTheme.titleSmall?.copyWith(color: color),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          for (final item in group.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _OwedTile(
                item: item,
                today: today,
                onEdit: () => onEdit(item),
                onDelete: () => onDelete(item),
                onSettle: (settled) => onSettle(item, settled),
                onPayment: () => onPayment(item),
              ),
            ),
        ],
      ),
    );
  }
}

class _OwedTile extends StatelessWidget {
  const _OwedTile({
    required this.item,
    required this.today,
    required this.onEdit,
    required this.onDelete,
    required this.onSettle,
    required this.onPayment,
  });

  final Owed item;
  final DateTime today;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final void Function(bool settled) onSettle;
  final VoidCallback onPayment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final receivable = item.isReceivable;
    final color = receivable
        ? AppTheme.gainColor(theme.brightness)
        : AppTheme.lossColor(theme.brightness);
    final due = _dueLabel(context, item, today);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                label: receivable ? 'You will get' : 'You need to pay',
                child: Container(
                  height: 38,
                  width: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    receivable
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    size: 18,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.note ?? 'No description',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: item.note == null
                            ? theme.colorScheme.onSurfaceVariant
                            : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ?due,
                        if (item.paidAmount > 0)
                          MaskedLabel(
                            'Paid ${formatInr(item.paidAmount)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        Text(
                          'Added ${formatShortDate(item.createdAt)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MaskedInr(
                    item.balance,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (item.paidAmount > 0)
                    MaskedLabel(
                      'of ${formatInr(item.amount)}',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
              PopupMenuButton<_TileAction>(
                tooltip: 'Record actions',
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onSelected: (action) {
                  switch (action) {
                    case _TileAction.edit:
                      onEdit();
                    case _TileAction.payment:
                      onPayment();
                    case _TileAction.settle:
                      onSettle(true);
                    case _TileAction.delete:
                      onDelete();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: _TileAction.edit,
                    child: Text('Edit'),
                  ),
                  if (item.balance > 0)
                    const PopupMenuItem(
                      value: _TileAction.payment,
                      child: Text('Record payment'),
                    ),
                  const PopupMenuItem(
                    value: _TileAction.settle,
                    child: Text('Mark settled'),
                  ),
                  const PopupMenuItem(
                    value: _TileAction.delete,
                    child: Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _dueLabel(BuildContext context, Owed item, DateTime today) {
    final dueDate = item.dueDate;
    if (dueDate == null) return null;
    final theme = Theme.of(context);
    final days = item.daysUntilDue(today) ?? 0;
    final overdue = days < 0;
    final soon = days >= 0 && days <= 7;
    final color = overdue
        ? theme.colorScheme.error
        : soon
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final label = overdue
        ? 'Overdue ${days.abs()}d'
        : days == 0
        ? 'Due today'
        : days == 1
        ? 'Due tomorrow'
        : 'Due in ${days}d';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          overdue ? Icons.warning_amber_rounded : Icons.event_outlined,
          size: 14,
          color: color,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 4),
        Text(formatShortDate(dueDate), style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _SettledTile extends StatelessWidget {
  const _SettledTile({
    required this.item,
    required this.onEdit,
    required this.onDelete,
    required this.onReopen,
  });

  final Owed item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onReopen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        onTap: onEdit,
        leading: Icon(
          Icons.check_circle_outline_rounded,
          color: theme.colorScheme.primary,
        ),
        title: Text(item.party, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            ?item.note,
            'Settled ${formatShortDate(item.settledAt ?? item.createdAt)}',
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: PopupMenuButton<_SettledAction>(
          tooltip: 'Settled actions',
          onSelected: (action) {
            switch (action) {
              case _SettledAction.reopen:
                onReopen();
              case _SettledAction.edit:
                onEdit();
              case _SettledAction.delete:
                onDelete();
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(
              value: _SettledAction.reopen,
              child: Text('Move back to open'),
            ),
            PopupMenuItem(value: _SettledAction.edit, child: Text('Edit')),
            PopupMenuItem(value: _SettledAction.delete, child: Text('Delete')),
          ],
        ),
      ),
    );
  }
}

enum _TileAction { edit, payment, settle, delete }

enum _SettledAction { reopen, edit, delete }

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.item});

  final Owed item;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: formatAmountInput(widget.item.balance),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record payment'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.item.party} · balance ${formatInr(widget.item.balance)}',
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: const [IndianAmountInputFormatter()],
              decoration: const InputDecoration(labelText: 'Amount paid'),
              validator: (value) {
                final parsed = parseAmount(value ?? '');
                if (parsed == null || parsed <= 0) {
                  return 'Enter an amount above zero.';
                }
                if (parsed > widget.item.balance + 0.005) {
                  return 'That is more than the balance.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(parseAmount(_controller.text));
          },
          child: const Text('Save'),
        ),
      ],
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
          const Text('Could not load the owed ledger.'),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
