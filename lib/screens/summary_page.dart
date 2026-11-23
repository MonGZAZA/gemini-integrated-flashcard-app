import 'package:flutter/material.dart';
import '../models/flashcard.dart';

class SummaryPage extends StatelessWidget {
  final List<Flashcard> cards;
  final List<Duration> answerTimes;
  final List<bool?> isCorrect;

  const SummaryPage({
    super.key,
    required this.cards,
    required this.answerTimes,
    required this.isCorrect,
  });

  String _speedLabel(Duration d) {
    final seconds = d.inMilliseconds / 1000.0;
    if (seconds <= 1.0) return 'fast';
    if (seconds <= 4.0) return 'normal';
    return 'slow';
  }

  Color _speedColor(Duration d, ColorScheme colorScheme) {
    final seconds = d.inMilliseconds / 1000.0;
    if (seconds <= 1.0) return Colors.green;
    if (seconds <= 4.0) return colorScheme.primary;
    return Colors.orange;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final total = cards.length;

    int correctCount = 0;
    double totalSeconds = 0;

    for (int i = 0; i < total; i++) {
      final c = isCorrect[i];
      if (c == true) correctCount++;

      totalSeconds += answerTimes[i].inMilliseconds / 1000.0;
    }

    final accuracy = total > 0 ? (correctCount / total) * 100.0 : 0.0;
    final avgSeconds = total > 0 ? totalSeconds / total : 0.0;

    return Scaffold(
      // REMOVE BACK BUTTON
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Session Summary'),
        centerTitle: true,
      ),

      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),

            // ---- OVERALL STATS ----
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Accuracy',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: colorScheme.outline),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${accuracy.toStringAsFixed(1)}%',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Avg time',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: colorScheme.outline),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${avgSeconds.toStringAsFixed(2)} s',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Per-card performance',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),

            const SizedBox(height: 8),

            // ---- SCROLLABLE LIST ----
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: cards.length,
                itemBuilder: (context, index) {
                  final card = cards[index];
                  final duration = answerTimes[index];
                  final correct = isCorrect[index] == true;
                  final seconds = duration.inMilliseconds / 1000.0;
                  final speed = _speedLabel(duration);
                  final speedColor = _speedColor(duration, colorScheme);

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6.0),
                    child: Card(
                      elevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // QUESTION SCROLLABLE
                            ConstrainedBox(
                              constraints:
                                  const BoxConstraints(maxHeight: 80),
                              child: SingleChildScrollView(
                                child: Text(
                                  '${index + 1}. ${card.question}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                          fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),

                            Row(
                              children: [
                                Icon(
                                  correct
                                      ? Icons.check_circle
                                      : Icons.cancel,
                                  size: 18,
                                  color: correct
                                      ? Colors.green
                                      : colorScheme.error,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  correct ? 'Correct' : 'Wrong',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium,
                                ),
                                const SizedBox(width: 12),
                                const Text('•'),
                                const SizedBox(width: 12),
                                Text(
                                  '${seconds.toStringAsFixed(2)} s',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium,
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: speedColor.withOpacity(0.1),
                                  ),
                                  child: Text(
                                    speed,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: speedColor),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // ---- CONTINUE BUTTON ----
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  child: const Text('Continue'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
