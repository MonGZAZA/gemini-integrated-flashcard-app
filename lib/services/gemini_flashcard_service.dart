import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';

import '../models/flashcard.dart';
import '../models/answer_evaluation.dart';

class GeminiFlashcardService {
  GeminiFlashcardService._();
  static final GeminiFlashcardService instance = GeminiFlashcardService._();

  // *** USE YOUR REAL KEY HERE (you already had this working) ***
  static const String _apiKey = 'YOURGEMINIAPI';

  // Model id – same family you used in Python
  static const String _modelId = 'gemini-2.5-flash';

  // -------------------------------
  //  FLASHCARD GENERATION (AI SET)
  // -------------------------------
  Future<List<Flashcard>> generateFlashcards({
    required int nCards,
    required String level,
    String? prompt,
    File? file,
  }) async {
    if ((prompt == null || prompt.trim().isEmpty) && file == null) {
      throw ArgumentError('ต้องมีอย่างน้อย prompt หรือ file อย่างใดอย่างหนึ่ง');
    }

    final buffer = StringBuffer();

    buffer.writeln(
      'You are a flashcard generator. '
      'You will receive optional file contents and/or a user prompt. '
      'Your task is to create clear question-and-answer flashcards.',
    );

    buffer.writeln(
      'Generate around $nCards cards. '
      'Adjust the difficulty of questions and answers to match the specified Thai education level. '
      'The target difficulty level is: $level.',
    );

    buffer.writeln(
      'Use vocabulary, concepts, and sentence complexity appropriate for this level. '
      'Keep both questions and answers concise and focused only on essential points. '
      'Avoid filler sentences and unnecessary explanations.',
    );

    if (file != null && prompt != null && prompt.trim().isNotEmpty) {
      buffer.writeln(
        'The uploaded file provides the scope of knowledge. '
        'Use only information from that file to fulfill the following user request. '
        'Focus the flashcards on the topics specified by the user request.',
      );
    } else if (file != null && (prompt == null || prompt.trim().isEmpty)) {
      buffer.writeln(
        'Use only the uploaded file to create flashcards summarizing the most important points from the file.',
      );
    } else {
      buffer.writeln(
        'There is no file given. Use only the user prompt to create flashcards.',
      );
    }

    buffer.writeln(
      'Respond STRICTLY as JSON in the following format, with no additional text or commentary: '
      '{ "cards": [ { "question": "string", "answer": "string" }, ... ] } '
      'Do not wrap the JSON in markdown or backticks.',
    );

    if (prompt != null && prompt.trim().isNotEmpty) {
      buffer.writeln('\nUser request:\n$prompt');
    }

    final String instructionText = buffer.toString();

    final List<Map<String, dynamic>> parts = [];

    // File part (optional)
    if (file != null) {
      final bytes = await file.readAsBytes();
      final base64Data = base64Encode(bytes);
      final mimeType = lookupMimeType(file.path) ?? 'application/octet-stream';

      parts.add({
        'inlineData': {
          'mimeType': mimeType,
          'data': base64Data,
        },
      });
    }

    // Text instruction part
    parts.add({
      'text': instructionText,
    });

    final body = {
      'contents': [
        {
          'role': 'user',
          'parts': parts,
        }
      ],
      'generationConfig': {
        'temperature': 0.4,
        'maxOutputTokens': 4096,
        // important: correct snake_case so API enforces JSON
        'response_mime_type': 'application/json',
      },
    };

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$_modelId:generateContent?key=$_apiKey',
    );

    final resp = await http.post(
      uri,
      headers: {'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode(body),
    );

    if (resp.statusCode != 200) {
      throw Exception(
        'Gemini error: HTTP ${resp.statusCode} - ${resp.body}',
      );
    }

    final Map<String, dynamic> data = jsonDecode(resp.body);

    if (data['candidates'] == null ||
        (data['candidates'] as List).isEmpty) {
      throw Exception('Gemini returned no candidates.');
    }

    final firstCandidate = (data['candidates'] as List).first;
    final content = firstCandidate['content'] as Map<String, dynamic>?;
    if (content == null || content['parts'] == null) {
      throw Exception('Gemini response missing content parts.');
    }

    final partsList = content['parts'] as List<dynamic>;
    final rawText = partsList
        .map((p) => (p as Map<String, dynamic>)['text'] ?? '')
        .join('');

    final jsonString = _extractJson(rawText);

    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(jsonString) as Map<String, dynamic>;
    } catch (e) {
      throw Exception('Failed to parse JSON from Gemini (flashcards): $e\nRaw: $rawText\nExtracted: $jsonString');
    }

    if (decoded['cards'] == null || decoded['cards'] is! List) {
      throw Exception('JSON does not contain "cards" list.');
    }

    final List<dynamic> cardsJson = decoded['cards'] as List<dynamic>;
    final List<Flashcard> cards = cardsJson.map((c) {
      final map = c as Map<String, dynamic>;
      final q = map['question']?.toString() ?? '';
      final a = map['answer']?.toString() ?? '';
      if (q.isEmpty || a.isEmpty) {
        throw Exception('Card has empty question or answer: $map');
      }
      return Flashcard(question: q, answer: a);
    }).toList();

    return cards;
  }

  // -------------------------------
  //  ANSWER GRADING + EXPLANATION
  // -------------------------------

  static const String _gradingInstruction = '''
You are a Thai-speaking teacher helping a high-school student learn with flashcards.
Your job is not only to judge correct or incorrect, but especially to TEACH why the reference answer is correct
and how it connects to the question.

GRADING PRINCIPLES:
- Decide whether the student's answer is correct or incorrect based on meaning and key ideas, not exact wording.
- Only two outcomes for "verdict": "ถูกต้อง" or "ผิด".
- Accept alternative correct explanations that keep the same meaning.
- If the answer is incomplete, off-topic, or clearly wrong, treat it as incorrect.

FEEDBACK RULES (VERY IMPORTANT):
- "feedback" must be 2–5 sentences in Thai.
- Start by briefly summarizing what the question is asking.
- Then explain the key concepts or reasoning that lead to the reference answer.
- Show WHY the reference answer is correct and how it relates to the question.
- If helpful, mention common misunderstandings and why they are wrong.
- Do NOT just say "คำตอบที่ถูกคือ X" without explanation.
- Use simple, clear Thai suitable for a secondary school student.

IDEAL_ANSWER RULES:
- "ideal_answer" should be 1–2 sentences in Thai that could stand alone as a model answer.
- It should not be just a single word or phrase on its own.
- If the correct answer is very short (e.g., just a term or name), wrap it in a brief explanation sentence.

SPECIAL CASE (WHEN STUDENT ANSWER IS UNKNOWN):
- Sometimes the student answer text will simply say that the student was wrong or not sure (e.g. "ผู้เรียนตอบผิด").
- In that case, still treat the student answer as incorrect, and focus on giving a clear, helpful explanation as above.

OUTPUT RULES:
Return ONLY JSON with exactly four fields: is_correct, verdict, feedback, ideal_answer.
- is_correct: boolean
- verdict: "ถูกต้อง" or "ผิด"
- feedback: explanation in Thai following the rules above
- ideal_answer: short model answer in Thai following the rules above

No markdown. No extra fields. No commentary outside the JSON.
''';

  Future<AnswerEvaluation> gradeAnswer({
    required String question,
    required String correctAnswer,
    required String userAnswer,
  }) async {
    try {
      final prompt = StringBuffer()
        ..writeln(_gradingInstruction)
        ..writeln()
        ..writeln('Question: $question')
        ..writeln('Reference Answer: $correctAnswer')
        ..writeln('Student Answer: $userAnswer');

      final body = {
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': prompt.toString()},
            ],
          },
        ],
        'generationConfig': {
          'temperature': 0.2,
          'maxOutputTokens': 1024,
          // important: correct snake_case so API enforces JSON
          'response_mime_type': 'application/json',
        },
      };

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$_modelId:generateContent?key=$_apiKey',
      );

      final resp = await http.post(
        uri,
        headers: {'Content-Type': 'application/json; charset=utf-8'},
        body: jsonEncode(body),
      );

      if (resp.statusCode != 200) {
        throw Exception(
          'Gemini grading error: HTTP ${resp.statusCode} - ${resp.body}',
        );
      }

      final Map<String, dynamic> data = jsonDecode(resp.body);

      if (data['candidates'] == null ||
          (data['candidates'] as List).isEmpty) {
        throw Exception('Gemini returned no grading candidates.');
      }

      final firstCandidate = (data['candidates'] as List).first;
      final content = firstCandidate['content'] as Map<String, dynamic>?;
      if (content == null || content['parts'] == null) {
        throw Exception('Gemini grading response missing content parts.');
      }

      final partsList = content['parts'] as List<dynamic>;
      final rawText = partsList
          .map((p) => (p as Map<String, dynamic>)['text'] ?? '')
          .join('');

      final jsonString = _extractJson(rawText);

      Map<String, dynamic> decoded;
      try {
        decoded = jsonDecode(jsonString) as Map<String, dynamic>;
      } catch (e) {
        throw Exception(
          'Failed to parse grading JSON: $e\nRaw: $rawText\nExtracted: $jsonString',
        );
      }

      return AnswerEvaluation.fromJson(decoded);
    } catch (e, st) {
      // 🔒 Do NOT let errors escape to callers anymore.
      // This prevents "Failed to parse grading JSON" and "missing content parts"
      // from breaking the app. Callers still get a valid AnswerEvaluation.
      print(
        '[GeminiFlashcardService.gradeAnswer] Error during grading: $e',
      );
      print(st);

      return AnswerEvaluation(
        isCorrect: false,
        verdict: 'ผิด',
        feedback: 'เกิดข้อผิดพลาดในการตรวจคำตอบด้วย AI.',
        idealAnswer: correctAnswer,
      );
    }
  }

  // -------------------------------
  //  HELPER: robust JSON extraction
  // -------------------------------
  String _extractJson(String raw) {
    final trimmed = raw.trim();

    // 1) Easiest: try to parse the whole thing as JSON
    try {
      jsonDecode(trimmed);
      return trimmed;
    } catch (_) {
      // ignore, we'll try other strategies
    }

    // 2) Look for ```json fenced block
    final fencedJson = RegExp(
      r'```json([\s\S]*?)```',
      multiLine: true,
    ).firstMatch(trimmed);
    if (fencedJson != null) {
      final candidate = fencedJson.group(1)!.trim();
      try {
        jsonDecode(candidate);
        return candidate;
      } catch (_) {
        // fall through
      }
    }

    // 3) Look for generic ``` fenced block
    final fenced = RegExp(
      r'```([\s\S]*?)```',
      multiLine: true,
    ).firstMatch(trimmed);
    if (fenced != null) {
      final candidate = fenced.group(1)!.trim();
      try {
        jsonDecode(candidate);
        return candidate;
      } catch (_) {
        // fall through
      }
    }

    // 4) Last resort: brace-matching from the first '{'
    final firstBraceIndex = trimmed.indexOf('{');
    if (firstBraceIndex != -1) {
      int depth = 0;
      for (int i = firstBraceIndex; i < trimmed.length; i++) {
        final ch = trimmed[i];
        if (ch == '{') {
          depth++;
        } else if (ch == '}') {
          depth--;
          if (depth == 0) {
            final candidate = trimmed.substring(firstBraceIndex, i + 1);
            try {
              jsonDecode(candidate);
              return candidate;
            } catch (_) {
              // ignore and break; nothing else to do
              break;
            }
          }
        }
      }
    }

    // 5) If everything fails, return trimmed (jsonDecode will throw, with full context)
    return trimmed;
  }
}
