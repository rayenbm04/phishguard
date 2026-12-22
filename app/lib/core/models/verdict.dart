import 'advice.dart';
import 'enums.dart';
import 'indicator.dart';
import 'reason.dart';

/// The answer of POST /analyse.
class Verdict {
  const Verdict({
    required this.id,
    required this.level,
    required this.riskScore,
    required this.summary,
    required this.checkedAt,
    required this.reasons,
    required this.advice,
    this.decidedBy,
    this.indicators = const [],
  });

  final String id;
  final VerdictLevel level;
  final int riskScore;
  final String summary;
  final DateTime checkedAt;
  final List<Reason> reasons;
  final List<Advice> advice;

  /// The fixed rule that gave the level. Null in verdicts saved before v1.1.
  final DecisionRule? decidedBy;

  /// Every warning sign checked, detected first. Empty in verdicts saved before v1.1.
  final List<Indicator> indicators;

  /// The parts of the message that triggered a detected sign.
  List<String> get highlights => [
        for (final i in indicators)
          if (i.isDetected) ...i.matches,
      ];

  factory Verdict.fromJson(Map<String, dynamic> json) => Verdict(
        id: json['id'] as String,
        level: VerdictLevel.fromJson(json['level'] as String),
        riskScore: json['riskScore'] as int,
        summary: json['summary'] as String,
        checkedAt: DateTime.parse(json['checkedAt'] as String),
        reasons: (json['reasons'] as List<dynamic>)
            .map((r) => Reason.fromJson(r as Map<String, dynamic>))
            .toList(),
        advice: (json['advice'] as List<dynamic>)
            .map((a) => Advice.fromJson(a as Map<String, dynamic>))
            .toList(),
        decidedBy: DecisionRule.tryParse(json['decidedBy']),
        indicators: [
          for (final i in (json['indicators'] as List<dynamic>? ?? const []))
            ?Indicator.tryFromJson(i as Map<String, dynamic>),
        ],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'level': level.toJson(),
        'riskScore': riskScore,
        'summary': summary,
        'checkedAt': checkedAt.toUtc().toIso8601String(),
        'reasons': reasons.map((r) => r.toJson()).toList(),
        'advice': advice.map((a) => a.toJson()).toList(),
        'decidedBy': decidedBy?.code,
        'indicators': indicators.map((i) => i.toJson()).toList(),
      };
}
