import 'package:flutter/foundation.dart';

import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/features/history/data/history_repository.dart';

/// Checks of one day.
@immutable
class DayCount {
  const DayCount(this.day, this.total, this.threats);

  /// Local midnight of the day.
  final DateTime day;
  final int total;

  /// Judged a scam or suspicious.
  final int threats;
}

/// Figures computed from the checks saved on this phone, and nothing else:
/// no estimate, no server-wide number.
class HistoryStats {
  HistoryStats._(this._entries, this.byLevel, this.threatsLast7Days);

  factory HistoryStats.of(List<HistoryEntry> entries, {DateTime? now}) {
    final byLevel = {for (final level in VerdictLevel.values) level: 0};
    final since = (now ?? DateTime.now()).subtract(const Duration(days: 7));
    var recentThreats = 0;
    for (final entry in entries) {
      final level = entry.verdict.level;
      byLevel[level] = byLevel[level]! + 1;
      if (level == VerdictLevel.fraudulent && entry.verdict.checkedAt.isAfter(since)) {
        recentThreats++;
      }
    }
    return HistoryStats._(entries, byLevel, recentThreats);
  }

  final List<HistoryEntry> _entries;
  final Map<VerdictLevel, int> byLevel;

  /// Messages judged a scam in the last 7 days.
  final int threatsLast7Days;

  int get total => _entries.length;
  int get threats => byLevel[VerdictLevel.fraudulent]!;
  int get suspicious => byLevel[VerdictLevel.suspicious]!;
  bool get isEmpty => total == 0;

  /// One count per day for the last [days] days (today included), oldest first.
  /// Days without a check count 0.
  List<DayCount> perDay(int days, {DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final first = DateTime(today.year, today.month, today.day - (days - 1));
    final totals = List.filled(days, 0);
    final threats = List.filled(days, 0);
    for (final entry in _entries) {
      final day = _dateOnly(entry.verdict.checkedAt.toLocal());
      // Calendar days, not 24-hour blocks: daylight saving time changes stay exact.
      final index = DateTime.utc(day.year, day.month, day.day)
          .difference(DateTime.utc(first.year, first.month, first.day))
          .inDays;
      if (index < 0 || index >= days) continue;
      totals[index]++;
      final level = entry.verdict.level;
      if (level == VerdictLevel.fraudulent || level == VerdictLevel.suspicious) threats[index]++;
    }
    return [
      for (var i = 0; i < days; i++)
        DayCount(DateTime(first.year, first.month, first.day + i), totals[i], threats[i]),
    ];
  }

  /// The warning signs found most often, most frequent first: (indicator id, checks).
  /// Verdicts saved before v1.1 have no signs and are not counted here.
  List<(String, int)> topSigns({int max = 5}) {
    final counts = <String, int>{};
    for (final entry in _entries) {
      for (final indicator in entry.verdict.indicators) {
        if (indicator.isDetected) counts[indicator.id] = (counts[indicator.id] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
    return [for (final e in sorted.take(max)) (e.key, e.value)];
  }

  /// How the checked content was given; entries without a known type are left out.
  Map<ContentKind, int> get byKind {
    final counts = <ContentKind, int>{};
    for (final entry in _entries) {
      final kind = entry.shownKind;
      if (kind != null) counts[kind] = (counts[kind] ?? 0) + 1;
    }
    return counts;
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
