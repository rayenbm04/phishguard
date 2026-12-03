import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:phishguard/app/router.dart';
import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/cards.dart';
import 'package:phishguard/core/widgets/common.dart';
import 'package:phishguard/core/widgets/motion.dart';
import 'package:phishguard/core/widgets/verdict_badge.dart';
import 'package:phishguard/features/analyze/presentation/analyze_intent.dart';
import 'package:phishguard/features/history/presentation/history_controller.dart';
import 'package:phishguard/features/insights/domain/history_stats.dart';

/// Insights: figures from the checks saved on this phone, and nothing else.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final history = ref.watch(historyProvider);
    final entries = history.value;
    final stats = entries == null ? null : HistoryStats.of(entries);
    final tones = VerdictColors.of(context);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.xl, AppSpace.page, AppSpace.xl),
          children: [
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
            if (stats == null)
              history.hasError
                  ? ErrorState(
                      message: l.historyLoadError,
                      retryLabel: l.tryAgain,
                      onRetry: () => ref.invalidate(historyProvider),
                    )
                  : const HistorySkeleton()
            else if (stats.isEmpty)
              EmptyState(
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
              )
            else ...[
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: StatTile(value: stats.total, label: l.statTotal)),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: StatTile(
                        value: stats.threats,
                        label: l.statThreats,
                        accent: tones.fraudulent.accent,
                      ),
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
              ).entrance(context),
              SectionHeader(l.verdictDistribution),
              PgCard(
                key: const Key('verdictDistribution'),
                child: Column(
                  children: [
                    for (final (i, level) in const [
                      VerdictLevel.fraudulent,
                      VerdictLevel.suspicious,
                      VerdictLevel.unsure,
                      VerdictLevel.safe,
                    ].indexed) ...[
                      if (i > 0) const SizedBox(height: AppSpace.lg),
                      _DistributionRow(level: level, count: stats.byLevel[level]!, total: stats.total),
                    ],
                  ],
                ),
              ).entrance(context, index: 1),
              const SizedBox(height: AppSpace.lg),
              InfoLine(icon: Icons.phone_android_rounded, text: l.insightsLocalNote),
            ],
          ],
        ),
      ),
    );
  }
}

/// One verdict level: its shape, its name, how many checks, and a bar of the share.
class _DistributionRow extends StatelessWidget {
  const _DistributionRow({required this.level, required this.count, required this.total});

  final VerdictLevel level;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final tone = VerdictColors.of(context).tone(level);
    final share = total == 0 ? 0.0 : count / total;
    final percent = (share * 100).round();
    final reduced = AppMotion.reducedOf(context);

    Widget bar(double value) => ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 8,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: theme.colorScheme.surfaceContainerHigh),
                FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: value,
                  child: ColoredBox(color: tone.accent),
                ),
              ],
            ),
          ),
        );

    return Semantics(
      label: '${l.levelLabel(level)}: $count, $percent %',
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            children: [
              VerdictBadge(level: level, size: 22),
              const SizedBox(width: AppSpace.sm),
              Expanded(child: Text(l.levelLabel(level), style: theme.textTheme.titleSmall)),
              Text(
                '$count',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              SizedBox(
                width: 52,
                child: Text(
                  '$percent %',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          reduced
              ? bar(share)
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: share),
                  duration: const Duration(milliseconds: 700),
                  curve: AppDurations.enter,
                  builder: (_, v, _) => bar(v),
                ),
        ],
      ),
    );
  }
}
