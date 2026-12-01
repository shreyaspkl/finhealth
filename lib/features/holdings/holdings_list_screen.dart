import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/categories.dart';
import '../../core/empty_state.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../domain/effective_value.dart';
import '../../domain/entry.dart';
import '../../domain/metal_rate.dart';
import '../../domain/returns.dart';
import '../../domain/staleness.dart';
import '../../domain/tags.dart';
import '../../state/providers.dart';
import '../common/masked_inr.dart';
import '../entry_form/entry_form_screen.dart';
import '../settings/metal_rates_sheet.dart';

enum _HoldingsSort {
  grouped('Default (grouped)'),
  valueHigh('Value high → low'),
  valueLow('Value low → high'),
  name('Name A–Z'),
  gain('Gain/loss ₹'),
  gainPercent('Gain/loss %'),
  recentlyUpdated('Recently updated');

  const _HoldingsSort(this.label);

  final String label;
}

class HoldingsListScreen extends ConsumerStatefulWidget {
  const HoldingsListScreen({super.key, this.initialType = EntryType.asset});

  final EntryType initialType;

  @override
  ConsumerState<HoldingsListScreen> createState() => _HoldingsListScreenState();
}

class _HoldingsListScreenState extends ConsumerState<HoldingsListScreen> {
  final _searchController = TextEditingController();

  late EntryType _type = widget.initialType;
  _HoldingsSort _sort = _HoldingsSort.grouped;
  bool _searching = false;
  String _query = '';
  OwnerTag? _ownerFilter;
  PurposeTag? _purposeFilter;
  bool _staleOnly = false;

  bool get _hasFilters =>
      _ownerFilter != null || _purposeFilter != null || _staleOnly;
  int get _filterCount =>
      (_ownerFilter == null ? 0 : 1) +
      (_purposeFilter == null ? 0 : 1) +
      (_staleOnly ? 1 : 0);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openForm({Entry? entry, EntryType? type}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EntryFormScreen(entry: entry, initialType: type ?? _type),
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

  void _clearFilters() {
    setState(() {
      _query = '';
      _searchController.clear();
      _searching = false;
      _ownerFilter = null;
      _purposeFilter = null;
      _staleOnly = false;
    });
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<_FilterResult>(
      context: context,
      useSafeArea: true,
      builder: (_) => _FiltersSheet(
        owner: _ownerFilter,
        purpose: _purposeFilter,
        staleOnly: _staleOnly,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _ownerFilter = result.owner;
      _purposeFilter = result.purpose;
      _staleOnly = result.staleOnly;
    });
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

  Future<void> _confirmValue(Entry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(entriesProvider.notifier).confirmValue(entry);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Marked as still correct.')),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not update this entry.')),
      );
    }
  }

  void _updateRate(Entry entry) {
    final metal = entry.category == Category.gold
        ? Metal.gold
        : entry.category == Category.silver
        ? Metal.silver
        : null;
    if (metal != null) showMetalRateSheet(context, metal);
  }

  List<Entry> _applyFilters(
    List<Entry> entries,
    List<MetalRate> rates,
    DateTime today,
  ) {
    final query = _query.trim().toLowerCase();
    return entries.where((entry) {
      if (_ownerFilter != null && entry.owner != _ownerFilter) return false;
      if (_purposeFilter != null && entry.purpose != _purposeFilter) {
        return false;
      }
      if (_staleOnly && !staleInfoFor(entry, rates, today: today).isStale) {
        return false;
      }
      if (query.isEmpty) return true;
      final haystack = [
        entry.name,
        entry.category.label,
        entry.notes ?? '',
        entry.owner?.label ?? '',
        entry.purpose?.label ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  List<Entry> _applySort(
    List<Entry> entries,
    Map<String, double> rates,
    DateTime today,
  ) {
    final result = [...entries];
    switch (_sort) {
      case _HoldingsSort.grouped:
        return result;
      case _HoldingsSort.valueHigh:
        result.sort(
          (a, b) => effectiveValue(
            b,
            rates,
            today: today,
          ).compareTo(effectiveValue(a, rates, today: today)),
        );
      case _HoldingsSort.valueLow:
        result.sort(
          (a, b) => effectiveValue(
            a,
            rates,
            today: today,
          ).compareTo(effectiveValue(b, rates, today: today)),
        );
      case _HoldingsSort.name:
        result.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case _HoldingsSort.gain:
        result.sort((a, b) {
          final left =
              effectiveGain(a, rates, today: today) ?? double.negativeInfinity;
          final right =
              effectiveGain(b, rates, today: today) ?? double.negativeInfinity;
          return right.compareTo(left);
        });
      case _HoldingsSort.gainPercent:
        result.sort((a, b) {
          final left =
              effectiveGainPercent(a, rates, today: today) ??
              double.negativeInfinity;
          final right =
              effectiveGainPercent(b, rates, today: today) ??
              double.negativeInfinity;
          return right.compareTo(left);
        });
      case _HoldingsSort.recentlyUpdated:
        result.sort((a, b) => b.valueUpdatedAt.compareTo(a.valueUpdatedAt));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entriesAsync = ref.watch(entriesProvider);
    final rates = ref.watch(ratesProvider).value ?? const <MetalRate>[];
    final rateMap = rateMapOf(rates);
    final today = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: theme.textTheme.titleMedium,
                decoration: const InputDecoration(
                  hintText: 'Search name, category or notes',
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
            : Text(
                widget.initialType == EntryType.asset
                    ? 'Assets'
                    : 'Liabilities',
              ),
        actions: [
          const PrivacyButton(),
          if (_searching)
            IconButton(
              onPressed: _toggleSearch,
              tooltip: 'Close search',
              icon: const Icon(Icons.close_rounded),
            )
          else ...[
            IconButton(
              onPressed: _toggleSearch,
              tooltip: 'Search',
              icon: const Icon(Icons.search_rounded),
            ),
            PopupMenuButton<_HoldingsSort>(
              tooltip: 'Sort',
              icon: const Icon(Icons.sort_rounded),
              onSelected: (value) => setState(() => _sort = value),
              itemBuilder: (context) => [
                for (final sort in _HoldingsSort.values)
                  CheckedPopupMenuItem(
                    value: sort,
                    checked: _sort == sort,
                    child: Text(sort.label),
                  ),
              ],
            ),
            IconButton(
              onPressed: _openFilters,
              tooltip: 'Filter',
              icon: Badge.count(
                count: _filterCount,
                isLabelVisible: _hasFilters,
                child: const Icon(Icons.filter_list_rounded),
              ),
            ),
            IconButton(
              onPressed: () => _openForm(),
              tooltip: 'Add ${_type.label.toLowerCase()}',
              icon: const Icon(Icons.add_rounded),
            ),
          ],
          const SizedBox(width: 4),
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
            if (_hasFilters)
              _ActiveFilters(
                owner: _ownerFilter,
                purpose: _purposeFilter,
                staleOnly: _staleOnly,
                onClearOwner: () => setState(() => _ownerFilter = null),
                onClearPurpose: () => setState(() => _purposeFilter = null),
                onClearStale: () => setState(() => _staleOnly = false),
              ),
            Expanded(
              child: entriesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) =>
                    _LoadError(onRetry: () => ref.invalidate(entriesProvider)),
                data: (entries) {
                  final typeEntries = entries
                      .where((entry) => entry.type == _type)
                      .toList();
                  final filtered = _applyFilters(typeEntries, rates, today);
                  final visible = _applySort(filtered, rateMap, today);

                  if (typeEntries.isEmpty) {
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
                  if (visible.isEmpty) {
                    return EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No matches',
                      message:
                          'Try a different search, or clear the owner, purpose '
                          'and stale filters.',
                      actionLabel: 'Clear filters',
                      onAction: _clearFilters,
                    );
                  }
                  return _sort == _HoldingsSort.grouped
                      ? _GroupedList(
                          entries: visible,
                          rates: rates,
                          rateMap: rateMap,
                          today: today,
                          onTap: (entry) => _openForm(entry: entry),
                          onDelete: _deleteEntry,
                          onConfirm: _confirmValue,
                          onUpdateRate: _updateRate,
                        )
                      : _FlatList(
                          entries: visible,
                          rates: rates,
                          rateMap: rateMap,
                          today: today,
                          onTap: (entry) => _openForm(entry: entry),
                          onDelete: _deleteEntry,
                          onConfirm: _confirmValue,
                          onUpdateRate: _updateRate,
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

class _FilterResult {
  const _FilterResult({
    required this.owner,
    required this.purpose,
    required this.staleOnly,
  });

  final OwnerTag? owner;
  final PurposeTag? purpose;
  final bool staleOnly;
}

class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({
    required this.owner,
    required this.purpose,
    required this.staleOnly,
  });

  final OwnerTag? owner;
  final PurposeTag? purpose;
  final bool staleOnly;

  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late OwnerTag? _owner = widget.owner;
  late PurposeTag? _purpose = widget.purpose;
  late bool _staleOnly = widget.staleOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Filter holdings', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          Text('Owner', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final owner in OwnerTag.values)
                ChoiceChip(
                  label: Text(owner.label),
                  selected: _owner == owner,
                  onSelected: (selected) =>
                      setState(() => _owner = selected ? owner : null),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Purpose', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final purpose in PurposeTag.values)
                ChoiceChip(
                  label: Text(purpose.label),
                  selected: _purpose == purpose,
                  onSelected: (selected) =>
                      setState(() => _purpose = selected ? purpose : null),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Only stale values'),
            subtitle: const Text('Not updated for 30+ days'),
            value: _staleOnly,
            onChanged: (value) => setState(() => _staleOnly = value),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  setState(() {
                    _owner = null;
                    _purpose = null;
                    _staleOnly = false;
                  });
                },
                child: const Text('Clear'),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.of(context).pop(
                  _FilterResult(
                    owner: _owner,
                    purpose: _purpose,
                    staleOnly: _staleOnly,
                  ),
                ),
                child: const Text('Apply filters'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActiveFilters extends StatelessWidget {
  const _ActiveFilters({
    required this.owner,
    required this.purpose,
    required this.staleOnly,
    required this.onClearOwner,
    required this.onClearPurpose,
    required this.onClearStale,
  });

  final OwnerTag? owner;
  final PurposeTag? purpose;
  final bool staleOnly;
  final VoidCallback onClearOwner;
  final VoidCallback onClearPurpose;
  final VoidCallback onClearStale;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (owner != null)
              InputChip(label: Text(owner!.label), onDeleted: onClearOwner),
            if (purpose != null)
              InputChip(label: Text(purpose!.label), onDeleted: onClearPurpose),
            if (staleOnly)
              InputChip(label: const Text('Stale'), onDeleted: onClearStale),
          ],
        ),
      ),
    );
  }
}

class _GroupedList extends StatelessWidget {
  const _GroupedList({
    required this.entries,
    required this.rates,
    required this.rateMap,
    required this.today,
    required this.onTap,
    required this.onDelete,
    required this.onConfirm,
    required this.onUpdateRate,
  });

  final List<Entry> entries;
  final List<MetalRate> rates;
  final Map<String, double> rateMap;
  final DateTime today;
  final ValueChanged<Entry> onTap;
  final ValueChanged<Entry> onDelete;
  final ValueChanged<Entry> onConfirm;
  final ValueChanged<Entry> onUpdateRate;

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
            rates: rates,
            rateMap: rateMap,
            today: today,
            onTap: onTap,
            onDelete: onDelete,
            onConfirm: onConfirm,
            onUpdateRate: onUpdateRate,
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

class _FlatList extends StatelessWidget {
  const _FlatList({
    required this.entries,
    required this.rates,
    required this.rateMap,
    required this.today,
    required this.onTap,
    required this.onDelete,
    required this.onConfirm,
    required this.onUpdateRate,
  });

  final List<Entry> entries;
  final List<MetalRate> rates;
  final Map<String, double> rateMap;
  final DateTime today;
  final ValueChanged<Entry> onTap;
  final ValueChanged<Entry> onDelete;
  final ValueChanged<Entry> onConfirm;
  final ValueChanged<Entry> onUpdateRate;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < entries.length; index++) ...[
                _EntryRow(
                  entry: entries[index],
                  rates: rates,
                  rateMap: rateMap,
                  today: today,
                  onTap: () => onTap(entries[index]),
                  onDelete: () => onDelete(entries[index]),
                  onConfirm: () => onConfirm(entries[index]),
                  onUpdateRate: () => onUpdateRate(entries[index]),
                ),
                if (index < entries.length - 1)
                  const Divider(height: 1, indent: 72),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.entries,
    required this.rates,
    required this.rateMap,
    required this.today,
    required this.onTap,
    required this.onDelete,
    required this.onConfirm,
    required this.onUpdateRate,
  });

  final CategoryGroup group;
  final List<Entry> entries;
  final List<MetalRate> rates;
  final Map<String, double> rateMap;
  final DateTime today;
  final ValueChanged<Entry> onTap;
  final ValueChanged<Entry> onDelete;
  final ValueChanged<Entry> onConfirm;
  final ValueChanged<Entry> onUpdateRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtotal = entries.fold<double>(
      0,
      (sum, entry) => sum + effectiveValue(entry, rateMap, today: today),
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
                MaskedInr(
                  subtotal,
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
              rates: rates,
              rateMap: rateMap,
              today: today,
              onTap: () => onTap(entries[index]),
              onDelete: () => onDelete(entries[index]),
              onConfirm: () => onConfirm(entries[index]),
              onUpdateRate: () => onUpdateRate(entries[index]),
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
    required this.rates,
    required this.rateMap,
    required this.today,
    required this.onTap,
    required this.onDelete,
    required this.onConfirm,
    required this.onUpdateRate,
  });

  final Entry entry;
  final List<MetalRate> rates;
  final Map<String, double> rateMap;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onConfirm;
  final VoidCallback onUpdateRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final value = effectiveValue(entry, rateMap, today: today);
    final gain = effectiveGain(entry, rateMap, today: today);
    final gainPercent = effectiveGainPercent(entry, rateMap, today: today);
    final invested = effectiveInvested(entry, today: today);
    final annualised =
        invested != null && invested > 0 && entry.startDate != null
        ? cagr(
            invested: invested,
            current: value,
            start: entry.startDate!,
            end: today,
          )
        : null;
    final stale = staleInfoFor(entry, rates, today: today);
    final rate = metalRateFor(entry, rates);
    final staleColor = theme.brightness == Brightness.dark
        ? const Color(0xFFFFC56B)
        : const Color(0xFFA15C00);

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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                            MaskedInr(
                              value,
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
                                _details(entry, rate),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            if (gain != null) ...[
                              const SizedBox(width: 8),
                              _GainChip(
                                gain: gain,
                                percent: gainPercent,
                                compact: compact,
                              ),
                              if (annualised != null && !compact) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '${formatPercent(annualised)} p.a.',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (stale.isStale) ...[
                              Icon(
                                Icons.schedule_rounded,
                                size: 13,
                                color: staleColor,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Expanded(
                              child: Text(
                                _updatedLabel(entry, stale),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: stale.isStale
                                      ? staleColor
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (stale.isStale)
                              TextButton(
                                onPressed: entry.valueMode == ValueMode.weight
                                    ? onUpdateRate
                                    : onConfirm,
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  minimumSize: const Size(0, 28),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  entry.valueMode == ValueMode.weight
                                      ? 'Update rate'
                                      : 'Still correct',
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
          ),
        );
      },
    );
  }

  String _updatedLabel(Entry entry, StaleInfo stale) {
    if (entry.valueMode == ValueMode.accrual) return 'Auto-calculated';
    final updated = stale.lastUpdated ?? entry.valueUpdatedAt;
    final label = relativeUpdated(updated, today);
    return 'Updated $label';
  }

  String _details(Entry entry, MetalRate? rate) {
    if (entry.category.isFixedDeposit || entry.category.isRecurringDeposit) {
      final rateText = entry.interestRate == null
          ? ''
          : '${_rate(entry.interestRate!)}%';
      final maturity = entry.maturityDate == null
          ? ''
          : 'matures ${formatShortDateWithYear(entry.maturityDate!)}';
      final parts = [rateText, maturity].where((part) => part.isNotEmpty);
      return parts.isEmpty ? entry.category.label : parts.join(' · ');
    }
    if (entry.category.isMetal) {
      final grams = entry.quantityGrams == null
          ? ''
          : '${formatAmountInput(entry.quantityGrams!)} g';
      final perGram = rate == null
          ? 'rate not set'
          : '${formatInr(rate.perGram)}/g';
      return grams.isEmpty ? perGram : '$grams · $perGram';
    }
    if (entry.category.isLoan) {
      final emi = entry.emi == null ? '' : 'EMI ${formatInr(entry.emi!)}';
      final payoff = entry.maturityDate == null
          ? ''
          : 'payoff ${formatShortDateWithYear(entry.maturityDate!)}';
      final parts = [emi, payoff].where((part) => part.isNotEmpty);
      return parts.isEmpty ? entry.category.label : parts.join(' · ');
    }
    return entry.category.label;
  }

  String _rate(double value) {
    final fixed = value.toStringAsFixed(2);
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }
}

class _GainChip extends StatelessWidget {
  const _GainChip({
    required this.gain,
    required this.percent,
    this.compact = false,
  });

  final double gain;
  final double? percent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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

    final label = percent == null
        ? formatSignedInr(gain)
        : compact
        ? formatPercent(percent!)
        : '${formatSignedInr(gain)} · ${formatPercent(percent!)}';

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
          MaskedLabel(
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
