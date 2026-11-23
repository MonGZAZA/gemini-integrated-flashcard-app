class AttemptRecord {
  /// When this attempt was made
  final DateTime attemptedAt;

  /// "in_app" or "notification"
  final String source;

  /// true = correct, false = wrong
  final bool correct;

  /// If source == "notification" and correct, store "reply" here.
  /// If in-app, store seconds taken as string (e.g. "1.23").
  final String value;

  AttemptRecord({
    required this.attemptedAt,
    required this.source,
    required this.correct,
    required this.value,
  });

  factory AttemptRecord.fromJson(Map<String, dynamic> json) {
    return AttemptRecord(
      attemptedAt: DateTime.parse(json['attemptedAt'] as String),
      source: json['source'] as String,
      correct: json['correct'] as bool,
      value: json['value'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'attemptedAt': attemptedAt.toIso8601String(),
      'source': source,
      'correct': correct,
      'value': value,
    };
  }
}
