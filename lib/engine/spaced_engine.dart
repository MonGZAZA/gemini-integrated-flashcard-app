import 'dart:math';

import '../models/card_progress.dart';
import '../models/attempt_record.dart';

/// Holds static spacing configuration (T0..T9).
class SpacedConfig {
  /// Durations from firstAttemptAt for T0..T9
  static final List<Duration> baseOffsets = [
    Duration.zero,               // T0
    const Duration(minutes: 20), // T1
    const Duration(hours: 12),   // T2
    const Duration(days: 1),     // T3
    const Duration(days: 3),     // T4
    const Duration(days: 7),     // T5
    const Duration(days: 15),    // T6
    const Duration(days: 30),    // T7
    const Duration(days: 90),    // T8 ~ 3 months
    const Duration(days: 180),   // T9 ~ 6 months
  ];

  /// Get absolute time for stage index (integer only)
  static DateTime timeForStage(DateTime first, int stageIndex) {
    stageIndex = max(0, min(stageIndex, baseOffsets.length - 1));
    return first.add(baseOffsets[stageIndex]);
  }

  /// Get absolute time for half stage T_n.5 (midpoint between T_n and T_{n+1})
  static DateTime timeForHalfStage(DateTime first, int n) {
    final start = timeForStage(first, n);
    final end = timeForStage(first, n + 1);
    final midMicros =
        start.microsecondsSinceEpoch +
            ((end.microsecondsSinceEpoch - start.microsecondsSinceEpoch) ~/ 2);
    return DateTime.fromMicrosecondsSinceEpoch(midMicros);
  }

  /// Classify attempt time between T_k and T_{k+1} with 70:30 split.
  ///
  /// Returns:
  /// - k   if in the first 70% of [T_k, T_{k+1})  (previous T zone)
  /// - k+1 if in the last 30% (next T zone)
  static int classifyBetween(DateTime first, DateTime attemptTime) {
    final times = List<DateTime>.generate(
      baseOffsets.length,
      (i) => timeForStage(first, i),
    );

    // If attempt after the last official T: lock to last
    if (attemptTime.isAfter(times.last)) {
      return times.length - 1;
    }

    // Find k such that attempt in [T_k, T_{k+1})
    for (var k = 0; k < times.length - 1; k++) {
      final tK = times[k];
      final tK1 = times[k + 1];
      if (!attemptTime.isBefore(tK) && attemptTime.isBefore(tK1)) {
        final total = tK1.difference(tK).inMicroseconds.toDouble();
        final done = attemptTime.difference(tK).inMicroseconds.toDouble();
        final ratio = done / total; // 0..1

        // 70% previous, 30% next
        if (ratio < 0.7) {
          return k; // previous
        } else {
          return k + 1; // next
        }
      }
    }

    // Before T0? Treat as T0
    return 0;
  }
}

class AttemptInput {
  final DateTime attemptTime;
  final bool correct;
  final double? secondsTaken;
  final bool fromNotification;

  AttemptInput({
    required this.attemptTime,
    required this.correct,
    required this.fromNotification,
    this.secondsTaken,
  });
}

/// Main engine to update CardProgress based on one attempt.
class SpacedEngine {
  /// Apply a new attempt to the card and return updated CardProgress.
  ///
  /// Implements:
  /// - T_n / T_n.5 logic
  /// - 70:30 previous/next window
  /// - <1s fast path (one-time)
  /// - >4s or wrong path (repeatable) -> T_n.5
  /// - notification reply: "reply" instead of seconds
  /// - If current stage is T_n.5: next always T_{n+1}
  static CardProgress applyAttempt({
    CardProgress? existing,
    required AttemptInput input,
  }) {
    // First ever attempt => set T0 and schedule T1
    if (existing == null) {
      final first = input.attemptTime;
      final next = SpacedConfig.timeForStage(first, 1); // T1
      final record = AttemptRecord(
        attemptedAt: input.attemptTime,
        source: input.fromNotification ? 'notification' : 'in_app',
        correct: input.correct,
        value: input.fromNotification && input.correct
            ? 'reply'
            : (input.secondsTaken?.toStringAsFixed(3) ?? 'unknown'),
      );
      return CardProgress(
        firstAttemptAt: first,
        currentStage: 'T0',
        nextDueAt: next,
        fastBoostUsed: false,
        attemptsByStage: {
          'T0': record,
        },
      );
    }

    final first = existing.firstAttemptAt;
    final currentStageKey = existing.currentStage;
    final double currentStageIndex = _parseStageIndex(currentStageKey);

    final source = input.fromNotification ? 'notification' : 'in_app';
    final recordValue = input.fromNotification && input.correct
        ? 'reply'
        : (input.secondsTaken?.toStringAsFixed(3) ?? 'unknown');

    final AttemptRecord record = AttemptRecord(
      attemptedAt: input.attemptTime,
      source: source,
      correct: input.correct,
      value: recordValue,
    );

    final bool isHalfStage = currentStageIndex % 1 != 0.0;
    final attempts = Map<String, AttemptRecord>.from(existing.attemptsByStage);

    // ---------- Case 1: current stage is T_n.5 ----------
    if (isHalfStage) {
      final int baseN = currentStageIndex.floor();

      // Always advance to T_{n+1} no matter what
      final int nextN = baseN + 1;
      final String halfKey = 'T${baseN}.5';
      final String nextKey = 'T$nextN';

      attempts[halfKey] = record;

      final nextDue = SpacedConfig.timeForStage(first, nextN);

      return existing.copyWith(
        currentStage: nextKey,
        nextDueAt: nextDue,
        attemptsByStage: attempts,
      );
    }

    // Now we are at T_n (full stage)
    final int n = currentStageIndex.toInt();
    final bool fastCorrect =
        input.correct && (input.secondsTaken != null && input.secondsTaken! < 1);
    final bool normalCorrect = input.correct &&
        ((input.secondsTaken ?? 2.0) >= 1.0 &&
            (input.secondsTaken ?? 2.0) <= 4.0);
    final bool slowOrWrong = !input.correct ||
        (input.secondsTaken != null && input.secondsTaken! > 4.0);

    // ---------- Case 2: slow or wrong -> T_n.5 (repeat allowed) ----------
    if (slowOrWrong) {
      final String halfKey = 'T${n}.5';
      final nextDue = SpacedConfig.timeForHalfStage(first, n);

      attempts[halfKey] = record;

      return existing.copyWith(
        currentStage: halfKey,
        nextDueAt: nextDue,
        attemptsByStage: attempts,
      );
    }

    // ---------- Case 3: ultra-fast (<1s) correct, one-time only ----------
    if (fastCorrect && !existing.fastBoostUsed) {
      final String halfKey = 'T${n}.5';
      final nextDue = SpacedConfig.timeForHalfStage(first, n);

      attempts[halfKey] = record;

      return existing.copyWith(
        currentStage: halfKey,
        nextDueAt: nextDue,
        fastBoostUsed: true,
        attemptsByStage: attempts,
      );
    }

    // If already used fastBoost, treat fastCorrect as "normalCorrect" below.

    // ---------- Case 4: normal 1–4s correct (and notification "reply") ----------
    // Apply 70:30 classification between T_k and T_{k+1}
    final int classified =
        SpacedConfig.classifyBetween(first, input.attemptTime);

    // If attempt falls in previous T zone (70%), do NOT rewrite old one.
    // Just keep the old stage and NOT add a new stage entry.
    if (classified <= n) {
      // Optionally you can still keep an "extra attempt" log under current T_n.
      attempts['T$n'] = record;

      return existing.copyWith(
        attemptsByStage: attempts,
      );
    }

    // Otherwise, classified == n+1 (next T zone), we register that new T.
    final int nextN = classified;
    final String nextKey = 'T$nextN';
    final nextDue = SpacedConfig.timeForStage(first, nextN);

    attempts[nextKey] = record;

    return existing.copyWith(
      currentStage: nextKey,
      nextDueAt: nextDue,
      attemptsByStage: attempts,
    );
  }

  /// Parse "T2" or "T2.5" -> 2.0 / 2.5
  static double _parseStageIndex(String key) {
    if (!key.startsWith('T')) return 0;
    final s = key.substring(1);
    return double.tryParse(s) ?? 0;
  }
}
