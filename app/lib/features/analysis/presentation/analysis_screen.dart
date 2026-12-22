import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:phishguard/app/router.dart';
import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/cards.dart';
import 'package:phishguard/core/widgets/common.dart';
import 'package:phishguard/core/widgets/masked_text.dart';
import 'package:phishguard/core/widgets/motion.dart';
import 'package:phishguard/features/analysis/domain/analysis_state.dart';
import 'package:phishguard/features/analysis/presentation/analysis_controller.dart';
import 'package:phishguard/features/analyze/presentation/analyze_intent.dart';
import 'package:phishguard/features/home/presentation/draft_controller.dart';
import 'package:phishguard/features/results/presentation/result_screen.dart';

/// The check in progress, shown as it really happens and nothing more:
/// 1. on the phone, personal numbers are hidden (the masked text is shown);
/// 2. the PhishGuard server checks the message (one step: the server does not
///    report its inner stages, so none are invented; the time is real);
/// 3. the verdict arrives and the result opens.
class AnalysisScreen extends ConsumerStatefulWidget {
  const AnalysisScreen({super.key, required this.request});

  final CheckRequest request;

  @override
  ConsumerState<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends ConsumerState<AnalysisScreen> {
  /// Whole seconds spent waiting for the server, counted while the request is out.
  int _seconds = 0;
  Timer? _tick;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!mounted) return;
    _stopClock();
    _seconds = 0;
    ref
        .read(analysisProvider.notifier)
        .start(widget.request, replyLanguage: context.appLanguage);
  }

  void _stopClock() {
    _tick?.cancel();
    _tick = null;
  }

  void _onState(AnalysisState? previous, AnalysisState next) {
    if (next.phase == AnalysisPhase.waiting && previous?.phase != AnalysisPhase.waiting) {
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _seconds++);
      });
    }
    if (next.phase == AnalysisPhase.failed || next.phase == AnalysisPhase.done) _stopClock();
    if (next.phase == AnalysisPhase.done && previous?.phase != AnalysisPhase.done && !_leaving) {
      _leaving = true;
      final verdict = next.verdict!;
      final masked = next.masked!;
      // Let the finished state be seen, unless motion is reduced.
      final pause = AppMotion.reducedOf(context) ? Duration.zero : const Duration(milliseconds: 500);
      Future<void>.delayed(pause, () {
        if (!mounted) return;
        context.pushReplacement(
          AppRoutes.result,
          extra: ResultArgs(
            verdict: verdict,
            maskedText: masked.text,
            sourceApp: widget.request.sourceApp,
          ),
        );
      });
    }
  }

  void _edit() {
    // The screenshot screen was replaced by this one: its text goes to the Analyze tab.
    if (!widget.request.fromScreenshot) return context.pop();
    ref.read(draftProvider.notifier).replace(widget.request.text);
    ref.read(analyzeIntentProvider.notifier).setMode(ComposerMode.message);
    context.go(AppRoutes.analyze);
  }

  @override
  void dispose() {
    _stopClock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final state = ref.watch(analysisProvider);
    ref.listen<AnalysisState>(analysisProvider, _onState);

    return Scaffold(
      appBar: AppBar(
        title: Text(state.phase == AnalysisPhase.failed ? l.analysisFailedTitle : l.analysisTitle),
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: AppDurations.medium,
          child: state.phase == AnalysisPhase.failed
              ? _FailurePanel(
                  key: const ValueKey('failure'),
                  failure: state.failure ?? AnalysisFailure.unreachable,
                  onRetry: _start,
                  onEdit: _edit,
                )
              : _Progress(
                  key: const ValueKey('progress'),
                  state: state,
                  seconds: _seconds,
                ),
        ),
      ),
    );
  }
}

/// Where the check really is.
enum _Stage { phone, server, done }

class _Progress extends StatelessWidget {
  const _Progress({super.key, required this.state, required this.seconds});

  final AnalysisState state;
  final int seconds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final masked = state.masked;
    final reduced = AppMotion.reducedOf(context);

    final stage = switch (state.phase) {
      AnalysisPhase.idle || AnalysisPhase.preparing => _Stage.phone,
      AnalysisPhase.waiting => _Stage.server,
      AnalysisPhase.done || AnalysisPhase.failed => _Stage.done,
    };
    _StepStatus statusOf(_Stage step) => step.index < stage.index
        ? _StepStatus.done
        : step == stage && stage != _Stage.done
            ? _StepStatus.active
            : stage == _Stage.done
                ? _StepStatus.done
                : _StepStatus.pending;

    final headline = switch (stage) {
      _Stage.phone => l.scanStatusPhone,
      _Stage.server => l.scanStatusServer,
      _Stage.done => l.scanStatusDone,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.lg, AppSpace.page, AppSpace.xl),
      children: [
        Center(child: _Scanner(running: state.isRunning, done: stage == _Stage.done)),
        const SizedBox(height: AppSpace.lg),
        Semantics(
          liveRegion: true,
          child: Text(
            headline,
            key: Key('scanStatus-${stage.name}'),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        // Real time only: no percentage, since the server does not report one.
        AnimatedOpacity(
          opacity: stage == _Stage.server ? 1 : 0,
          duration: AppDurations.fast,
          child: Text(
            l.elapsedSeconds(seconds),
            key: const Key('elapsed'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        // A long wait is explained: the free server sleeps when nobody uses it.
        AnimatedSize(
          duration: AppDurations.medium,
          child: stage == _Stage.server && seconds >= 8
              ? Padding(
                  key: const Key('slowServerNote'),
                  padding: const EdgeInsets.only(top: AppSpace.md),
                  child: InfoLine(icon: Icons.hourglass_top_rounded, text: l.slowServerNote),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: AppSpace.xl),
        // What leaves the phone, exactly; a light sweeps over it while it is checked.
        Stack(
          children: [
            PgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.whatIsSent, style: theme.textTheme.labelMedium),
                  const SizedBox(height: AppSpace.sm),
                  if (masked == null)
                    const SkeletonBox(height: 14)
                  else ...[
                    MaskedText(masked.text,
                        style: theme.textTheme.bodyMedium, maxLines: 4, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: AppSpace.md),
                    InfoLine(
                      icon: Icons.lock_outline_rounded,
                      text: masked.maskedItems > 0 ? l.hiddenInMessage(masked.maskedItems) : l.nothingHidden,
                    ),
                  ],
                ],
              ),
            ),
            if (state.isRunning && !reduced)
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: _ScanBeam(color: scheme.primary),
                  ),
                ),
              ),
          ],
        ).entrance(context),
        const SizedBox(height: AppSpace.xl),
        _StepRow(
          key: const Key('step-phone'),
          title: l.stepPhone,
          body: l.stepPhoneBody,
          status: statusOf(_Stage.phone),
          last: false,
        ).entrance(context, index: 1),
        _StepRow(
          key: const Key('step-server'),
          title: l.stepServer,
          body: l.stepServerBody,
          status: statusOf(_Stage.server),
          last: false,
        ).entrance(context, index: 2),
        _StepRow(
          key: const Key('step-verdict'),
          title: l.stepResult,
          body: l.stepResultBody,
          status: stage == _Stage.done ? _StepStatus.done : _StepStatus.pending,
          last: true,
        ).entrance(context, index: 3),
        const SizedBox(height: AppSpace.lg),
        InfoLine(icon: Icons.info_outline_rounded, text: l.analysisWaitNote),
      ],
    );
  }
}

/// The scanning mark: PhishGuard's shield inside a ring that a sweep of light
/// circles while the check runs. Still (a plain ring) when motion is reduced,
/// full when the verdict has arrived.
class _Scanner extends StatefulWidget {
  const _Scanner({required this.running, required this.done});

  final bool running;
  final bool done;

  @override
  State<_Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<_Scanner> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  void _sync() {
    final spin = widget.running && !AppMotion.reducedOf(context);
    if (spin && !_spin.isAnimating) _spin.repeat();
    if (!spin && _spin.isAnimating) _spin.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Scanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final safe = VerdictColors.of(context).safe.accent;
    final spinning = widget.running && !AppMotion.reducedOf(context);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 128,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
            ),
            AnimatedBuilder(
              animation: _spin,
              builder: (_, _) => CustomPaint(
                size: const Size.square(128),
                painter: _RingPainter(
                  track: scheme.outlineVariant,
                  color: widget.done ? safe : scheme.primary,
                  angle: _spin.value * 2 * math.pi,
                  sweep: spinning,
                  full: widget.done,
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: AppDurations.medium,
              child: widget.done
                  ? Icon(Icons.check_rounded, key: const ValueKey('done'), size: 48, color: safe)
                  : const BrandMark(key: ValueKey('mark'), size: 52),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.track,
    required this.color,
    required this.angle,
    required this.sweep,
    required this.full,
  });

  final Color track;
  final Color color;
  final double angle;
  final bool sweep;
  final bool full;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = full ? color : track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (!sweep || full) return;
    // A comet: bright at its head, fading along its tail.
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [color.withValues(alpha: 0), color],
        stops: const [0.0, 1.0],
        endAngle: math.pi * 0.9,
        transform: GradientRotation(angle - math.pi * 0.9),
      ).createShader(rect);
    canvas.drawArc(rect, angle - math.pi * 0.9, math.pi * 0.9, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.angle != angle || old.color != color || old.sweep != sweep || old.full != full || old.track != track;
}

enum _StepStatus { pending, active, done }

/// A soft band of light that sweeps down the message while it is being checked.
class _ScanBeam extends StatefulWidget {
  const _ScanBeam({required this.color});
  final Color color;

  @override
  State<_ScanBeam> createState() => _ScanBeamState();
}

class _ScanBeamState extends State<_ScanBeam> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOutSine.transform(_controller.value);
        // The band travels from above the card to below it.
        final center = -0.4 + 1.8 * t;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                widget.color.withValues(alpha: 0),
                widget.color.withValues(alpha: 0.10),
                widget.color.withValues(alpha: 0),
              ],
              stops: [
                (center - 0.18).clamp(0.0, 1.0),
                center.clamp(0.0, 1.0),
                (center + 0.18).clamp(0.0, 1.0),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    super.key,
    required this.title,
    required this.body,
    required this.status,
    required this.last,
  });

  final String title;
  final String body;
  final _StepStatus status;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = status == _StepStatus.done;
    final active = status == _StepStatus.active;

    final Widget indicator = switch (status) {
      _StepStatus.done => Container(
          key: const ValueKey('done'),
          width: 28,
          height: 28,
          decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
          child: Icon(Icons.check_rounded, size: 18, color: scheme.onPrimary),
        ),
      _StepStatus.active => SizedBox(
          key: const ValueKey('active'),
          width: 28,
          height: 28,
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: CircularProgressIndicator(strokeWidth: 2.6, color: scheme.primary),
          ),
        ),
      _StepStatus.pending => Container(
          key: const ValueKey('pending'),
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: scheme.outlineVariant, width: 2),
          ),
        ),
    };

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              AnimatedSwitcher(
                duration: AppDurations.medium,
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: animation,
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: indicator,
              ),
              if (!last)
                Expanded(
                  child: AnimatedContainer(
                    duration: AppDurations.medium,
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: done ? scheme.primary : scheme.outlineVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: last ? 0 : AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: AppDurations.fast,
                    style: (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
                      color: status == _StepStatus.pending ? scheme.onSurfaceVariant : scheme.onSurface,
                    ),
                    child: Text(title),
                  ),
                  if (active || done)
                    Text(body, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FailurePanel extends StatelessWidget {
  const _FailurePanel({super.key, required this.failure, required this.onRetry, required this.onEdit});

  final AnalysisFailure failure;
  final VoidCallback onRetry;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final warn = VerdictColors.of(context).suspicious;

    final (icon, title, body) = switch (failure) {
      AnalysisFailure.offline => (Icons.wifi_off_rounded, l.errOfflineTitle, l.errOfflineBody),
      AnalysisFailure.timeout => (Icons.hourglass_bottom_rounded, l.errTimeoutTitle, l.errTimeoutBody),
      AnalysisFailure.emptyMessage => (Icons.edit_note_rounded, l.errEmptyTitle, l.errEmptyBody),
      AnalysisFailure.unreachable ||
      AnalysisFailure.serverError =>
        (Icons.cloud_off_rounded, l.errServerTitle, l.errServerBody),
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.xl, AppSpace.page, AppSpace.xl),
      children: [
        Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: warn.container, borderRadius: BorderRadius.circular(20)),
          child: Icon(icon, size: 32, color: warn.text),
        ),
        const SizedBox(height: AppSpace.lg),
        Text(title, key: Key('failure-${failure.name}'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpace.sm),
        Text(body, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        if (failure != AnalysisFailure.emptyMessage) ...[
          const SizedBox(height: AppSpace.lg),
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.front_hand_outlined, size: 20, color: theme.colorScheme.onSurface),
                const SizedBox(width: AppSpace.sm),
                Expanded(child: Text(l.meanwhileAdvice, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpace.xl),
        if (failure != AnalysisFailure.emptyMessage)
          FilledButton.icon(
            key: const Key('retryButton'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(l.tryAgain),
          ),
        const SizedBox(height: AppSpace.sm),
        OutlinedButton(
          key: const Key('editMessage'),
          onPressed: onEdit,
          child: Text(l.editMessage),
        ),
      ],
    );
  }
}
