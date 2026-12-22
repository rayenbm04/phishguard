import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/features/history/data/history_repository.dart';
import 'package:phishguard/features/insights/domain/history_stats.dart';

import 'helpers.dart';

/// The example verdict with another level and date.
Verdict verdictWith(VerdictLevel level, DateTime checkedAt) {
  final json = jsonDecode(verdictJson()) as Map<String, dynamic>
    ..['level'] = level.code
    ..['checkedAt'] = checkedAt.toUtc().toIso8601String();
  return Verdict.fromJson(json);
}

Map<String, Object> withHistory(List<HistoryEntry> entries) => {
      ...setupDone,
      'history.v1': [for (final e in entries) jsonEncode(e.toJson())],
    };

/// A text inside the widget [key], even below the visible part of the page:
/// the figures sit under the fold of the 800x600 test screen.
Finder inTile(String key, String text) => find.descendant(
      of: find.byKey(Key(key), skipOffstage: false),
      matching: find.text(text, skipOffstage: false),
    );

void main() {
  final now = DateTime.now();
  final entries = [
    HistoryEntry(maskedText: 'Payez l’amende', verdict: verdictWith(VerdictLevel.fraudulent, now)),
    HistoryEntry(
      maskedText: 'Colis en attente',
      verdict: verdictWith(VerdictLevel.fraudulent, now.subtract(const Duration(days: 20))),
    ),
    HistoryEntry(maskedText: 'Gagnez un iPhone', verdict: verdictWith(VerdictLevel.suspicious, now)),
    HistoryEntry(maskedText: 'Rendez-vous demain', verdict: verdictWith(VerdictLevel.safe, now)),
  ];

  group('HistoryStats', () {
    test('counts each level and the scams of the last 7 days only', () {
      final stats = HistoryStats.of(entries, now: now);
      expect(stats.total, 4);
      expect(stats.threats, 2);
      expect(stats.suspicious, 1);
      expect(stats.byLevel[VerdictLevel.safe], 1);
      expect(stats.byLevel[VerdictLevel.unsure], 0);
      expect(stats.threatsLast7Days, 1);
    });

    test('no history, no figures', () {
      final stats = HistoryStats.of(const []);
      expect(stats.isEmpty, isTrue);
      expect(stats.threatsLast7Days, 0);
    });
  });

  testWidgets('the dashboard shows the figures of the saved checks', (tester) async {
    await pumpApp(tester, prefs: withHistory(entries));
    expect(find.text('1 scam spotted in the last 7 days'), findsOneWidget);
    expect(inTile('stat-total', '4'), findsOneWidget);
    expect(inTile('stat-threats', '2'), findsOneWidget);
    expect(inTile('stat-suspicious', '1'), findsOneWidget);
    expect(find.byKey(const Key('seeAllHistory'), skipOffstage: false), findsOneWidget);
  });

  testWidgets('no scam in the last 7 days is said as such, not as "protected"', (tester) async {
    await pumpApp(tester, prefs: withHistory([entries[1], entries[3]]));
    expect(find.text('No scam spotted in the last 7 days'), findsOneWidget);
  });

  testWidgets('the Link shortcut opens the field ready for a link', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('quick-link')));
    await tester.pumpAndSettle();
    expect(find.text('Paste the link here'), findsOneWidget);
    expect(find.byKey(const Key('messageField')), findsOneWidget);

    // The mode can be changed back on the Analyze tab.
    await tester.tap(find.byKey(const Key('mode-message')));
    await tester.pumpAndSettle();
    expect(find.text('Paste the message, email or link here'), findsOneWidget);
  });

  testWidgets('Insights: the share of each verdict, from the saved checks', (tester) async {
    await pumpApp(tester, prefs: withHistory(entries));
    await tester.tap(find.byKey(const Key('nav-insights')));
    await tester.pumpAndSettle();
    expect(find.text('From the 4 checks saved on this phone.'), findsOneWidget);
    expect(find.byKey(const Key('verdictDistribution')), findsOneWidget);
    expect(find.text('50 %', skipOffstage: false), findsOneWidget); // 2 scams out of 4.
    expect(find.text('0 %', skipOffstage: false), findsOneWidget); // No unsure verdict.
  });

  testWidgets('Insights: the trend over 7 or 30 days and the most frequent signs', (tester) async {
    await pumpApp(tester, prefs: withHistory(entries));
    await tester.tap(find.byKey(const Key('nav-insights')));
    await tester.pumpAndSettle();

    // Bring the period selector to the top: the summary sits just under it.
    await tester.ensureVisible(find.byKey(const Key('period-30'), skipOffstage: false));
    await tester.pumpAndSettle();
    // Last 7 days: the 3 recent checks, 2 of them a scam or suspicious.
    expect(find.text('3 checks, 2 scams or suspicious'), findsOneWidget);
    await tester.tap(find.byKey(const Key('period-30')));
    await tester.pumpAndSettle();
    // The check of 20 days ago is counted too.
    expect(find.text('4 checks, 3 scams or suspicious'), findsOneWidget);

    // The example verdict's detected signs, found in all 4 checks.
    expect(find.byKey(const Key('topSigns'), skipOffstage: false), findsOneWidget);
    expect(find.text('Dangerous link', skipOffstage: false), findsOneWidget);
  });

  group('Content type', () {
    test('is saved with the check and read back', () {
      final entry = HistoryEntry(maskedText: 'x', verdict: entries.first.verdict, kind: ContentKind.link);
      final back = HistoryEntry.fromJson(jsonDecode(jsonEncode(entry.toJson())) as Map<String, dynamic>);
      expect(back.kind, ContentKind.link);
    });

    test('an entry saved before v1.2 has no type, or "shared" if it came from an app', () {
      final json = HistoryEntry(maskedText: 'x', verdict: entries.first.verdict).toJson();
      expect(json.containsKey('kind'), isFalse);
      expect(HistoryEntry.fromJson(json).shownKind, isNull);
      final shared = HistoryEntry(maskedText: 'x', verdict: entries.first.verdict, sourceApp: 'com.whatsapp');
      expect(shared.shownKind, ContentKind.shared);
    });

    test('the stats count each day of the period, empty days included', () {
      final stats = HistoryStats.of(entries, now: now);
      final week = stats.perDay(7, now: now);
      expect(week, hasLength(7));
      expect(week.last.total, 3);
      expect(week.last.threats, 2);
      expect(week.take(6).every((d) => d.total == 0), isTrue);
      expect(stats.perDay(30, now: now).fold<int>(0, (sum, d) => sum + d.total), 4);
      expect(stats.topSigns().first.$2, 4);
    });
  });

  testWidgets('Insights with no history says so and offers a check', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('nav-insights')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('insightsEmpty')), findsOneWidget);
    expect(find.text('No figures yet'), findsOneWidget);
  });
}
