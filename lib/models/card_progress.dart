import 'dart:convert';

import 'attempt_record.dart';

/// Represents one card’s spaced repetition state.
class CardProgress {
  /// First time user *actually* attempted this card
  final DateTime firstAttemptAt;

  /// Current stage key: "T0", "T1", "T2.5", ...
  final String currentStage;

  /// Next scheduled time to ask this card
  final DateTime nextDueAt;

  /// Whether the ultra-fast (<1s) path has been used once
  final bool fastBoostUsed;

  /// Map of "T0", "T1", "T1.5", ... -> AttemptRecord
  /// Only stages that have actually been *registered* are stored.
  final Map<String, AttemptRecord> attemptsByStage;

  CardProgress({
    required this.firstAttemptAt,
    required this.currentStage,
    required this.nextDueAt,
    this.fastBoostUsed = false,
    Map<String, AttemptRecord>? attemptsByStage,
  }) : attemptsByStage = attemptsByStage ?? {};

  factory CardProgress.fromJson(Map<String, dynamic> json) {
    final attemptsJson = json['attemptsByStage'] as Map<String, dynamic>? ?? {};
    return CardProgress(
      firstAttemptAt: DateTime.parse(json['firstAttemptAt'] as String),
      currentStage: json['currentStage'] as String,
      nextDueAt: DateTime.parse(json['nextDueAt'] as String),
      fastBoostUsed: json['fastBoostUsed'] as bool? ?? false,
      attemptsByStage: attemptsJson.map(
        (k, v) => MapEntry(
          k,
          AttemptRecord.fromJson(v as Map<String, dynamic>),
        ),
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'firstAttemptAt': firstAttemptAt.toIso8601String(),
      'currentStage': currentStage,
      'nextDueAt': nextDueAt.toIso8601String(),
      'fastBoostUsed': fastBoostUsed,
      'attemptsByStage': attemptsByStage.map(
        (k, v) => MapEntry(k, v.toJson()),
      ),
    };
  }

  CardProgress copyWith({
    DateTime? firstAttemptAt,
    String? currentStage,
    DateTime? nextDueAt,
    bool? fastBoostUsed,
    Map<String, AttemptRecord>? attemptsByStage,
  }) {
    return CardProgress(
      firstAttemptAt: firstAttemptAt ?? this.firstAttemptAt,
      currentStage: currentStage ?? this.currentStage,
      nextDueAt: nextDueAt ?? this.nextDueAt,
      fastBoostUsed: fastBoostUsed ?? this.fastBoostUsed,
      attemptsByStage: attemptsByStage ?? this.attemptsByStage,
    );
  }
}
