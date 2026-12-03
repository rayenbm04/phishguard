import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:phishguard/app/router.dart';
import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/cards.dart';
import 'package:phishguard/core/widgets/common.dart';
import 'package:phishguard/core/widgets/motion.dart';
import 'package:phishguard/features/analyze/presentation/analyze_intent.dart';
import 'package:phishguard/features/history/presentation/history_controller.dart';
import 'package:phishguard/features/history/presentation/history_tile.dart';
import 'package:phishguard/features/insights/domain/history_stats.dart';
import 'package:phishguard/features/results/presentation/result_screen.dart';

/// Home: the security dashboard. What the saved checks say, the main action
/// (analyse a message), three shortcuts, three figures and the last checks.
/// Every figure comes from the history kept on this phone.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _analyze(BuildContext context, WidgetRef ref, ComposerMode mode) {
    ref.read(analyzeIntentProvider.notifier).request(mode);
    context.go(AppRoutes.analyze);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final history = ref.watch(historyProvider);
    // Riverpod 3: value keeps the last list while the history reloads.
    final entries = history.value;
    final stats = entries == null ? null : HistoryStats.of(entries);
    final tones = VerdictColors.of(context);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.lg, AppSpace.page, AppSpace.xl),
          children: [
            Row(
              children: [
                const BrandMark(size: 28),
                const SizedBox(width: AppSpace.sm),
                Text('PhishGuard', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: AppSpace.xl),
            Semantics(
              header: true,
              child: Text(_greeting(l), style: theme.textTheme.headlineMedium),
            ).entrance(context),
            const SizedBox(height: AppSpace.xs),
            Text(
              l.homeSubtitle,
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ).entrance(context, index: 1),
            const SizedBox(height: AppSpace.xl),
            _StatusCard(
              stats: stats,
              onAnalyze: () => _analyze(context, ref, ComposerMode.message),
            ).entrance(context, index: 2),
            SectionHeader(l.quickActions),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _QuickAction(
                    key: const Key('quick-text'),
                    icon: Icons.chat_bubble_outline_rounded,
                    label: l.quickText,
                    onTap: () => _analyze(context, ref, ComposerMode.message),
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: _QuickAction(
                    key: const Key('quick-link'),
                    icon: Icons.link_rounded,
                    label: l.quickLink,
                    onTap: () => _analyze(context, ref, ComposerMode.link),
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: _QuickAction(
                    key: const Key('quick-screenshot'),
                    icon: Icons.add_photo_alternate_outlined,
                    label: l.quickScreenshot,
                    onTap: () => context.push(AppRoutes.screenshot),
                  ),
                ),
              ],
            ).entrance(context, index: 3),
            if (stats != null && !stats.isEmpty) ...[
              SectionHeader(l.yourChecks),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: StatTile(key: const Key('stat-total'), value: stats.total, label: l.statTotal),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: StatTile(
                        key: const Key('stat-threats'),
                        value: stats.threats,
                        label: l.statThreats,
                        accent: tones.fraudulent.accent,
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: StatTile(
                        key: const Key('stat-suspicious'),
                        value: stats.suspicious,
                        label: l.statSuspicious,
                        accent: tones.suspicious.accent,
                      ),
                    ),
                  ],
                ),
              ).entrance(context, index: 4),
            ],
            SectionHeader(
              l.recentChecks,
              action: entries == null || entries.isEmpty
                  ? null
                  : TextButton(
                      key: const Key('seeAllHistory'),
                      onPressed: () => context.go(AppRoutes.history),
                      child: Text(l.seeAll),
                    ),
            ),
            if (entries == null)
              history.hasError
                  ? ErrorState(
                      message: l.historyLoadError,
                      retryLabel: l.tryAgain,
                      onRetry: () => ref.invalidate(historyProvider),
                    )
                  : const HistorySkeleton()
            else if (entries.isEmpty)
              const _FirstUseHint()
            else
              for (final (i, entry) in entries.take(3).indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  child: HistoryTile(
                    entry: entry,
                    showDay: true,
                    onTap: () => context.push(
                      AppRoutes.result,
                      extra: ResultArgs(
                        verdict: entry.verdict,
                        maskedText: entry.maskedText,
                        sourceApp: entry.sourceApp,
                        fromHistory: true,
                      ),
                    ),
                  ),
                ).entrance(context, index: 5 + i),
          ],
        ),
      ),
    );
  }

  static String _greeting(AppLocalizations l) {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return l.greetingMorning;
    if (hour >= 12 && hour < 18) return l.greetingAfternoon;
    return l.greetingEvening;
  }
}

/// The security status, from the saved checks only, and the main action.
/// It never claims the phone is protected: it says what the checks found.
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.stats, required this.onAnalyze});

  final HistoryStats? stats;
  final VoidCallback onAnalyze;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final s = stats;
    final threats = s?.threatsLast7Days ?? 0;
    // The card is navy in both themes: its colours are the dark-theme ones.
    const onNavy = VerdictColors.dark;

    final (IconData icon, Color iconColor, String title, String body) = switch (s) {
      null => (Icons.shield_outlined, AppColors.primaryDark, l.statusLoading, ''),
      HistoryStats(isEmpty: true) =>
        (Icons.shield_outlined, AppColors.primaryDark, l.statusNewTitle, l.statusNewBody),
      _ when threats > 0 => (
          Icons.gpp_maybe_rounded,
          onNavy.fraudulent.accent,
          l.statusThreatsTitle(threats),
          l.statusThreatsBody,
        ),
      _ => (Icons.verified_user_outlined, onNavy.safe.accent, l.statusClearTitle, l.statusClearBody),
    };

    return Container(
      key: const Key('statusCard'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        // The one gradient of the app: a quiet depth on the navy brand card.
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [AppColors.navy, Color(0xFF1A2B55)],
        ),
        border: theme.brightness == Brightness.dark
            ? Border.all(color: theme.colorScheme.outlineVariant)
            : null,
        boxShadow: AppShadows.card(context),
      ),
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.securityStatus,
                      style: theme.textTheme.labelSmall?.copyWith(color: const Color(0xFFB8C4DE)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      key: const Key('statusTitle'),
                      style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
                    ),
                    if (body.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        body,
                        style: theme.textTheme.bodySmall?.copyWith(color: const Color(0xFFCBD5E1)),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          Pressable(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('analyzeCta'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: onAnalyze,
                icon: const Icon(Icons.shield_outlined),
                label: Text(l.analyzeMessage),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A shortcut to one way of checking: text, link or screenshot.
class _QuickAction extends StatelessWidget {
  const _QuickAction({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      child: PgCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.lg),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: scheme.primary, size: 22),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown until the first check: the fastest way to use the app.
class _FirstUseHint extends StatelessWidget {
  const _FirstUseHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    return PgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.historyEmptyHome, style: theme.textTheme.bodyMedium),
          const SizedBox(height: AppSpace.md),
          InfoLine(icon: Icons.share_rounded, text: l.shareTip, color: theme.colorScheme.onSurface),
        ],
      ),
    );
  }
}
