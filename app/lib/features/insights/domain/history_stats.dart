import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/features/history/data/history_repository.dart';

/// Figures computed from the checks saved on this phone, and nothing else:
/// no estimate, no server-wide number.
class HistoryStats {
  const HistoryStats._({
    required this.total,
    required this.byLevel,
    required this.threatsLast7Days,
  });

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
    return HistoryStats._(total: entries.length, byLevel: byLevel, threatsLast7Days: recentThreats);
  }

  final int total;
  final Map<VerdictLevel, int> byLevel;

  /// Messages judged a scam in the last 7 days.
  final int threatsLast7Days;

  int get threats => byLevel[VerdictLevel.fraudulent]!;
  int get suspicious => byLevel[VerdictLevel.suspicious]!;
  bool get isEmpty => total == 0;
}
