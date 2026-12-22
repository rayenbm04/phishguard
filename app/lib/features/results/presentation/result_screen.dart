import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:phishguard/app/router.dart';
import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/common.dart';
import 'package:phishguard/core/widgets/motion.dart';
import 'package:phishguard/features/home/presentation/draft_controller.dart';
import 'package:phishguard/core/widgets/cards.dart';
import 'package:phishguard/features/results/presentation/feedback_card.dart';
import 'package:phishguard/features/results/presentation/result_widgets.dart';

/// What the result screen shows: a fresh verdict or one from the history.
@immutable
class ResultArgs {
  const ResultArgs({
    required this.verdict,
    required this.maskedText,
    this.sourceApp,
    this.fromHistory = false,
  });

  final Verdict verdict;
  final String maskedText;
  final String? sourceApp;
  final bool fromHistory;
}

/// The answer, kept short: is it a scam, and what to do now. Everything that
/// explains the verdict (reasons, evidence, signs checked, the analysed
/// message) is one tap away, on the details screen.
class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.args});

  final ResultArgs args;

  void _checkAnother(BuildContext context, WidgetRef ref) {
    ref.read(draftProvider.notifier).clear();
    context.go(AppRoutes.analyze);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final verdict = args.verdict;

    var i = 0;
    Widget enter(Widget child) => child.entrance(context, index: i++);

    return Scaffold(
      appBar: AppBar(title: Text(args.fromHistory ? l.pastCheck : l.resultTitle)),
      body: ListView(
        key: const Key('resultList'),
        padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.sm, AppSpace.page, AppSpace.xxl),
        children: [
          _VerdictTouch(
            level: verdict.level,
            enabled: !args.fromHistory,
            child: enter(VerdictHeader(verdict: verdict)),
          ),
          SectionHeader(l.whatToDo),
          enter(AdviceSection(advice: verdict.advice, level: verdict.level)),
          const SizedBox(height: AppSpace.lg),
          enter(_DetailsButton(onTap: () => context.push(AppRoutes.resultDetails, extra: args))),
          const SizedBox(height: AppSpace.xl),
          FeedbackCard(verdict: verdict, maskedText: args.maskedText),
          const SizedBox(height: AppSpace.xl),
          FilledButton.icon(
            key: const Key('checkAnother'),
            onPressed: () => _checkAnother(context, ref),
            icon: const Icon(Icons.add_rounded),
            label: Text(l.checkAnother),
          ),
        ],
      ),
    );
  }
}

/// Opens the details screen: why the verdict, with its proof.
class _DetailsButton extends StatelessWidget {
  const _DetailsButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    return Semantics(
      button: true,
      child: PgCard(
        key: const Key('openDetails'),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(Icons.manage_search_rounded, color: scheme.primary, size: 22),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.seeDetails, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(l.seeDetailsHint, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// The phone answers the verdict in the hand: a firm double tap for a scam, a single
/// one for suspicious, a light one otherwise. Only for a fresh check, once.
class _VerdictTouch extends StatefulWidget {
  const _VerdictTouch({required this.level, required this.enabled, required this.child});

  final VerdictLevel level;
  final bool enabled;
  final Widget child;

  @override
  State<_VerdictTouch> createState() => _VerdictTouchState();
}

class _VerdictTouchState extends State<_VerdictTouch> {
  Timer? _second;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) WidgetsBinding.instance.addPostFrameCallback((_) => _buzz());
  }

  Future<void> _buzz() async {
    try {
      switch (widget.level) {
        case VerdictLevel.fraudulent:
          await HapticFeedback.heavyImpact();
          _second = Timer(const Duration(milliseconds: 140), () {
            HapticFeedback.heavyImpact().catchError((Object _) {});
          });
        case VerdictLevel.suspicious:
          await HapticFeedback.mediumImpact();
        case VerdictLevel.safe || VerdictLevel.unsure:
          await HapticFeedback.lightImpact();
      }
    } catch (_) {
      // No vibration on this device (or in tests): nothing to do.
    }
  }

  @override
  void dispose() {
    _second?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
