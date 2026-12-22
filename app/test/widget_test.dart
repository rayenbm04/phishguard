import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:phishguard/core/providers.dart';
import 'package:phishguard/core/services/share_receiver.dart';
import 'package:phishguard/features/analysis/domain/analysis_state.dart';
import 'package:phishguard/features/analysis/presentation/analysis_screen.dart';
import 'package:phishguard/features/history/data/history_repository.dart';
import 'package:phishguard/features/results/presentation/result_screen.dart';
import 'package:phishguard/l10n/app_localizations.dart';

import 'helpers.dart';

/// Opens the Analyze tab, where the message field is.
Future<void> openAnalyze(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('nav-analyze')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first launch: intro, privacy consent, then language (SD4)', (tester) async {
    await pumpApp(tester, prefs: {});

    await tester.tap(find.byKey(const Key('introContinue')));
    await tester.pumpAndSettle();

    // Continue stays disabled until the user agrees.
    final continueButton = find.byKey(const Key('continueButton'));
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
    await tester.tap(find.byKey(const Key('agreeBox')));
    await tester.pump();
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNotNull);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    // Choosing French previews the screen in French before confirming.
    await tester.tap(find.byKey(const Key('language-fr')));
    await tester.pumpAndSettle();
    expect(find.text('Choisissez votre langue'), findsOneWidget);
    await tester.tap(find.byKey(const Key('startButton')));
    await tester.pumpAndSettle();
    expect(find.text('Analyser un message'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('settings.privacyAccepted'), isTrue);
    expect(prefs.getString('settings.language'), 'fr');
  });

  testWidgets('home is the dashboard; its main action opens the Analyze tab', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('statusCard')), findsOneWidget);
    expect(find.text('Ready for your first check'), findsOneWidget);
    expect(find.byKey(const Key('quick-text')), findsOneWidget);
    expect(find.byKey(const Key('quick-link')), findsOneWidget);
    expect(find.byKey(const Key('quick-screenshot')), findsOneWidget);
    // No figures are shown before the first check: nothing to count yet.
    expect(find.byKey(const Key('stat-total')), findsNothing);

    await tester.tap(find.byKey(const Key('analyzeCta')));
    await tester.pumpAndSettle();
    expect(find.text('Got a strange message?'), findsOneWidget);
    expect(find.byKey(const Key('pasteButton')), findsOneWidget);
    expect(find.byKey(const Key('mode-screenshot')), findsOneWidget);
    // Nothing to check yet: the button waits for a message.
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('checkButton'))).onPressed, isNull);
  });

  testWidgets('Arabic interface is right to left', (tester) async {
    await pumpApp(tester, prefs: {'settings.privacyAccepted': true, 'settings.language': 'ar'});
    final button = find.text('حلّل رسالة');
    expect(button, findsOneWidget);
    expect(Directionality.of(tester.element(button)), TextDirection.rtl);
  });

  testWidgets('changing the language in the settings', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-language-fr')));
    await tester.pumpAndSettle();
    expect(find.text('Réglages'), findsWidgets);
  });

  testWidgets('dark theme from the settings', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.text('Settings').first)).brightness, Brightness.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings.themeMode'), 'dark');
  });

  testWidgets('a second message can be checked after the first one', (tester) async {
    final api = await pumpApp(tester);
    await openAnalyze(tester);
    for (final text in ['Premier message à vérifier', 'Deuxième message à vérifier']) {
      await tester.enterText(find.byKey(const Key('messageField')), text);
      await tester.pump();
      await tester.tap(find.byKey(const Key('checkButton')));
      await settle(tester);
      expect(find.byKey(const Key('verdict-FRAUDULENT')), findsOneWidget);

      final again = find.byKey(const Key('checkAnother'), skipOffstage: false);
      await tester.ensureVisible(again);
      await tester.pumpAndSettle();
      await tester.tap(again);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(api.bodies, hasLength(2));
    expect((api.bodies.last['message'] as Map)['text'], 'Deuxième message à vérifier');
  });

  testWidgets('type a message, check it, see the verdict (SD1)', (tester) async {
    final api = await pumpApp(tester);
    await openAnalyze(tester);

    await tester.enterText(find.byKey(const Key('messageField')),
        'Votre colis est bloqué, appelez le 98 123 456: https://poste-tn.top/pay');
    await tester.pump();
    expect(find.textContaining('1 personal number will be hidden'), findsOneWidget);

    await tester.tap(find.byKey(const Key('checkButton')));
    await settle(tester);

    expect(find.byKey(const Key('verdict-FRAUDULENT')), findsOneWidget);
    expect(find.text('Scam'), findsWidgets);
    final message = api.bodies.single['message'] as Map<String, dynamic>;
    expect(message['text'], contains('[PHONE]'));
    expect(message['text'], isNot(contains('98 123 456')));
    expect(api.bodies.single['replyLanguage'], 'en');

    // The result keeps only the verdict and what to do: the reasons are behind "See the details".
    expect(find.text('What to do now'), findsOneWidget);
    expect(find.text('Why'), findsNothing);
    // The example verdict advises to report to the ANCS: that advice is not shown.
    expect(find.textContaining('ANCS', skipOffstage: false), findsNothing);
    expect(find.textContaining('ancs.tn', skipOffstage: false), findsNothing);
    expect(find.byKey(const Key('reason-1'), skipOffstage: false), findsNothing);
    final details = find.byKey(const Key('openDetails'), skipOffstage: false);
    await tester.ensureVisible(details);
    await tester.pumpAndSettle();
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.text('Analysis details'), findsOneWidget);

    final page = find.descendant(of: find.byKey(const Key('detailsList')), matching: find.byType(Scrollable)).first;
    // Scroll to the reason itself: the "Why" heading can be visible while the card is not built yet.
    await tester.scrollUntilVisible(find.text('The link is listed as phishing.'), 200, scrollable: page);
    expect(find.text('Why'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('reason-1')));
    await tester.pumpAndSettle();

    // The evidence opens on tap.
    await tester.tap(find.byKey(const Key('reason-1')));
    await tester.pumpAndSettle();
    expect(find.text('amende-tn.info is flagged as social engineering'), findsOneWidget);
  });

  testWidgets('offline: no request, a clear message and a retry button', (tester) async {
    final api = await pumpApp(tester, online: false);
    await openAnalyze(tester);
    await tester.enterText(find.byKey(const Key('messageField')), 'Hello');
    await tester.pump();
    await tester.tap(find.byKey(const Key('checkButton')));
    await settle(tester);
    expect(find.byKey(const Key('failure-offline')), findsOneWidget);
    expect(find.byKey(const Key('retryButton')), findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('paste fills the field, nothing is checked yet', (tester) async {
    final api = await pumpApp(tester, clipboard: 'Félicitations, vous avez gagné !');
    await openAnalyze(tester);
    await tester.tap(find.byKey(const Key('pasteButton')));
    await tester.pumpAndSettle();
    expect(find.text('Félicitations, vous avez gagné !'), findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('a shared text waits in the field for the user to tap Check', (tester) async {
    final api = await pumpApp(
      tester,
      shared: const SharedText(text: 'Votre carte est bloquée', sourceApp: 'com.whatsapp'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Votre carte est bloquée'), findsOneWidget);
    expect(find.text('Shared from WhatsApp'), findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('a share replaces typed text, and Undo brings it back', (tester) async {
    final receiver = FakeShareReceiver();
    final api = await pumpApp(tester, receiver: receiver);
    await openAnalyze(tester);
    await tester.enterText(find.byKey(const Key('messageField')), 'Mon brouillon');
    await tester.pump();

    receiver.send(const SharedText(text: 'Votre colis est bloqué', sourceApp: 'com.whatsapp'));
    await tester.pumpAndSettle();
    expect(find.text('Votre colis est bloqué'), findsOneWidget);
    expect(find.text('The shared message replaced your text.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('shareUndo')));
    await tester.pumpAndSettle();
    expect(find.text('Mon brouillon'), findsOneWidget);
    expect(api.requests, isEmpty); // Nothing is checked without the user.
  });

  testWidgets('the same share delivered twice is not processed twice', (tester) async {
    final receiver = FakeShareReceiver();
    final api = await pumpApp(tester, receiver: receiver);
    const share = SharedText(text: 'Votre colis est bloqué', sourceApp: 'com.whatsapp');
    receiver.send(share);
    await tester.pumpAndSettle();
    receiver.send(share);
    await tester.pumpAndSettle();
    expect(find.text('Votre colis est bloqué'), findsOneWidget);
    expect(find.byKey(const Key('shareSnack')), findsNothing);
    expect(api.requests, isEmpty);
  });

  testWidgets('text selected in another app says where it comes from', (tester) async {
    await pumpApp(
      tester,
      shared: const SharedText(text: 'https://poste-tn.top', sourceApp: 'com.android.chrome', via: ShareVia.selection),
    );
    expect(find.text('Selected in Chrome'), findsOneWidget);
  });

  testWidgets('a share with no text is explained, not silently dropped', (tester) async {
    await pumpApp(tester, shared: const UnsupportedShare(UnsupportedReason.noText));
    await tester.pumpAndSettle();
    expect(find.textContaining('PhishGuard can only check text'), findsOneWidget);
  });

  testWidgets('a cut share says so', (tester) async {
    await pumpApp(tester, shared: SharedText(text: 'a' * 5000, truncated: true));
    await tester.pumpAndSettle();
    expect(find.text('Only the first 5,000 characters were kept.'), findsOneWidget);
  });

  testWidgets('a double tap on Check starts one check, not two', (tester) async {
    final api = await pumpApp(tester);
    await openAnalyze(tester);
    await tester.enterText(find.byKey(const Key('messageField')), 'Votre colis est bloqué');
    await tester.pump();
    await tester.tap(find.byKey(const Key('checkButton')));
    await tester.tap(find.byKey(const Key('checkButton')), warnIfMissed: false);
    await settle(tester);
    expect(api.requests, hasLength(1));
    expect(find.byKey(const Key('verdict-FRAUDULENT')), findsOneWidget);
  });

  testWidgets('screenshot text is shown for confirmation (SD3)', (tester) async {
    await pumpApp(tester, screenshotText: 'Your parcel is held, pay 2 DT');
    await openAnalyze(tester);
    await tester.tap(find.byKey(const Key('mode-screenshot')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('screenshotButton')));
    await tester.pumpAndSettle();
    expect(find.text('Text read from the screenshot: check it, then start the check.'), findsOneWidget);
    expect(find.text('Your parcel is held, pay 2 DT'), findsOneWidget);
    expect(find.byKey(const Key('checkScreenshotText')), findsOneWidget);
  });

  testWidgets('a long screenshot is cut to what the server accepts, and says so', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800); // Tall enough to show the button.
    addTearDown(tester.view.resetPhysicalSize);
    final api = await pumpApp(tester, screenshotText: 'a' * 6000);
    await openAnalyze(tester);
    await tester.tap(find.byKey(const Key('mode-screenshot')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('screenshotButton')));
    await tester.pumpAndSettle();
    expect(find.text('Only the first 5,000 characters were kept.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('checkScreenshotText')));
    await settle(tester);
    expect((api.bodies.single['message'] as Map)['text'], hasLength(5000));
  });

  testWidgets('"Edit the message" keeps the text of a screenshot', (tester) async {
    await pumpApp(tester, online: false, screenshotText: 'Your parcel is held, pay 2 DT');
    await openAnalyze(tester);
    await tester.tap(find.byKey(const Key('mode-screenshot')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('screenshotButton')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('checkScreenshotText')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('checkScreenshotText')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('editMessage')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('messageField')));
    expect(field.controller!.text, 'Your parcel is held, pay 2 DT');
  });

  testWidgets('screenshot without text shows a message', (tester) async {
    await pumpApp(tester);
    await openAnalyze(tester);
    await tester.tap(find.byKey(const Key('mode-screenshot')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('screenshotButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No text found in this image'), findsOneWidget);
  });

  testWidgets('history: search, filter, clear with confirmation', (tester) async {
    final verdict = exampleVerdict();
    final entries = [
      HistoryEntry(maskedText: 'Paiement amende [PHONE]', verdict: verdict),
      HistoryEntry(maskedText: 'Votre colis attend', verdict: verdict, sourceApp: 'com.whatsapp'),
    ];
    await pumpApp(tester, prefs: {
      ...setupDone,
      'history.v1': [for (final e in entries) jsonEncode(e.toJson())],
    });
    await tester.tap(find.byKey(const Key('nav-history')));
    await tester.pumpAndSettle();
    expect(find.text('Votre colis attend'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('historySearch')), 'amende');
    await tester.pumpAndSettle();
    expect(find.text('Votre colis attend'), findsNothing);
    expect(find.textContaining('Paiement amende'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clearHistory')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmClear')));
    await tester.pumpAndSettle();
    expect(find.text('No checks yet'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('history.v1'), isNull);
  });

  testWidgets('rate a verdict, then report it as a scam (SD6)', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues(setupDone);
    final prefs = await SharedPreferences.getInstance();
    final api = FakeAdapter.ok();

    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(fakeApi(api)),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: ResultScreen(
          args: ResultArgs(verdict: exampleVerdict(), maskedText: 'Payez ici [PHONE]'),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // The page scrolls; the comment field has its own scrollable, so name the page's one.
    final page = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.byKey(const Key('reportScam')), 300, scrollable: page);
    await tester.tap(find.byKey(const Key('star-4')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('feedbackComment')), 'They called me on 55 12 34 56');
    await tester.scrollUntilVisible(find.byKey(const Key('sendFeedback')), 100, scrollable: page);
    await tester.tap(find.byKey(const Key('sendFeedback')));
    await settle(tester);
    expect(find.text('Thanks, your feedback was sent.'), findsOneWidget);
    expect(api.requests.single.path, '/feedback');
    expect(api.bodies.single['rating'], 4);
    expect(api.bodies.single['comment'], 'They called me on [PHONE]');
    expect(api.bodies.single['maskedText'], isNull); // Never sent with a simple rating.

    await tester.scrollUntilVisible(find.byKey(const Key('reportScam')), 100, scrollable: page);
    await tester.tap(find.byKey(const Key('reportScam')));
    await tester.pumpAndSettle();
    // The dialog shows what will be sent.
    expect(find.text('What will be sent'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmReport')));
    await settle(tester);
    expect(find.text('Thanks, your report was sent.'), findsOneWidget);
    expect(api.bodies.last['reportedAsScam'], isTrue);
    expect(api.bodies.last['maskedText'], 'Payez ici [PHONE]');
    expect(api.bodies.last['rating'], isNull); // Already sent with the rating: not counted twice.
  });

  testWidgets('the check shows only real stages: phone, then server, with real time', (tester) async {
    final api = await pumpApp(tester, adapter: FakeAdapter(neverAnswers));
    await openAnalyze(tester);
    await tester.enterText(find.byKey(const Key('messageField')), 'Votre colis est bloqué');
    await tester.pump();
    await tester.tap(find.byKey(const Key('checkButton')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // The request is out: the server step is the one in progress, no percentage is shown.
    expect(api.requests, hasLength(1));
    expect(find.byKey(const Key('scanStatus-server')), findsOneWidget);
    expect(find.byKey(const Key('step-server')), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('2 s'), findsOneWidget);

    // No answer within the time limit: a clear failure, never a verdict.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('failure-timeout')), findsOneWidget);
    expect(find.byKey(const Key('verdict-SAFE')), findsNothing);
  });

  testWidgets('a share while the tab is on Screenshot shows the text in the field', (tester) async {
    final receiver = FakeShareReceiver();
    await pumpApp(tester, receiver: receiver);
    await openAnalyze(tester);
    await tester.tap(find.byKey(const Key('mode-screenshot')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('messageField')), findsNothing);

    receiver.send(const SharedText(text: 'Votre colis est bloqué', sourceApp: 'com.whatsapp'));
    await tester.pumpAndSettle();
    expect(find.text('Votre colis est bloqué'), findsOneWidget);
    expect(find.text('Shared from WhatsApp'), findsOneWidget);
  });

  testWidgets('a long wait explains that the server is waking up', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues(setupDone);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(
            fakeApi(FakeAdapter(neverAnswers), timeout: const Duration(seconds: 30))),
        connectivityProvider.overrideWithValue(FakeConnectivity(true)),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const AnalysisScreen(request: CheckRequest(text: 'Votre colis est bloqué')),
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('slowServerNote')), findsNothing);
    await tester.pump(const Duration(seconds: 9));
    expect(find.byKey(const Key('slowServerNote')), findsOneWidget);

    // Still no answer after 30 seconds: a clear failure.
    await tester.pump(const Duration(seconds: 22));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('failure-timeout')), findsOneWidget);
  });
}
