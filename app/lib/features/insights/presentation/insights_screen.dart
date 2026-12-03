import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:phishguard/app/router.dart';
import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/core/utils/formatters.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/cards.dart';
import 'package:phishguard/core/widgets/charts.dart';
import 'package:phishguard/core/widgets/common.dart';
import 'package:phishguard/core/widgets/motion.dart';
import 'package:phishguard/core/widgets/verdict_badge.dart';
import 'package:phishguard/features/analyze/presentation/analyze_intent.dart';
import 'package:phishguard/features/history/data/history_repository.dart';
import 'package:phishguard/features/history/presentation/history_controller.dart';
import 'package:phishguard/features/history/presentation/history_tile.dart';
import 'package:phishguard/features/insights/domain/history_stats.dart';
import 'package:phishguard/features/results/presentation/explainability_panel.dart';

/// Insights: figures and charts from the checks saved on this phone, and
/// nothing else. Every chart has its figures written next to it.
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final history = ref.watch(historyProvider);
    final entries = history.value;
    final stats = entries == null ? null : HistoryStats.of(entries);
    final tones = VerdictColors.of(context);

    final children = <Widget>[
      Semantics(
        header: true,
        child: Text(l.insightsTitle, style: theme.textTheme.headlineMedium),
      ),
      const SizedBox(height: AppSpace.xs),
      Text(
        stats == null || stats.isEmpty ? l.insightsSubtitleEmpty : l.insightsSubtitle(stats.total),
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: AppSpace.lg),
    ];

    if (stats == null) {
      children.add(history.hasError
          ? ErrorState(
              message: l.historyLoadError,
              retryLabel: l.tryAgain,
              onRetry: () => ref.invalidate(historyProvider),
            )
          : const HistorySkeleton());
    } else if (stats.isEmpty) {
      children.add(EmptyState(
        key: const Key('insightsEmpty'),
        icon: Icons.insights_rounded,
        title: l.insightsEmptyTitle,
        message: l.insightsEmptyBody,
        action: FilledButton(
          onPressed: () {
            ref.read(analyzeIntentProvider.notifier).request(ComposerMode.message);
            context.go(AppRoutes.analyze);
          },
          child: Text(l.analyzeMessage),
        ),
      ));
    } else {
      final signs = stats.topSigns();
      final kinds = stats.byKind;
      var i = 0;
      Widget enter(Widget w) => w.entrance(context, index: i++);
      children.addAll([
        enter(IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: StatTile(value: stats.total, label: l.statTotal)),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: StatTile(value: stats.threats, label: l.statThreats, accent: tones.fraudulent.accent),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: StatTile(
                  value: stats.suspicious,
                  label: l.statSuspicious,
                  accent: tones.suspicious.accent,
                ),
              ),
            ],
          ),
        )),
        SectionHeader(l.verdictDistribution),
        enter(_VerdictCard(stats: stats)),
        SectionHeader(l.trendTitle),
        enter(_TrendCard(
          stats: stats,
          days: _days,
          onDays: (days) => setState(() => _days = days),
        )),
        if (signs.isNotEmpty) ...[
          SectionHeader(l.topSignsTitle),
          enter(_RankCard(
            key: const Key('topSigns'),
            rows: [for (final (id, count) in signs) (null, l.indicatorName(id), count)],
            total: stats.total,
            color: tones.fraudulent.accent,
          )),
        ],
        if (kinds.isNotEmpty) ...[
          SectionHeader(l.kindsTitle),
          enter(_RankCard(
            key: const Key('kindBreakdown'),
            rows: [
              for (final kind in ContentKind.values)
                if ((kinds[kind] ?? 0) > 0) (kindIcon(kind), l.kindLabel(kind), kinds[kind]!),
            ],
            total: stats.total,
            color: theme.colorScheme.primary,
          )),
        ],
        const SizedBox(height: AppSpace.lg),
        InfoLine(icon: Icons.phone_android_rounded, text: l.insightsLocalNote),
      ]);
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.xl, AppSpace.page, AppSpace.xl),
          children: children,
        ),
      ),
    );
  }
}

/// The share of each verdict: a ring and, next to it, each level in words.
class _VerdictCard extends StatelessWidget {
  const _VerdictCard({required this.stats});

  final HistoryStats stats;

  static const _order = [
    VerdictLevel.fraudulent,
    VerdictLevel.suspicious,
    VerdictLevel.unsure,
    VerdictLevel.safe,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final tones = VerdictColors.of(context);
    return PgCard(
      key: const Key('verdictDistribution'),
      child: Column(
        children: [
          DonutChart(
            segments: [
              for (final level in _order)
                DonutSegment(stats.byLevel[level]!.toDouble(), tones.tone(level).accent),
            ],
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${stats.total}',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(l.statTotal, style: theme.textTheme.labelSmall),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xl),
          for (final (i, level) in _order.indexed) ...[
            if (i > 0) const SizedBox(height: AppSpace.md),
            _LevelRow(level: level, count: stats.byLevel[level]!, total: stats.total),
          ],
        ],
      ),
    );
  }
}

class _LevelRow extends StatelessWidget {
  const _LevelRow({required this.level, required this.count, required this.total});

  final VerdictLevel level;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final percent = total == 0 ? 0 : (count * 100 / total).round();
    const tabular = [FontFeature.tabularFigures()];
    return Semantics(
      label: '${l.levelLabel(level)}: $count, $percent %',
      excludeSemantics: true,
      child: Row(
        children: [
          VerdictBadge(level: level, size: 20),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text(l.levelLabel(level), style: theme.textTheme.titleSmall)),
          Text('$count', style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabular)),
          SizedBox(
            width: 52,
            child: Text(
              '$percent %',
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall?.copyWith(fontFeatures: tabular),
            ),
          ),
        ],
      ),
    );
  }
}

/// Checks per day over 7 or 30 days, scams and suspicious messages on top.
class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.stats, required this.days, required this.onDays});

  final HistoryStats stats;
  final int days;
  final ValueChanged<int> onDays;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final tones = VerdictColors.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final perDay = stats.perDay(days);
    final total = perDay.fold<int>(0, (sum, d) => sum + d.total);
    final threats = perDay.fold<int>(0, (sum, d) => sum + d.threats);

    String? label(int i, DateTime day) {
      if (days <= 7) return arabic ? formatDayOfMonth(context, day) : formatWeekday(context, day);
      // 30 days: one label a week, ending today.
      return (days - 1 - i) % 7 == 0 ? formatDayOfMonth(context, day) : null;
    }

    return PgCard(
      key: const Key('trendChart'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 7, label: Text(l.lastDays(7), key: const Key('period-7'))),
              ButtonSegment(value: 30, label: Text(l.lastDays(30), key: const Key('period-30'))),
            ],
            selected: {days},
            onSelectionChanged: (s) => onDays(s.first),
          ),
          const SizedBox(height: AppSpace.lg),
          Text(
            l.trendSummary(total, threats),
            key: const Key('trendSummary'),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpace.lg),
          BarTrend(
            key: ValueKey(days),
            bars: [
              for (final (i, d) in perDay.indexed)
                TrendBar(value: d.total, highlight: d.threats, label: label(i, d.day)),
            ],
            color: scheme.primary.withValues(alpha: 0.35),
            highlightColor: tones.fraudulent.accent,
            semanticLabel: l.trendSummary(total, threats),
          ),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.lg,
            runSpacing: AppSpace.xs,
            children: [
              _Legend(color: tones.fraudulent.accent, label: l.legendThreats),
              _Legend(color: scheme.primary.withValues(alpha: 0.35), label: l.legendOthers),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

/// A ranked list with a bar each: (icon, name, count), bars relative to [total].
class _RankCard extends StatelessWidget {
  const _RankCard({super.key, required this.rows, required this.total, required this.color});

  final List<(IconData?, String, int)> rows;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PgCard(
      child: Column(
        children: [
          for (final (i, (icon, name, count)) in rows.indexed) ...[
            if (i > 0) const SizedBox(height: AppSpace.md),
            Semantics(
              label: '$name: $count',
              excludeSemantics: true,
              child: Column(
                children: [
                  Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
                        const SizedBox(width: AppSpace.sm),
                      ],
                      Expanded(child: Text(name, style: theme.textTheme.bodyMedium)),
                      Text(
                        '$count',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : count / total,
                      minHeight: 6,
                      color: color,
                      backgroundColor: scheme.surfaceContainerHigh,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
