import 'package:flutter/foundation.dart';

import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/features/history/data/history_repository.dart';

/// What the user asked to check. Created only when the user taps a Check button.
@immutable
class CheckRequest {
  const CheckRequest({required this.text, this.sourceApp, this.fromScreenshot = false, this.kind});

  final String text;
  final String? sourceApp;
  final bool fromScreenshot;

  /// How the content was given, saved with the check in the history.
  final ContentKind? kind;

  ContentKind get effectiveKind =>
      kind ?? (fromScreenshot ? ContentKind.screenshot : ContentKind.text);
}

enum AnalysisPhase { idle, preparing, waiting, done, failed }

/// Why a check gave no verdict, to show the right message.
enum AnalysisFailure { emptyMessage, offline, timeout, unreachable, serverError }

@immutable
class AnalysisState {
  const AnalysisState({
    this.phase = AnalysisPhase.idle,
    this.masked,
    this.verdict,
    this.failure,
  });

  final AnalysisPhase phase;

  /// The text as it was sent (personal numbers replaced by tags).
  final MaskedMessage? masked;
  final Verdict? verdict;
  final AnalysisFailure? failure;

  bool get isRunning => phase == AnalysisPhase.preparing || phase == AnalysisPhase.waiting;
}
