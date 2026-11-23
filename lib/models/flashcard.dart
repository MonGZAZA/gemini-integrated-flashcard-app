import 'card_progress.dart';

class Flashcard {
  final String question;
  final String answer;

  /// Per-card spaced repetition info (can be null for brand-new cards)
  CardProgress? progress;

  Flashcard({
    required this.question,
    required this.answer,
    this.progress,
  });

  factory Flashcard.fromJson(Map<String, dynamic> json) {
    return Flashcard(
      question: json['question'] as String,
      answer: json['answer'] as String,
      progress: json['progress'] != null
          ? CardProgress.fromJson(
              json['progress'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'question': question,
      'answer': answer,
      if (progress != null) 'progress': progress!.toJson(),
    };
  }

  Flashcard copyWith({
    String? question,
    String? answer,
    CardProgress? progress,
  }) {
    return Flashcard(
      question: question ?? this.question,
      answer: answer ?? this.answer,
      progress: progress ?? this.progress,
    );
  }
}
