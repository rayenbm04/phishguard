import 'package:flutter/material.dart';

import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/core/utils/formatters.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/motion.dart';

/// Names and explanations of the server's indicators and rules, in the user's language.
extension IndicatorText on AppLocalizations {
  String indicatorName(String id) => switch (id) {
        'dangerous_link' => indDangerousLink,
        'lookalike_link' => indLookalikeLink,
        'new_site' => indNewSite,
        'hidden_address' => indHiddenAddress,
        'known_scam' => indKnownScam,
        'asks_secret' => indAsksSecret,
        'payment_request' => indPaymentRequest,
        'urgency' => indUrgency,
        'prize' => indPrize,
        'call_back' => indCallBack,
        'impersonation' => indImpersonation,
        'hidden_instructions' => indHiddenInstructions,
        _ => indOther,
      };

  String? indicatorHelp(String id) => switch (id) {
        'dangerous_link' => indDangerousLinkHelp,
        'lookalike_link' => indLookalikeLinkHelp,
        'new_site' => indNewSiteHelp,
        'hidden_address' => indHiddenAddressHelp,
        'known_scam' => indKnownScamHelp,
        'asks_secret' => indAsksSecretHelp,
        'payment_request' => indPaymentRequestHelp,
        'urgency' => indUrgencyHelp,
        'prize' => indPrizeHelp,
        'call_back' => indCallBackHelp,
        'impersonation' => indImpersonationHelp,
        'hidden_instructions' => indHiddenInstructionsHelp,
        _ => null,
      };

  String statusLabel(IndicatorStatus status) => switch (status) {
        IndicatorStatus.detected => statusDetected,
        IndicatorStatus.notDetected => statusNotDetected,
        IndicatorStatus.unavailable => statusUnavailable,
        IndicatorStatus.notApplicable => statusNotApplicable,
      };

  String ruleText(DecisionRule rule) => switch (rule) {
        DecisionRule.blacklistedLink => ruleBlacklistedLink,
        DecisionRule.lookalikeOnRiskySite => ruleLookalikeOnRiskySite,
        DecisionRule.highScore => ruleHighScore,
        DecisionRule.mediumScore => ruleMediumScore,
        DecisionRule.hiddenInstructions => ruleHiddenInstructions,
        DecisionRule.checkFailed => ruleCheckFailed,
        DecisionRule.noLinkWithSigns => ruleNoLinkWithSigns,
        DecisionRule.noWarningSign => ruleNoWarningSign,
        DecisionRule.decisionModel => ruleDecisionModel,
        DecisionRule.modelNotSure => ruleModelNotSure,
      };
}

/// "How the level was decided": the fixed rule, shown inside the verdict header.
class DecisionLine extends StatelessWidget {
  const DecisionLine({super.key, required this.rule});

  final DecisionRule rule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    return Container(
      key: Key('decidedBy-${rule.code}'),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.rule_rounded, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.decidedByLabel, style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(l.ruleText(rule), style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The explainability panel: every sign checked, what was found, how many points it
/// added, and the checks that could not run. Built from the server's evidence only.
class ExplainabilityPanel extends StatefulWidget {
  const ExplainabilityPanel({super.key, required this.verdict, this.openDetected = false});

  final Verdict verdict;

  /// Easy-read mode: the detected signs start opened.
  final bool openDetected;

  @override
  State<ExplainabilityPanel> createState() => _ExplainabilityPanelState();
}

class _ExplainabilityPanelState extends State<ExplainabilityPanel> {
  bool _showOthers = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final indicators = widget.verdict.indicators;
    final detected = [for (final i in indicators) if (i.isDetected) i]
      ..sort((a, b) => b.points.compareTo(a.points));
    final others = [for (final i in indicators) if (!i.isDetected) i]
      ..sort((a, b) => _otherRank(a.status).compareTo(_otherRank(b.status)));
    final unavailable = others.where((i) => i.status == IndicatorStatus.unavailable).length;

    return Card(
      key: const Key('explainabilityPanel'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.signsSummary(detected.length, indicators.length), style: theme.textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(l.rulesNotAi, style: theme.textTheme.bodySmall),
            if (detected.isNotEmpty) ...[
              const SizedBox(height: AppSpace.lg),
              _ContributionBar(detected: detected, level: widget.verdict.level),
            ],
            if (unavailable > 0) ...[
              const SizedBox(height: AppSpace.md),
              _UnavailableNote(count: unavailable),
            ],
            const SizedBox(height: AppSpace.md),
            for (final indicator in detected)
              _IndicatorTile(
                key: Key('indicator-${indicator.id}'),
                indicator: indicator,
                level: widget.verdict.level,
                initiallyOpen: widget.openDetected,
              ),
            if (detected.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                child: Text(l.noSignFound, style: theme.textTheme.bodyMedium),
              ),
            if (others.isNotEmpty) ...[
              const Divider(height: AppSpace.xl),
              TextButton.icon(
                key: const Key('toggleOtherChecks'),
                style: TextButton.styleFrom(alignment: AlignmentDirectional.centerStart),
                onPressed: () => setState(() => _showOthers = !_showOthers),
                icon: AnimatedRotation(
                  turns: _showOthers ? 0.5 : 0,
                  duration: AppDurations.medium,
                  child: const Icon(Icons.expand_more_rounded),
                ),
                label: Text(_showOthers ? l.hideOtherChecks : l.showOtherChecks(others.length)),
              ),
              AnimatedSize(
                duration: AppDurations.medium,
                curve: AppDurations.enter,
                alignment: AlignmentDirectional.topStart,
                child: !_showOthers
                    ? const SizedBox(width: double.infinity)
                    : Column(
                        children: [
                          for (final indicator in others)
                            _IndicatorTile(
                              key: Key('indicator-${indicator.id}'),
                              indicator: indicator,
                              level: widget.verdict.level,
                            ),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static int _otherRank(IndicatorStatus status) => switch (status) {
        IndicatorStatus.unavailable => 0,
        IndicatorStatus.notDetected => 1,
        IndicatorStatus.notApplicable => 2,
        IndicatorStatus.detected => 3,
      };
}

/// How the detected signs add up: one segment per sign, as wide as its points
/// (out of 100, where the score stops).
class _ContributionBar extends StatelessWidget {
  const _ContributionBar({required this.detected, required this.level});

  final List<Indicator> detected;
  final VerdictLevel level;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final colors = VerdictColors.of(context);
    final total = detected.fold<int>(0, (sum, i) => sum + i.points);

    Color colorOf(Indicator i, int index) {
      final tone = i.severity == Severity.high ? colors.fraudulent : colors.tone(level);
      // Alternate the strength so neighbouring segments stay apart.
      return index.isEven ? tone.accent : tone.accent.withValues(alpha: 0.6);
    }

    var used = 0;
    final segments = <Widget>[];
    for (final (index, indicator) in detected.indexed) {
      final width = (indicator.points.clamp(0, 100 - used)).toInt();
      if (width <= 0) break;
      used += width;
      segments.add(Expanded(
        flex: width,
        child: Container(
          margin: const EdgeInsetsDirectional.only(end: 2),
          color: colorOf(indicator, index),
        ),
      ));
    }
    if (used < 100) segments.add(Expanded(flex: 100 - used, child: const SizedBox()));

    return Semantics(
      label: '${l.riskContribution}: ${[
        for (final i in detected) '${l.indicatorName(i.id)} ${l.pointsLabel(i.points)}',
      ].join(', ')}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(l.riskContribution, style: theme.textTheme.labelMedium)),
              Text(l.pointsTotal(total),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 12,
              color: scheme.surfaceContainerHighest,
              // The segments draw in from the start, one after the other.
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: AppMotion.reducedOf(context) ? 1 : 0, end: 1),
                duration: AppMotion.reducedOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                // The outer Align loosens the width, so widthFactor can shrink the inner one.
                builder: (context, value, child) => Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ClipRect(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: value,
                      child: child,
                    ),
                  ),
                ),
                child: Row(children: segments),
              ),
            ),
          ),
          if (total > 100) ...[
            const SizedBox(height: AppSpace.xs),
            Text(l.scoreCapNote, style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _UnavailableNote extends StatelessWidget {
  const _UnavailableNote({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = VerdictColors.of(context).suspicious;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: tone.container,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: tone.text),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(context.l10n.unavailableNote(count), style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

/// One sign: status, name, points. Tap to see what it means and what was found.
class _IndicatorTile extends StatefulWidget {
  const _IndicatorTile({
    super.key,
    required this.indicator,
    required this.level,
    this.initiallyOpen = false,
  });

  final Indicator indicator;
  final VerdictLevel level;
  final bool initiallyOpen;

  @override
  State<_IndicatorTile> createState() => _IndicatorTileState();
}

class _IndicatorTileState extends State<_IndicatorTile> {
  late bool _open = widget.initiallyOpen;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final i = widget.indicator;
    final colors = VerdictColors.of(context);
    final tone = i.severity == Severity.high ? colors.fraudulent : colors.tone(widget.level);
    final name = l.indicatorName(i.id);
    final help = l.indicatorHelp(i.id);
    final checked = i.checkedAt;

    final (IconData icon, Color iconColor) = switch (i.status) {
      IndicatorStatus.detected => (
          i.severity == Severity.high ? Icons.dangerous_rounded : Icons.warning_amber_rounded,
          tone.accent,
        ),
      IndicatorStatus.notDetected => (Icons.check_circle_outline_rounded, colors.safe.accent),
      IndicatorStatus.unavailable => (Icons.cloud_off_rounded, colors.suspicious.text),
      IndicatorStatus.notApplicable => (Icons.remove_circle_outline_rounded, scheme.onSurfaceVariant),
    };

    return Semantics(
      button: true,
      label: '$name, ${l.statusLabel(i.status)}${i.points > 0 ? ', ${l.pointsLabel(i.points)}' : ''}',
      excludeSemantics: true,
      onTap: _toggle,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: _toggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm, horizontal: AppSpace.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, size: 22, color: iconColor),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: i.isDetected
                              ? theme.textTheme.titleSmall
                              : theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        if (!i.isDetected)
                          Text(l.statusLabel(i.status), style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (i.points > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: tone.container,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        l.pointsLabel(i.points),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: tone.text,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  const SizedBox(width: AppSpace.xs),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: AppDurations.medium,
                    child: Icon(Icons.expand_more_rounded, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              AnimatedSize(
                duration: AppDurations.medium,
                curve: AppDurations.enter,
                alignment: AlignmentDirectional.topStart,
                child: !_open
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsetsDirectional.only(start: 34, top: AppSpace.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (help != null) Text(help, style: theme.textTheme.bodyMedium),
                            if (i.matches.isNotEmpty) ...[
                              const SizedBox(height: AppSpace.sm),
                              Text(l.foundInMessage, style: theme.textTheme.labelMedium),
                              const SizedBox(height: AppSpace.xs),
                              Wrap(
                                spacing: AppSpace.xs,
                                runSpacing: AppSpace.xs,
                                children: [
                                  for (final match in i.matches)
                                    Container(
                                      padding:
                                          const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: tone.accent.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(AppRadius.sm),
                                      ),
                                      child: Text(
                                        match,
                                        textDirection: directionOf(match),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: scheme.onSurface),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            if (i.source != null) ...[
                              const SizedBox(height: AppSpace.sm),
                              Text(l.source(i.source!), style: theme.textTheme.bodySmall),
                            ],
                            if (i.detail != null)
                              Text(
                                i.detail!,
                                textDirection: directionOf(i.detail!),
                                style: theme.textTheme.bodySmall,
                              ),
                            if (checked != null)
                              Text(l.checkedOn(formatMoment(context, checked)),
                                  style: theme.textTheme.bodySmall),
                          ],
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
