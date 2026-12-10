/// The fixed safety rule that gave the verdict's level (server: analysis/rules.py).
enum DecisionRule {
  blacklistedLink('BLACKLISTED_LINK'),
  lookalikeOnRiskySite('LOOKALIKE_ON_RISKY_SITE'),
  highScore('HIGH_SCORE'),
  mediumScore('MEDIUM_SCORE'),
  hiddenInstructions('HIDDEN_INSTRUCTIONS'),
  checkFailed('CHECK_FAILED'),
  noLinkWithSigns('NO_LINK_WITH_SIGNS'),
  noWarningSign('NO_WARNING_SIGN'),
  decisionModel('DECISION_MODEL'),
  modelNotSure('MODEL_NOT_SURE');

  const DecisionRule(this.code);
  final String code;

  /// Null for a rule this version of the app does not know (a newer server).
  static DecisionRule? tryParse(Object? code) {
    for (final rule in values) {
      if (rule.code == code) return rule;
    }
    return null;
  }
}

enum IndicatorStatus {
  /// The sign is in the message.
  detected('DETECTED'),

  /// Checked: the sign is not there.
  notDetected('NOT_DETECTED'),

  /// The check could not run (timeout, service down): not the same as "clean".
  unavailable('UNAVAILABLE'),

  /// Nothing to check (no link, the age of a .tn domain).
  notApplicable('NOT_APPLICABLE');

  const IndicatorStatus(this.code);
  final String code;

  static IndicatorStatus? tryParse(Object? code) {
    for (final status in values) {
      if (status.code == code) return status;
    }
    return null;
  }
}

enum Severity {
  high('HIGH'),
  medium('MEDIUM'),
  none('NONE');

  const Severity(this.code);
  final String code;

  static Severity parse(Object? code) =>
      values.firstWhere((s) => s.code == code, orElse: () => Severity.none);
}

/// One warning sign PhishGuard looks for, and what the checks found.
/// Built by the server from the evidence only, never by the AI.
class Indicator {
  const Indicator({
    required this.id,
    required this.status,
    required this.severity,
    required this.points,
    this.source,
    this.detail,
    this.matches = const [],
    this.checkedAt,
  });

  /// Fixed id (dangerous_link, urgency...): the app names it in the user's language.
  final String id;
  final IndicatorStatus status;
  final Severity severity;

  /// Points this sign added to the risk score.
  final int points;
  final String? source;
  final String? detail;

  /// Parts of the message, exactly as written, that triggered the sign.
  final List<String> matches;
  final DateTime? checkedAt;

  bool get isDetected => status == IndicatorStatus.detected;

  /// Null when the status is unknown to this version of the app (skipped, not a crash).
  static Indicator? tryFromJson(Map<String, dynamic> json) {
    final status = IndicatorStatus.tryParse(json['status']);
    final id = json['id'];
    if (status == null || id is! String) return null;
    return Indicator(
      id: id,
      status: status,
      severity: Severity.parse(json['severity']),
      points: (json['points'] as num?)?.toInt() ?? 0,
      source: json['source'] as String?,
      detail: json['detail'] as String?,
      matches: [for (final m in (json['matches'] as List<dynamic>? ?? const [])) m as String],
      checkedAt: json['checkedAt'] == null ? null : DateTime.parse(json['checkedAt'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'status': status.code,
        'severity': severity.code,
        'points': points,
        'source': source,
        'detail': detail,
        'matches': matches,
        'checkedAt': checkedAt?.toUtc().toIso8601String(),
      };
}
