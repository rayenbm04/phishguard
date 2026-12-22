import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/core/providers.dart';
import 'package:phishguard/core/widgets/masked_text.dart';
import 'package:phishguard/features/results/presentation/result_details_screen.dart';
import 'package:phishguard/features/results/presentation/result_screen.dart';
import 'package:phishguard/l10n/app_localizations.dart';

import 'helpers.dart';

/// The message of contracts/verdict.example.json, as the user sent it.
const message = "Avis : votre amende doit être payée aujourd'hui : https://amende-tn.info/payer";

Future<void> pumpResult(WidgetTester tester, Verdict verdict, {String locale = 'en'}) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  SharedPreferences.setMockInitialValues(setupDone);
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(fakeApi(FakeAdapter.ok())),
    ],
    child: MaterialApp(
      locale: Locale(locale),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: ResultDetailsScreen(args: ResultArgs(verdict: verdict, maskedText: message)),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder get page => find.byType(Scrollable).first;

void main() {
  group('Verdict explainability fields', () {
    test('the rules of the decision model are known, an unknown rule is ignored', () {
      expect(DecisionRule.tryParse('DECISION_MODEL'), DecisionRule.decisionModel);
      expect(DecisionRule.tryParse('MODEL_NOT_SURE'), DecisionRule.modelNotSure);
      expect(DecisionRule.tryParse('A_FUTURE_RULE'), isNull);
    });

    test('the example verdict carries the rule and the indicators', () {
      final verdict = exampleVerdict();
      expect(verdict.decidedBy, DecisionRule.blacklistedLink);
      expect(verdict.indicators, hasLength(6));
      final link = verdict.indicators.first;
      expect(link.id, 'dangerous_link');
      expect(link.status, IndicatorStatus.detected);
      expect(link.severity, Severity.high);
      expect(link.points, 100);
      expect(verdict.highlights, containsAll(['https://amende-tn.info/payer', "aujourd'hui"]));
    });

    test('a verdict saved before v1.1 (no indicators) still parses', () {
      final json = jsonDecode(verdictJson()) as Map<String, dynamic>
        ..remove('decidedBy')
        ..remove('indicators');
      final verdict = Verdict.fromJson(json);
      expect(verdict.decidedBy, isNull);
      expect(verdict.indicators, isEmpty);
      expect(verdict.highlights, isEmpty);
    });

    test('an indicator or a rule unknown to this app is skipped, not a crash', () {
      final json = jsonDecode(verdictJson()) as Map<String, dynamic>;
      json['decidedBy'] = 'SOME_FUTURE_RULE';
      (json['indicators'] as List).add({'id': 'future', 'status': 'MAYBE', 'severity': 'NONE', 'points': 0});
      final verdict = Verdict.fromJson(json);
      expect(verdict.decidedBy, isNull);
      expect(verdict.indicators, hasLength(6));
    });

    test('only detected signs are highlighted', () {
      final verdict = exampleVerdict();
      final notDetected = verdict.indicators.where((i) => !i.isDetected);
      expect(notDetected.expand((i) => i.matches), isEmpty);
    });
  });

  test('MaskedText.marks covers every occurrence of each highlight', () {
    const text = 'Payez vite, payez aujourd’hui';
    final marks = MaskedText.marks(text, ['payez', 'vite']);
    expect(text.substring(0, 5), 'Payez'); // Case-sensitive: the server sends it as written.
    expect(marks.sublist(0, 5).every((m) => !m), isTrue);
    expect(marks.sublist(6, 10).every((m) => m), isTrue);
    expect(marks.sublist(12, 17).every((m) => m), isTrue);
    expect(MaskedText.marks(text, ['']).any((m) => m), isFalse);
  });

  testWidgets('the panel lists the signs found, their points and the deciding rule', (tester) async {
    await pumpResult(tester, exampleVerdict());

    expect(find.byKey(const Key('decidedBy-BLACKLISTED_LINK')), findsOneWidget);
    expect(find.text('How the level was decided'), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const Key('explainabilityPanel')), 300, scrollable: page);
    expect(find.text('3 of 6 warning signs found'), findsOneWidget);
    expect(find.text('150 pts in total'), findsOneWidget);
    expect(find.text('The score stops at 100.'), findsOneWidget);
    expect(find.text('Dangerous link'), findsOneWidget);
    expect(find.text('+100 pts'), findsOneWidget);
    expect(find.text('1 check could not run, so PhishGuard does not say “safe”.'), findsOneWidget);
  });

  testWidgets('a sign opens to show what was found in the message', (tester) async {
    await pumpResult(tester, exampleVerdict());
    final tile = find.byKey(const Key('indicator-dangerous_link'));
    await tester.scrollUntilVisible(tile, 300, scrollable: page);
    // scrollUntilVisible can stop with the row at the very edge: bring it fully into view.
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Found in the message'), findsOneWidget);
    expect(find.text('Source: Google Safe Browsing'), findsWidgets);
    expect(find.text('amende-tn.info is flagged as social engineering'), findsWidgets);
  });

  testWidgets('the other checks show what could not be checked', (tester) async {
    await pumpResult(tester, exampleVerdict());
    final toggle = find.byKey(const Key('toggleOtherChecks'));
    await tester.scrollUntilVisible(toggle, 300, scrollable: page);
    expect(find.text('Show the 3 other checks'), findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Could not be checked'));
    expect(find.text('Could not be checked'), findsOneWidget);
    expect(find.text('Not found'), findsNWidgets(2));
  });

  testWidgets('the message highlights the parts that raised a sign', (tester) async {
    await pumpResult(tester, exampleVerdict());
    await tester.scrollUntilVisible(find.byKey(const Key('originalMessageText')), 300, scrollable: page);
    expect(find.text('Highlighted: the parts that raised a warning sign.'), findsOneWidget);
  });

  testWidgets('an old verdict without indicators shows no panel', (tester) async {
    final json = jsonDecode(verdictJson()) as Map<String, dynamic>
      ..remove('decidedBy')
      ..remove('indicators');
    await pumpResult(tester, Verdict.fromJson(json));
    expect(find.byKey(const Key('explainabilityPanel')), findsNothing);
    expect(find.text('How the level was decided'), findsNothing);
  });

  testWidgets('the panel is translated and right to left in Arabic', (tester) async {
    await pumpResult(tester, exampleVerdict(), locale: 'ar');
    await tester.scrollUntilVisible(find.byKey(const Key('explainabilityPanel')), 300, scrollable: page);
    final name = find.text('رابط خطير');
    expect(name, findsOneWidget);
    expect(Directionality.of(tester.element(name)), TextDirection.rtl);
  });
}
