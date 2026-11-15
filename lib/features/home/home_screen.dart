import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/platform_features.dart';
import '../../domain/net_worth_summary.dart';
import '../../domain/snapshot.dart';
import '../../state/providers.dart';
import '../entry_form/entry_form_screen.dart';
import '../settings/backup_actions.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _openForm(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const EntryFormScreen()));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entriesAsync = ref.watch(entriesProvider);
    final summary = ref.watch(netWorthSummaryProvider);
    final allocation = ref.watch(allocationProvider);
    final snapshots = ref.watch(snapshotsProvider).value ?? const <Snapshot>[];
    final lastBackup = ref.watch(appSettingsProvider).value?.lastBackupAt;

    return Scaffold(
      appBar: AppBar(title: const Text('FinHealth')),
      floatingActionButton: MediaQuery.sizeOf(context).width < 340
          ? FloatingActionButton(
              onPressed: () => _openForm(context),
              tooltip: 'Add',
              child: const Icon(Icons.add_rounded),
            )
          : FloatingActionButton.extended(
              onPressed: () => _openForm(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            ),
      body: SafeArea(
        top: false,
        child: entriesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              _LoadError(onRetry: () => ref.invalidate(entriesProvider)),
          data: (entries) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
            children: [
              _NetWorthHero(summary: summary, isEmpty: entries.isEmpty),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Assets',
                      value: summary.totalAssets,
                      icon: Icons.trending_up_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      label: 'Liabilities',
                      value: summary.totalLiabilities,
                      icon: Icons.trending_down_rounded,
                      color: Theme.of(context).colorScheme.error,
                    ),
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
              const SizedBox(height: 22),
              _SectionCard(
                title: 'Net worth trend',
                subtitle: snapshots.length >= 2
                    ? 'Since ${formatShortDate(snapshots.first.date)}'
                    : null,
                child: snapshots.length < 2
                    ? const _ChartEmptyState(
                        icon: Icons.show_chart_rounded,
                        title: 'Not enough history yet',
                        message: 'Keep your entries updated and your trend will build here.',
                      )
                    : SizedBox(
                        height: 200,
                        child: _NetWorthTrendChart(snapshots: snapshots),
                      ),
              ),
              const SizedBox(height: 16),
              _SectionCard(
                title: 'Allocation',
                subtitle: allocation.isEmpty ? null : 'By asset group',
                child: allocation.isEmpty
                    ? const _ChartEmptyState(
                        icon: Icons.pie_chart_outline_rounded,
                        title: 'No assets to show',
                        message: 'Add an asset to see how your money is spread across groups.',
                      )
                    : _AllocationChart(
                        allocation: allocation,
                        totalAssets: summary.totalAssets,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NetWorthHero extends StatelessWidget {
  const _NetWorthHero({required this.summary, required this.isEmpty});

  final NetWorthSummary summary;
  final bool isEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = this.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        Text('Net worth', style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatInr(summary.netWorth),
              style: theme.textTheme.displaySmall,
            ),
          ),
        ),
        if (isEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Add your first asset or liability to get started.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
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

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final double value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Text(label, style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatInrCompact(value),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _ChartEmptyState extends StatelessWidget {
  const _ChartEmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 150,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              message,
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _NetWorthTrendChart extends StatelessWidget {
  const _NetWorthTrendChart({required this.snapshots});

  final List<Snapshot> snapshots;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final points = snapshots.length > 30
        ? snapshots.sublist(snapshots.length - 30)
        : snapshots;

    final values = points.map((snapshot) => snapshot.netWorth).toList();
    var dataMin = values.reduce(math.min);
    var dataMax = values.reduce(math.max);
    if (dataMax == dataMin) {
      final padding = dataMax.abs() * 0.05 + 1000;
      dataMin -= padding;
      dataMax += padding;
    } else {
      final padding = (dataMax - dataMin) * 0.15;
      dataMin -= padding;
      dataMax += padding;
    }
    final interval = _niceInterval((dataMax - dataMin) / 3);
    final minY = (dataMin / interval).floorToDouble() * interval;
    final maxY = (dataMax / interval).ceilToDouble() * interval;

    final labelIndices = <int>{
      0,
      ((points.length - 1) * 0.34).round(),
      ((points.length - 1) * 0.67).round(),
      points.length - 1,
    };

    final spots = [
      for (var index = 0; index < points.length; index++)
        FlSpot(index.toDouble(), points[index].netWorth),
    ];

    return LineChart(
      LineChartData(
        minX: -1.5,
        maxX: (points.length - 1).toDouble() + 1.5,
        minY: minY,
        maxY: maxY,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: interval,
          getDrawingHorizontalLine: (value) => FlLine(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 46,
              interval: interval,
              minIncluded: true,
              maxIncluded: false,
              getTitlesWidget: (value, meta) => Text(
                formatInrCompact(value),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 1,
              minIncluded: true,
              maxIncluded: true,
              getTitlesWidget: (value, meta) {
                final index = value.round();
                if (!labelIndices.contains(index)) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    monthLabel(points[index].date),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => scheme.inverseSurface,
            tooltipBorderRadius: BorderRadius.circular(10),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            getTooltipItems: (touchedSpots) {
              return [
                for (final spot in touchedSpots)
                  LineTooltipItem(
                    '${formatShortDate(points[spot.x.round()].date)}\n'
                    '${formatInr(spot.y)}',
                    TextStyle(
                      color: scheme.onInverseSurface,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ];
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.2,
            preventCurveOverShooting: true,
            color: scheme.primary,
            barWidth: 2.5,
            dotData: FlDotData(show: points.length <= 10),
            belowBarData: BarAreaData(
              show: true,
              color: scheme.primary.withValues(alpha: 0.07),
            ),
          ),
        ],
      ),
    );
  }
}

class _AllocationChart extends StatelessWidget {
  const _AllocationChart({required this.allocation, required this.totalAssets});

  final List<AllocationSlice> allocation;
  final double totalAssets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        SizedBox(
          height: 168,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  startDegreeOffset: -90,
                  sectionsSpace: 2,
                  centerSpaceRadius: 44,
                  pieTouchData: PieTouchData(enabled: false),
                  sections: [
                    for (final slice in allocation)
                      PieChartSectionData(
                        value: slice.amount,
                        color: slice.group.color,
                        radius: 34,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Assets', style: theme.textTheme.labelSmall),
                  const SizedBox(height: 2),
                  Text(
                    formatInrCompact(totalAssets),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        for (final slice in allocation)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Container(
                  height: 10,
                  width: 10,
                  decoration: BoxDecoration(
                    color: slice.group.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    slice.group.label,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(
                  '${formatPercent(slice.share)}  ·  '
                  '${formatInrCompact(slice.amount)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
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
          const Text('Could not load your net worth.'),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

/// Rounds a raw axis interval to a readable 1/2/2.5/5 x 10^n step.
double _niceInterval(double raw) {
  if (raw <= 0) return 1;
  final magnitude = math
      .pow(10, (math.log(raw) / math.ln10).floor())
      .toDouble();
  final normalized = raw / magnitude;
  final nice = normalized <= 1
      ? 1.0
      : normalized <= 2
      ? 2.0
      : normalized <= 2.5
      ? 2.5
      : normalized <= 5
      ? 5.0
      : 10.0;
  return nice * magnitude;
}
