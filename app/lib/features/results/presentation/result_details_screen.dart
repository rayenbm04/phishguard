import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/utils/formatters.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/cards.dart';
import 'package:phishguard/core/widgets/common.dart';
import 'package:phishguard/core/widgets/motion.dart';
import 'package:phishguard/features/results/presentation/explainability_panel.dart';
import 'package:phishguard/features/results/presentation/result_screen.dart';
import 'package:phishguard/features/results/presentation/result_widgets.dart';
import 'package:phishguard/features/settings/presentation/settings_controller.dart';

/// Everything behind a verdict, for the user who wants to know why: the
/// server's summary and the rule that decided, each reason with its evidence,
/// every warning sign checked, and the message as it was analysed.
/// The result screen itself keeps only the verdict and what to do.
class ResultDetailsScreen extends ConsumerWidget {
  const ResultDetailsScreen({super.key, required this.args});

  final ResultArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final verdict = args.verdict;
    final easyRead = ref.watch(settingsProvider.select((s) => s.easyRead));
    final reasons = [...verdict.reasons]..sort((a, b) => a.rank.compareTo(b.rank));

    var i = 0;
    Widget enter(Widget child) => child.entrance(context, index: i++);

    return Scaffold(
      appBar: AppBar(title: Text(l.detailsTitle)),
      body: ListView(
        key: const Key('detailsList'),
        padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.sm, AppSpace.page, AppSpace.xxl),
        children: [
          enter(PgCard(
            key: const Key('detailsSummary'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(verdict.summary, style: theme.textTheme.bodyLarge),
                const SizedBox(height: AppSpace.md),
                Text(
                  args.fromHistory
                      ? l.checkedOnFromHistory(formatMoment(context, verdict.checkedAt))
                      : l.checkedOn(formatMoment(context, verdict.checkedAt)),
                  style: theme.textTheme.bodySmall,
                ),
                if (verdict.decidedBy != null) ...[
                  const SizedBox(height: AppSpace.lg),
                  DecisionLine(rule: verdict.decidedBy!),
                ],
              ],
            ),
          )),
          if (reasons.isNotEmpty) ...[
            SectionHeader(l.why),
            for (final reason in reasons)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: enter(ReasonCard(reason: reason, level: verdict.level, initiallyOpen: easyRead)),
              ),
          ],
          // Explainability: every sign checked, from the fixed rules' evidence (not the AI).
          if (verdict.indicators.isNotEmpty) ...[
            SectionHeader(l.signsChecked),
            enter(ExplainabilityPanel(verdict: verdict, openDetected: easyRead)),
          ],
          SectionHeader(l.originalMessage),
          OriginalMessage(
            maskedText: args.maskedText,
            sourceApp: args.sourceApp,
            highlights: verdict.highlights,
            level: verdict.level,
          ),
        ],
      ),
    );
  }
}
