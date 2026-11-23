import 'flashcard.dart';

class FlashcardSet {
  /// Simple stable id (default to title if not provided)
  final String id;
  final String title;
  final List<Flashcard> cards;

  FlashcardSet({
    String? id,
    required this.title,
    required this.cards,
  }) : id = id ?? title;

  factory FlashcardSet.fromJson(Map<String, dynamic> json) {
    return FlashcardSet(
      id: json['id'] as String?,
      title: json['title'] as String,
      cards: (json['cards'] as List<dynamic>)
          .map((c) => Flashcard.fromJson(c as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'cards': cards.map((c) => c.toJson()).toList(),
    };
  }

  FlashcardSet copyWith({
    String? id,
    String? title,
    List<Flashcard>? cards,
  }) {
    return FlashcardSet(
      id: id ?? this.id,
      title: title ?? this.title,
      cards: cards ?? this.cards,
    );
  }

  /// Your default sample 20Q set as a helper
  static FlashcardSet defaultSample() {
    return FlashcardSet(
      id: 'sample_20',
      title: 'Sample 20 Q Set',
      cards: [
        Flashcard(question: 'Capital of France?', answer: 'Paris'),
        Flashcard(question: '7 × 8 = ?', answer: '56'),
        Flashcard(question: 'Chemical symbol for water?', answer: 'H2O'),
        Flashcard(
            question: 'Largest planet in our solar system?',
            answer: 'Jupiter'),
        Flashcard(question: 'Square root of 81?', answer: '9'),
        Flashcard(question: 'Who wrote "1984"?', answer: 'George Orwell'),
        Flashcard(
            question: 'Speed of light is about 3×10^? m/s', answer: '8'),
        Flashcard(
            question: 'What gas do plants absorb?',
            answer: 'Carbon dioxide'),
        Flashcard(question: 'Opposite of "increase"?', answer: 'Decrease'),
        Flashcard(question: 'Binary of 2 is?', answer: '10'),
        Flashcard(question: 'Primary language of Thailand?', answer: 'Thai'),
        Flashcard(question: 'pi ≈ ?', answer: '3.14'),
        Flashcard(
            question: 'Red + blue = what color?', answer: 'Purple'),
        Flashcard(question: 'CPU stands for?',
            answer: 'Central Processing Unit'),
        Flashcard(
            question: 'HTTP stands for?',
            answer: 'HyperText Transfer Protocol'),
        Flashcard(
            question: 'Continent with the Sahara Desert?',
            answer: 'Africa'),
        Flashcard(question: '5! (5 factorial) = ?', answer: '120'),
        Flashcard(
            question: 'Electron charge is positive or negative?',
            answer: 'Negative'),
        Flashcard(
            question: 'Language primarily used for Flutter?',
            answer: 'Dart'),
        Flashcard(question: 'OS used on iPhone?', answer: 'iOS'),
      ],
    );
  }
}
