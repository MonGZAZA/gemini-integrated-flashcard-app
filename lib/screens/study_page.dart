import 'package:flutter/material.dart';
import '../models/flashcard.dart';
import '../models/answer_evaluation.dart';
import '../services/gemini_flashcard_service.dart';
import '../notification_service.dart';
import 'summary_page.dart';

class StudyPage extends StatefulWidget {
  final List<Flashcard> cards;

  const StudyPage({
    super.key,
    required this.cards,
  });

  @override
  State<StudyPage> createState() => _StudyPageState();
}

class _StudyPageState extends State<StudyPage> {
  int _currentIndex = 0;

  bool _showingAnswer = false; // false = question, true = answer

  int _correctCount = 0;
  int _wrongCount = 0;

  late DateTime _questionStartTime;
  late List<Duration> _answerTimes; // per-question time for this set (this session)
  late List<bool?> _isCorrect;      // per-question correctness: true/false/null

  bool _handlingWrong = false;      // for loading indicator & preventing double-tap

  @override
  void initState() {
    super.initState();

    if (widget.cards.isNotEmpty) {
      // initialize timing & correctness storage for this set (this session)
      _answerTimes = List<Duration>.filled(
        widget.cards.length,
        Duration.zero,
        growable: false,
      );
      _isCorrect = List<bool?>.filled(
        widget.cards.length,
        null,
        growable: false,
      );

      // start timing first question
      _questionStartTime = DateTime.now();
    } else {
      _answerTimes = [];
      _isCorrect = [];
    }
  }

  void _restartTimerForCurrentCard() {
    _questionStartTime = DateTime.now();
  }

  void _finishSession() {
    // After last card answered: go to summary
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => SummaryPage(
          cards: widget.cards,
          answerTimes: _answerTimes,
          isCorrect: _isCorrect,
        ),
      ),
    );
  }

  void _goToNextCardOrFinish() {
    if (widget.cards.isEmpty) return;

    final isLast = _currentIndex == widget.cards.length - 1;
    if (isLast) {
      _finishSession();
    } else {
      setState(() {
        _currentIndex++;
        _showingAnswer = false;
      });
      _restartTimerForCurrentCard();
    }
  }

  void _onSubmit() {
    // Only works when we are still on question side
    if (_showingAnswer || widget.cards.isEmpty) return;

    final now = DateTime.now();
    final elapsed = now.difference(_questionStartTime);

    // Save time for this question
    _answerTimes[_currentIndex] = elapsed;

    // Debug print timing info (just time, correctness comes after user marks)
    final seconds = elapsed.inMilliseconds / 1000.0;
    final currentCard = widget.cards[_currentIndex];
    debugPrint(
      'Timing | Card ${_currentIndex + 1}/${widget.cards.length} '
      '("${currentCard.question}") took ${seconds.toStringAsFixed(2)} seconds '
      'before submit.',
    );

    setState(() {
      _showingAnswer = true;
    });
  }

  void _markCorrect() {
    if (!_showingAnswer || widget.cards.isEmpty) return; // must have seen the answer first

    final idx = _currentIndex;
    final duration = _answerTimes[idx];
    final seconds = duration.inMilliseconds / 1000.0;
    final card = widget.cards[idx];

    // Save correctness
    _isCorrect[idx] = true;

    debugPrint(
      'Result | Card ${idx + 1}/${widget.cards.length} '
      '("${card.question}") took ${seconds.toStringAsFixed(2)} seconds, '
      'correct=true',
    );

    // record this correct attempt for notification scheduling
    NotificationService().recordStudyResult(card, true, duration);

    setState(() {
      _correctCount++;
    });
    _goToNextCardOrFinish();
  }

  Future<void> _markWrong() async {
    if (!_showingAnswer || widget.cards.isEmpty) return; // must have seen the answer first
    if (_handlingWrong) return; // prevent double trigger

    setState(() {
      _handlingWrong = true;
    });

    final idx = _currentIndex;
    final duration = _answerTimes[idx];
    final seconds = duration.inMilliseconds / 1000.0;
    final card = widget.cards[idx];

    // Save correctness
    _isCorrect[idx] = false;

    debugPrint(
      'Result | Card ${idx + 1}/${widget.cards.length} '
      '("${card.question}") took ${seconds.toStringAsFixed(2)} seconds, '
      'correct=false',
    );

    // record this wrong attempt for notification scheduling
    NotificationService().recordStudyResult(card, false, duration);

    setState(() {
      _wrongCount++;
    });

    try {
      // We don't know the exact student answer in this mode (self-graded),
      // so we explicitly tell the model that the student marked themselves wrong.
      final AnswerEvaluation eval =
          await GeminiFlashcardService.instance.gradeAnswer(
        question: card.question,
        correctAnswer: card.answer,
        userAnswer:
            'ผู้เรียนระบุว่าคำตอบของตนเองผิดหรือไม่แน่ใจคำตอบ ต้องการคำอธิบายอย่างชัดเจนว่าเหตุใดคำตอบอ้างอิงจึงถูกต้อง และมีหลักการหรือเหตุผลอย่างไร',
      );

      if (!mounted) {
        setState(() {
          _handlingWrong = false;
        });
        return;
      }

      final colorScheme = Theme.of(context).colorScheme;

      // Show explanation bottom sheet, then continue as usual
      await showModalBottomSheet(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        isScrollControlled: true,
        builder: (ctx) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: colorScheme.outline.withOpacity(0.4),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.lightbulb_outline,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Explanation',
                        style: Theme.of(ctx)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ผลการตัดสิน: ${eval.verdict}',
                    style: Theme.of(ctx)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'คำอธิบาย:',
                    style: Theme.of(ctx)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    eval.feedback,
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'คำตอบตัวอย่างที่เหมาะสม:',
                    style: Theme.of(ctx)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    eval.idealAnswer,
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Continue'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error generating explanation: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _handlingWrong = false;
        });
      }
      _goToNextCardOrFinish();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cards.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Study')),
        body: const Center(
          child: Text('No cards to study.'),
        ),
      );
    }

    final currentCard = widget.cards[_currentIndex];
    final colorScheme = Theme.of(context).colorScheme;
    final totalAnswered = _correctCount + _wrongCount;
    final totalCards = widget.cards.length;

    final canSubmit = !_showingAnswer;
    final canJudge = _showingAnswer;

    final screenHeight = MediaQuery.of(context).size.height;
    // about 35% of screen height for the card area
    final cardHeight = screenHeight * 0.35;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Study'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),

            // Progress + score
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Row(
                children: [
                  Text(
                    'Card ${_currentIndex + 1} of $totalCards',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  Text(
                    '✓ $_correctCount   ✕ $_wrongCount',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Card area: question → answer (limited height)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: SizedBox(
                height: cardHeight,
                child: Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    width: double.infinity,
                    child: _buildQuestionOrAnswer(context, currentCard),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Controls: Submit / Right / Wrong + loading indicator
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 24.0, vertical: 4.0),
              child: Column(
                children: [
                  if (canSubmit)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _onSubmit,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                        ),
                        child: const Text('Submit (show answer)'),
                      ),
                    ),
                  if (canJudge)
                    Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _handlingWrong ? null : _markWrong,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(56),
                                  side: BorderSide(color: colorScheme.error),
                                  foregroundColor: colorScheme.error,
                                ),
                                icon: const Icon(Icons.close),
                                label: const Text('I was wrong'),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _markCorrect,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(56),
                                ),
                                icon: const Icon(Icons.check),
                                label: const Text('I was right'),
                              ),
                            ),
                          ],
                        ),
                        if (_handlingWrong) ...[
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Generating explanation…',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  if (!canSubmit && !canJudge)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: null,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                        ),
                        child: const Text('Waiting…'),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            if (totalAnswered > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Text(
                  'Answered $totalAnswered card${totalAnswered == 1 ? '' : 's'} this session',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuestionOrAnswer(BuildContext context, Flashcard card) {
    final theme = Theme.of(context);

    if (!_showingAnswer) {
      // Show QUESTION (smaller) with scroll for long text
      return Center(
        child: SingleChildScrollView(
          child: Text(
            card.question,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } else {
      // Show ANSWER (a bit larger) with scroll
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Answer',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                card.answer,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }
  }
}
