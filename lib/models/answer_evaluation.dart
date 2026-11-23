class AnswerEvaluation {
  final bool isCorrect;
  final String verdict;     // 'ถูกต้อง' หรือ 'ผิด'
  final String feedback;    // คำอธิบายสั้น ๆ ภาษาไทย
  final String idealAnswer; // เฉลยที่ดี กระชับ ภาษาไทย

  AnswerEvaluation({
    required this.isCorrect,
    required this.verdict,
    required this.feedback,
    required this.idealAnswer,
  });

  factory AnswerEvaluation.fromJson(Map<String, dynamic> json) {
    return AnswerEvaluation(
      isCorrect: json['is_correct'] as bool? ?? false,
      verdict: json['verdict']?.toString() ?? '',
      feedback: json['feedback']?.toString() ?? '',
      idealAnswer: json['ideal_answer']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'is_correct': isCorrect,
      'verdict': verdict,
      'feedback': feedback,
      'ideal_answer': idealAnswer,
    };
  }
}
