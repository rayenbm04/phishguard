import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How the user gives the content to check. Message and link share the same
/// field and the same request (only the hint and the keyboard change);
/// screenshot reads the text of an image on the phone first.
enum ComposerMode { message, link, screenshot }

/// A request from elsewhere in the app (the dashboard's actions) to open the
/// Analyze tab ready to type: [focusPending] asks the field for the keyboard.
@immutable
class AnalyzeIntent {
  const AnalyzeIntent({this.mode = ComposerMode.message, this.focusPending = false});

  final ComposerMode mode;
  final bool focusPending;
}

final analyzeIntentProvider =
    NotifierProvider<AnalyzeIntentController, AnalyzeIntent>(AnalyzeIntentController.new);

class AnalyzeIntentController extends Notifier<AnalyzeIntent> {
  @override
  AnalyzeIntent build() => const AnalyzeIntent();

  /// Opens the field in [mode] and asks for the keyboard.
  void request(ComposerMode mode) => state = AnalyzeIntent(mode: mode, focusPending: true);

  /// The field took the focus.
  void focusHandled() {
    if (state.focusPending) state = AnalyzeIntent(mode: state.mode);
  }

  void setMode(ComposerMode mode) {
    if (mode != state.mode) state = AnalyzeIntent(mode: mode, focusPending: state.focusPending);
  }
}
