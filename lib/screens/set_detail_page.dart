import 'package:flutter/material.dart';
import '../models/flashcard.dart';
import '../models/flashcard_set.dart';
import 'study_page.dart';

class SetDetailPage extends StatefulWidget {
  final FlashcardSet initialSet;
  final void Function(FlashcardSet) onUpdate;

  const SetDetailPage({
    super.key,
    required this.initialSet,
    required this.onUpdate,
  });

  @override
  State<SetDetailPage> createState() => _SetDetailPageState();
}

class _SetDetailPageState extends State<SetDetailPage> {
  late FlashcardSet _set;

  /// Indices of cards whose answers are currently visible
  final Set<int> _revealedAnswers = {};

  @override
  void initState() {
    super.initState();
    _set = widget.initialSet;
  }

  Future<void> _showAddCardDialog() async {
    final questionController = TextEditingController();
    final answerController = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('New card'),
          content: SingleChildScrollView(
            child: Column(
              children: [
                TextField(
                  controller: questionController,
                  decoration: const InputDecoration(
                    labelText: 'Question',
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: answerController,
                  decoration: const InputDecoration(
                    labelText: 'Answer',
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final q = questionController.text.trim();
                final a = answerController.text.trim();
                if (q.isEmpty || a.isEmpty) return;

                final newCards = List<Flashcard>.from(_set.cards)
                  ..add(Flashcard(question: q, answer: a));

                final updated = _set.copyWith(cards: newCards);
                setState(() {
                  _set = updated;
                });
                widget.onUpdate(updated);

                Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  void _toggleAnswerVisibility(int index) {
    setState(() {
      if (_revealedAnswers.contains(index)) {
        _revealedAnswers.remove(index);
      } else {
        _revealedAnswers.add(index);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasCards = _set.cards.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(_set.title),
      ),

      body: Column(
        children: [
          const SizedBox(height: 12),

          // ---- TOP: card count + study button ----
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                Text(
                  '${_set.cards.length} card${_set.cards.length == 1 ? '' : 's'}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: hasCards
                      ? () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StudyPage(
                                cards: _set.cards,
                              ),
                            ),
                          );
                        }
                      : null,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Study'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),
          const Divider(height: 0),

          // ---- LIST OF CARDS ----
          Expanded(
            child: _set.cards.isEmpty
                ? const Center(
                    child: Text(
                      'No cards yet.\nTap + to add your first one.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                    itemCount: _set.cards.length,
                    itemBuilder: (context, index) {
                      final card = _set.cards[index];
                      final isRevealed = _revealedAnswers.contains(index);

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6.0),
                        child: Card(
                          elevation: 1,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Question (always visible)
                                Text(
                                  card.question,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),

                                // Optional answer
                                if (isRevealed) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    card.answer,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: colorScheme.outline,
                                        ),
                                  ),
                                ],

                                // Show/Hide answer button
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: () =>
                                        _toggleAnswerVisibility(index),
                                    child: Text(
                                      isRevealed ? 'Hide answer' : 'Show answer',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),

      // ---- ADD CARD BUTTON ----
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddCardDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
