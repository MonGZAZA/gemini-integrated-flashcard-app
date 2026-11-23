import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/flashcard.dart';
import 'models/answer_evaluation.dart';
import 'services/gemini_flashcard_service.dart';

/// ------------------------------------------------------
/// BACKGROUND HANDLER (for iOS background replies)
/// ------------------------------------------------------
@pragma('vm:entry-point')
Future<void> notificationTapBackground(
    NotificationResponse notificationResponse) async {
  final String? actionId = notificationResponse.actionId;
  final String? input = notificationResponse.input;

  debugPrint(
    '[BG] notificationTapBackground: actionId=$actionId, input=$input',
  );

  // Use the SAME grading logic as the foreground handler
  await NotificationService()
      .handleNotificationResponse(notificationResponse, source: 'background');
}

/// ------------------------------------------------------
/// PER-CARD STATS (used to pick notification questions)
/// ------------------------------------------------------
class CardStat {
  final String question;
  final String answer;
  int correctCount;
  int wrongCount;
  DateTime? lastWrongTime;
  DateTime? lastNotificationTime;
  DateTime? lastStudyTime;

  CardStat({
    required this.question,
    required this.answer,
    this.correctCount = 0,
    this.wrongCount = 0,
    this.lastWrongTime,
    this.lastNotificationTime,
    this.lastStudyTime,
  });
}

/// ------------------------------------------------------
/// RESULT OF A NOTIFICATION-BASED QUIZ
/// ------------------------------------------------------
class NotificationQuizResult {
  final String question;
  final String userAnswer;
  final AnswerEvaluation eval;
  final DateTime createdAt;

  NotificationQuizResult({
    required this.question,
    required this.userAnswer,
    required this.eval,
    required this.createdAt,
  });

  // ---------- JSON helpers for local persistence ----------
  Map<String, dynamic> toJson() {
    return {
      'question': question,
      'userAnswer': userAnswer,
      'eval': {
        'isCorrect': eval.isCorrect,
        'verdict': eval.verdict,
        'feedback': eval.feedback,
        'idealAnswer': eval.idealAnswer,
      },
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory NotificationQuizResult.fromJson(Map<String, dynamic> json) {
    final evalJsonRaw = json['eval'];
    final evalJson = evalJsonRaw is Map<String, dynamic>
        ? evalJsonRaw
        : <String, dynamic>{};

    return NotificationQuizResult(
      question: json['question']?.toString() ?? '',
      userAnswer: json['userAnswer']?.toString() ?? '',
      eval: AnswerEvaluation(
        isCorrect: evalJson['isCorrect'] == true,
        verdict: evalJson['verdict']?.toString() ?? '',
        feedback: evalJson['feedback']?.toString() ?? '',
        idealAnswer: evalJson['idealAnswer']?.toString() ?? '',
      ),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// ------------------------------------------------------
/// MAIN NOTIFICATION SERVICE
/// ------------------------------------------------------
class NotificationService {
  NotificationService._internal();
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// OLD: your original "lastReply" string (kept so nothing else breaks)
  final ValueNotifier<String?> lastReply = ValueNotifier<String?>(null);

  /// NEW: last notification-based QA (single latest)
  final ValueNotifier<NotificationQuizResult?> lastQuizResult =
      ValueNotifier<NotificationQuizResult?>(null);

  /// NEW: simple in-memory history of notification QAs (for HomePage list)
  final ValueNotifier<List<NotificationQuizResult>> quizHistory =
      ValueNotifier<List<NotificationQuizResult>>(<NotificationQuizResult>[]);

  /// Per-question stats across all studied flashcards
  final Map<String, CardStat> _cardStats = {};

  /// Simple cooldown so a used question won't reappear immediately
  static const Duration _notificationCooldown = Duration(minutes: 10);

  /// SharedPreferences key for quiz history
  static const String _prefsKeyQuizHistory =
      'flash_express_quiz_history_v1';

  bool _isLoadingHistory = false;

  Future<void> init() async {
    debugPrint('[NotificationService.init] START');

    DarwinInitializationSettings iosInitSettings =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
      notificationCategories: <DarwinNotificationCategory>[
        DarwinNotificationCategory(
          'text_reply_category',
          actions: <DarwinNotificationAction>[
            DarwinNotificationAction.text(
              'text_reply_action',
              'Reply',
              buttonTitle: 'Send',
              placeholder: 'Type your answer...',
            ),
          ],
        ),
      ],
    );

    InitializationSettings initSettings = InitializationSettings(
      iOS: iosInitSettings,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        // Foreground path
        handleNotificationResponse(response, source: 'foreground');
      },
      // Background path (iOS replies from lock screen / app killed)
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    // Load any previously saved recap history
    await reloadQuizHistoryFromStorage();

    debugPrint('[NotificationService.init] DONE');
  }

  /// ------------------------------------------------------
  /// RECORD STUDY RESULT (called from StudyPage)
  /// ------------------------------------------------------
  void recordStudyResult(
    Flashcard card,
    bool isCorrect,
    Duration timeTaken,
  ) {
    final key = card.question;
    final now = DateTime.now();

    final stat = _cardStats.putIfAbsent(
      key,
      () => CardStat(question: card.question, answer: card.answer),
    );

    if (isCorrect) {
      stat.correctCount++;
    } else {
      stat.wrongCount++;
      stat.lastWrongTime = now;
    }
    stat.lastStudyTime = now;

    debugPrint(
      '[NotificationService.recordStudyResult] '
      'q="${card.question}", isCorrect=$isCorrect, '
      'correctCount=${stat.correctCount}, wrongCount=${stat.wrongCount}',
    );
  }

  /// ------------------------------------------------------
  /// PICK A CARD FOR NOTIFICATION
  /// ------------------------------------------------------
  CardStat? _pickCardForNotification() {
    if (_cardStats.isEmpty) {
      debugPrint(
        '[NotificationService._pickCardForNotification] No stats yet -> null',
      );
      return null;
    }

    final now = DateTime.now();
    final statsList = _cardStats.values.toList();

    bool inCooldown(CardStat s) {
      if (s.lastNotificationTime == null) return false;
      final diff = now.difference(s.lastNotificationTime!);
      return diff < _notificationCooldown;
    }

    // 1) wrong answers, not in cooldown, latest wrong first
    final wrongCandidates =
        statsList.where((s) => s.wrongCount > 0 && !inCooldown(s)).toList();
    if (wrongCandidates.isNotEmpty) {
      wrongCandidates.sort((a, b) {
        final at = a.lastWrongTime ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bt = b.lastWrongTime ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bt.compareTo(at); // newest wrong first
      });
      final chosen = wrongCandidates.first;
      chosen.lastNotificationTime = now;
      debugPrint(
        '[NotificationService._pickCardForNotification] Chosen WRONG card="${chosen.question}"',
      );
      return chosen;
    }

    // 2) any studied, not in cooldown (least recently notified first)
    final freshCandidates =
        statsList.where((s) => !inCooldown(s)).toList();
    if (freshCandidates.isNotEmpty) {
      freshCandidates.sort((a, b) {
        final at =
            a.lastNotificationTime ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bt =
            b.lastNotificationTime ?? DateTime.fromMillisecondsSinceEpoch(0);
        return at.compareTo(bt);
      });
      final chosen = freshCandidates.first;
      chosen.lastNotificationTime = now;
      debugPrint(
        '[NotificationService._pickCardForNotification] Chosen FRESH card="${chosen.question}"',
      );
      return chosen;
    }

    // 3) everything in cooldown → random studied card
    final rand = Random();
    final chosen = statsList[rand.nextInt(statsList.length)];
    chosen.lastNotificationTime = now;
    debugPrint(
      '[NotificationService._pickCardForNotification] All in cooldown, random="${chosen.question}"',
    );
    return chosen;
  }

  /// ------------------------------------------------------
  /// REPLYABLE NOTIFICATION (debug button)
  /// ------------------------------------------------------
  Future<void> showDebugReplyableNotification() async {
    debugPrint(
      '[NotificationService.showDebugReplyableNotification] START stats=${_cardStats.length}',
    );

    final CardStat? stat = _pickCardForNotification();
    String questionText;
    String correctAnswer;

    if (stat != null) {
      questionText = stat.question;
      correctAnswer = stat.answer;
    } else {
      // If user hasn't studied anything yet
      questionText = 'Who discovered law of gravity?';
      correctAnswer = 'Isaac Newton';
    }

    final payloadMap = {
      'type': 'flashcard_quiz',
      'q': questionText,
      'a': correctAnswer,
    };
    final payloadStr = jsonEncode(payloadMap);

    final iosDetails = DarwinNotificationDetails(
      categoryIdentifier: 'text_reply_category',
    );

    final notificationDetails = NotificationDetails(
      iOS: iosDetails,
    );

    debugPrint(
      '[NotificationService.showDebugReplyableNotification] Showing notification with question="$questionText"',
    );

    await _plugin.show(
      0,
      'FlashEXPress',
      questionText,
      notificationDetails,
      payload: payloadStr,
    );

    debugPrint(
      '[NotificationService.showDebugReplyableNotification] _plugin.show DONE',
    );
  }

  /// ------------------------------------------------------
  /// LOCAL STORAGE HELPERS
  /// ------------------------------------------------------
  Future<void> _saveQuizHistoryToStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = quizHistory.value.map((e) => e.toJson()).toList();
      final jsonStr = jsonEncode(jsonList);
      await prefs.setString(_prefsKeyQuizHistory, jsonStr);
      debugPrint(
        '[NotificationService] Saved quiz history (${quizHistory.value.length}) to SharedPreferences.',
      );
    } catch (e) {
      debugPrint(
        '[NotificationService] Error saving quiz history: $e',
      );
    }
  }

Future<void> reloadQuizHistoryFromStorage() async {
  if (_isLoadingHistory) return; // prevent spam from multiple builds
  _isLoadingHistory = true;
  try {
    final prefs = await SharedPreferences.getInstance();

    // 🟢 IMPORTANT: refresh from native storage so we see
    // what the background isolate wrote.
    await prefs.reload();

    final jsonStr = prefs.getString(_prefsKeyQuizHistory);

    if (jsonStr == null || jsonStr.isEmpty) {
      debugPrint('[NotificationService] No stored quiz history found.');
      quizHistory.value = <NotificationQuizResult>[];
      lastQuizResult.value = null;
      return;
    }

    final decoded = jsonDecode(jsonStr);
    if (decoded is! List) {
      debugPrint(
        '[NotificationService] Stored quiz history is not a List, ignoring.',
      );
      quizHistory.value = <NotificationQuizResult>[];
      lastQuizResult.value = null;
      return;
    }

    final List<NotificationQuizResult> loaded = decoded
        .map((e) => e as Map<String, dynamic>)
        .map(NotificationQuizResult.fromJson)
        .toList();

    quizHistory.value = loaded;
    if (loaded.isNotEmpty) {
      lastQuizResult.value = loaded.last;
    } else {
      lastQuizResult.value = null;
    }

    debugPrint(
      '[NotificationService] Loaded quiz history from SharedPreferences (len=${loaded.length}).',
    );
  } catch (e) {
    debugPrint(
      '[NotificationService] Error loading quiz history: $e',
    );
    // optional: clear in-memory if load fails
    quizHistory.value = <NotificationQuizResult>[];
    lastQuizResult.value = null;
  } finally {
    _isLoadingHistory = false;
  }
}

  Future<void> clearQuizHistory() async {
    try {
      // Clear in-memory state
      quizHistory.value = <NotificationQuizResult>[];
      lastQuizResult.value = null;

      // Clear SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKeyQuizHistory);

      debugPrint(
        '[NotificationService] Cleared quiz history and removed SharedPreferences key.',
      );
    } catch (e) {
      debugPrint(
        '[NotificationService] Error clearing quiz history: $e',
      );
    }
  }

  /// ------------------------------------------------------
  /// SHARED HANDLER (foreground + background)
  ///
  /// `source` is just for debug: 'foreground' / 'background'
  /// ------------------------------------------------------
  Future<void> handleNotificationResponse(
    NotificationResponse response, {
    String source = 'foreground',
  }) async {
    final String? actionId = response.actionId;
    final String? input = response.input;
    final String? payloadStr = response.payload;

    debugPrint(
      '[NotificationService.handleNotificationResponse] ENTER '
      '(source=$source, actionId=$actionId, input="$input", payload=$payloadStr)',
    );

    // Only handle the reply action
    if (actionId != 'text_reply_action') {
      debugPrint(
        '[NotificationService.handleNotificationResponse] Not a text_reply_action, skipping.',
      );
      return;
    }

    final String userAnswer = (input ?? '').trim();
    if (userAnswer.isEmpty) {
      debugPrint(
        '[NotificationService.handleNotificationResponse] Empty reply, skipping.',
      );
      return;
    }

    if (payloadStr == null) {
      debugPrint(
        '[NotificationService.handleNotificationResponse] No payload on response, skipping.',
      );
      return;
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(payloadStr) as Map<String, dynamic>;
    } catch (e) {
      debugPrint(
        '[NotificationService.handleNotificationResponse] Failed to decode payload: $e',
      );
      return;
    }

    if (data['type'] != 'flashcard_quiz') {
      debugPrint(
        '[NotificationService.handleNotificationResponse] Payload type is not flashcard_quiz, skipping.',
      );
      return;
    }

    final String question = data['q']?.toString() ?? '';
    final String correctAnswer = data['a']?.toString() ?? '';

    if (question.isEmpty || correctAnswer.isEmpty) {
      debugPrint(
        '[NotificationService.handleNotificationResponse] question or answer missing in payload, skipping.',
      );
      return;
    }

    // Update the old simple lastReply too, if you still use it anywhere
    lastReply.value = userAnswer;

    // Debug: show exactly what we are sending to Gemini
    debugPrint(
      '[NotificationService.handleNotificationResponse] Sending to Gemini for grading '
      '(source=$source):\n'
      '  Question: $question\n'
      '  Reference answer: $correctAnswer\n'
      '  User answer: $userAnswer',
    );

    try {
      final AnswerEvaluation eval =
          await GeminiFlashcardService.instance.gradeAnswer(
        question: question,
        correctAnswer: correctAnswer,
        userAnswer: userAnswer,
      );

      debugPrint(
        '[NotificationService.handleNotificationResponse] Gemini eval complete (source=$source):\n'
        '  isCorrect=${eval.isCorrect}\n'
        '  verdict=${eval.verdict}\n'
        '  feedback="${eval.feedback}"\n'
        '  idealAnswer="${eval.idealAnswer}"',
      );

      // Update stats for this question as well
      final now = DateTime.now();
      final stat = _cardStats.putIfAbsent(
        question,
        () => CardStat(question: question, answer: correctAnswer),
      );
      if (eval.isCorrect) {
        stat.correctCount++;
      } else {
        stat.wrongCount++;
        stat.lastWrongTime = now;
      }
      stat.lastStudyTime = now;

      // Build result object
      final result = NotificationQuizResult(
        question: question,
        userAnswer: userAnswer,
        eval: eval,
        createdAt: DateTime.now(),
      );

      // 👉 Update single last result
      lastQuizResult.value = result;

      // 👉 Append to simple history (keep last 20)
      final List<NotificationQuizResult> newHistory =
          List<NotificationQuizResult>.from(quizHistory.value)..add(result);
      if (newHistory.length > 20) {
        newHistory.removeAt(0);
      }
      quizHistory.value = newHistory;

      // Persist to local storage so UI isolate can see background updates
      await _saveQuizHistoryToStorage();

      debugPrint(
        '[NotificationService.handleNotificationResponse] lastQuizResult & quizHistory updated (len=${quizHistory.value.length}, source=$source).',
      );
    } catch (e) {
      debugPrint(
        '[NotificationService.handleNotificationResponse] Error during Gemini grading (source=$source): $e',
      );

      // Still show something on HomePage even if AI failed
      final fallbackEval = AnswerEvaluation(
        isCorrect: false,
        verdict: 'ผิด',
        feedback: 'เกิดข้อผิดพลาดในการตรวจคำตอบด้วย AI.',
        idealAnswer: correctAnswer,
      );

      final result = NotificationQuizResult(
        question: question,
        userAnswer: userAnswer,
        eval: fallbackEval,
        createdAt: DateTime.now(),
      );

      lastQuizResult.value = result;

      final List<NotificationQuizResult> newHistory =
          List<NotificationQuizResult>.from(quizHistory.value)..add(result);
      if (newHistory.length > 20) {
        newHistory.removeAt(0);
      }
      quizHistory.value = newHistory;

      await _saveQuizHistoryToStorage();

      debugPrint(
        '[NotificationService.handleNotificationResponse] lastQuizResult & quizHistory updated with fallback eval (len=${quizHistory.value.length}, source=$source).',
      );
    }
  }
}
