import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/categories.dart';
import '../../core/empty_state.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../domain/entry.dart';
import '../../state/providers.dart';
import '../entry_form/entry_form_screen.dart';

class HoldingsScreen extends ConsumerStatefulWidget {
  const HoldingsScreen({super.key});

  @override
  ConsumerState<HoldingsScreen> createState() => _HoldingsScreenState();
}

class _HoldingsScreenState extends ConsumerState<HoldingsScreen> {
  EntryType _type = EntryType.asset;

  void _openForm({Entry? entry, EntryType? type}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EntryFormScreen(entry: entry, initialType: type ?? _type),
      ),
    );
  }

  Future<void> _deleteEntry(Entry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(entriesProvider.notifier).delete(entry.id);
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Deleted "${entry.name}"'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => _undoDelete(entry),
            ),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete this entry.')),
      );
    }
  }

  Future<void> _undoDelete(Entry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(entriesProvider.notifier).restore(entry);
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not restore this entry.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(entriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Holdings'),
        actions: [
          IconButton(
            onPressed: () => _openForm(),
            tooltip: 'Add ${_type.label.toLowerCase()}',
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: SegmentedButton<EntryType>(
                segments: const [
                  ButtonSegment(
                    value: EntryType.asset,
                    label: Text('Assets'),
                    icon: Icon(Icons.trending_up_rounded),
                  ),
                  ButtonSegment(
                    value: EntryType.liability,
                    label: Text('Liabilities'),
                    icon: Icon(Icons.trending_down_rounded),
                  ),
                ],
                selected: {_type},
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                onSelectionChanged: (selection) {
                  setState(() => _type = selection.first);
                },
              ),
            ),
            Expanded(
              child: entriesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) =>
                    _LoadError(onRetry: () => ref.invalidate(entriesProvider)),
                data: (entries) {
                  final filtered = entries
                      .where((entry) => entry.type == _type)
                      .toList();
                  if (filtered.isEmpty) {
                    return EmptyState(
                      icon: _type == EntryType.asset
                          ? Icons.account_balance_wallet_outlined
                          : Icons.receipt_long_outlined,
                      title: _type == EntryType.asset
                          ? 'No assets yet'
                          : 'No liabilities yet',
                      message: _type == EntryType.asset
                          ? 'Add cash, investments, property and more to build your net worth.'
                          : 'Add loans or credit card balances to see your true net worth.',
                      actionLabel: _type == EntryType.asset
                          ? 'Add asset'
                          : 'Add liability',
                      onAction: () => _openForm(type: _type),
                    );
                  }
                  return _GroupedList(
                    entries: filtered,
                    onTap: (entry) => _openForm(entry: entry),
                    onDelete: _deleteEntry,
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

class _GroupedList extends StatelessWidget {
  const _GroupedList({
    required this.entries,
    required this.onTap,
    required this.onDelete,
  });

  final List<Entry> entries;
  final ValueChanged<Entry> onTap;
  final ValueChanged<Entry> onDelete;

  @override
  Widget build(BuildContext context) {
    final groups = <CategoryGroup, List<Entry>>{};
    for (final entry in entries) {
      groups.putIfAbsent(entry.category.group, () => []).add(entry);
    }
    final orderedGroups = CategoryGroup.values
        .where((group) => groups.containsKey(group))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        for (final group in orderedGroups) ...[
          _GroupCard(
            group: group,
            entries: groups[group]!,
            onTap: onTap,
            onDelete: onDelete,
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.entries,
    required this.onTap,
    required this.onDelete,
  });

  final CategoryGroup group;
  final List<Entry> entries;
  final ValueChanged<Entry> onTap;
  final ValueChanged<Entry> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtotal = entries.fold<double>(
      0,
      (sum, entry) => sum + entry.currentValue,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    group.label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  formatInr(subtotal),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          for (var index = 0; index < entries.length; index++) ...[
            _EntryRow(
              entry: entries[index],
              onTap: () => onTap(entries[index]),
              onDelete: () => onDelete(entries[index]),
            ),
            if (index < entries.length - 1)
              const Divider(height: 1, indent: 72),
          ],
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.onTap,
    required this.onDelete,
  });

  final Entry entry;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 340;
        return Dismissible(
          key: ValueKey(entry.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: scheme.error,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 22),
            child: Icon(Icons.delete_outline_rounded, color: scheme.onError),
          ),
          onDismissed: (_) => onDelete(),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Container(
                    height: 40,
                    width: 40,
                    decoration: BoxDecoration(
                      color: entry.category.color.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      entry.category.icon,
                      size: 21,
                      color: entry.category.color,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatInr(entry.currentValue),
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.category.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            if (entry.gain != null) ...[
                              const SizedBox(width: 8),
                              _GainChip(entry: entry, compact: compact),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GainChip extends StatelessWidget {
  const _GainChip({required this.entry, this.compact = false});

  final Entry entry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gain = entry.gain!;
    final percent = entry.gainPercent;
    final brightness = theme.brightness;

    final Color color;
    final IconData icon;
    if (gain > 0) {
      color = AppTheme.gainColor(brightness);
      icon = Icons.arrow_upward_rounded;
    } else if (gain < 0) {
      color = AppTheme.lossColor(brightness);
      icon = Icons.arrow_downward_rounded;
    } else {
      color = theme.colorScheme.onSurfaceVariant;
      icon = Icons.remove_rounded;
    }

    final String label;
    if (percent == null) {
      label = formatSignedInr(gain);
    } else if (compact) {
      label = formatPercent(percent);
    } else {
      label = '${formatSignedInr(gain)} · ${formatPercent(percent)}';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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
          const Text('Could not load your holdings.'),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}
