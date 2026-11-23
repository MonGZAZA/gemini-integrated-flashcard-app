// lib/screens/home_page.dart
import 'dart:async';

import 'package:flutter/material.dart';

import '../models/flashcard_set.dart';
import 'set_detail_page.dart';
import '../notification_service.dart';
import 'new_ai_flashcard_page.dart';
import 'recap_history_screen.dart'; // defines RecapItem

class HomePage extends StatefulWidget {
  final List<FlashcardSet> sets;
  final void Function(FlashcardSet) onAddSet;
  final void Function(int, FlashcardSet) onUpdateSet;

  const HomePage({
    super.key,
    required this.sets,
    required this.onAddSet,
    required this.onUpdateSet,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final NotificationService _notif = NotificationService();
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Initial load from SharedPreferences (history from background replies)
    _notif.reloadQuizHistoryFromStorage();

    // Keep reloading while app is open (acts like auto "hot refresh")
    _startHistoryPolling();
  }

  void _startHistoryPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _notif.reloadQuizHistoryFromStorage();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  /// When app comes back to foreground, force a reload from SharedPreferences
  /// (in case user replied to notifications while the app was backgrounded).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _notif.reloadQuizHistoryFromStorage();
    }
  }

  Future<void> _showCreateSetDialog(BuildContext context) async {
    final controller = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('New flashcard set'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Set name',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final title = controller.text.trim();
                if (title.isEmpty) return;
                widget.onAddSet(FlashcardSet(title: title, cards: []));
                Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openAiSetBuilder(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NewAiFlashcardPage(
          onGenerated: widget.onAddSet,
        ),
      ),
    );
  }

  void _showNewSetOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outline.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('New empty set'),
                subtitle: const Text(
                  'Create a blank deck and add cards yourself',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _showCreateSetDialog(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.bolt_outlined),
                title: const Text('New AI set (Gemini)'),
                subtitle: const Text(
                  'Generate flashcards from prompt or file',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAiSetBuilder(context);
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  Future<void> _triggerDebugNotification() async {
    debugPrint('Debug notification: will fire in 5 seconds...');
    await Future.delayed(const Duration(seconds: 5));
    await _notif.showDebugReplyableNotification();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final totalCards =
        widget.sets.fold<int>(0, (sum, s) => sum + s.cards.length);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        elevation: 0,
        centerTitle: false,
        title: Row(
          children: [
            const Icon(Icons.flash_on),
            const SizedBox(width: 8),
            Text(
              'FlashEXPress',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          // Manual "hot refresh" button if you want to force-load
          IconButton(
            onPressed: () => _notif.reloadQuizHistoryFromStorage(),
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh recap',
          ),
          IconButton(
            onPressed: _triggerDebugNotification,
            icon: const Icon(Icons.bug_report_outlined),
            tooltip: 'Debug notification',
          ),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showNewSetOptions(context),
        icon: const Icon(Icons.add),
        label: const Text('New set'),
      ),

      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // ---- TOP: stats + recap ----
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your decks',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.sets.isEmpty
                        ? 'Create your first set to start practicing.'
                        : '${widget.sets.length} set${widget.sets.length == 1 ? '' : 's'} • $totalCards card${totalCards == 1 ? '' : 's'}',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: colorScheme.outline),
                  ),
                  const SizedBox(height: 8),

                  // 🔥 RECAP HISTORY SECTION driven by NotificationService.quizHistory
                  ValueListenableBuilder<List<NotificationQuizResult>>(
                    valueListenable: _notif.quizHistory,
                    builder: (context, history, _) {
                      final hasData = history.isNotEmpty;
                      final last = hasData ? history.last : null;
                      // show at most 2 latest items
                      final showList = hasData
                          ? history.reversed.take(2).toList()
                          : <NotificationQuizResult>[];
                      final hasMore =
                          hasData && history.length > showList.length;

                      return InkWell(
                        onTap: hasData
                            ? () {
                                // Convert NotificationQuizResult -> RecapItem
                                final items = history
                                    .map(
                                      (r) => RecapItem(
                                        question: r.question,
                                        userAnswer: r.userAnswer,
                                        feedback: r.eval.feedback,
                                        isCorrect: r.eval.isCorrect,
                                      ),
                                    )
                                    .toList();
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        RecapHistoryScreen(items: items),
                                  ),
                                );
                              }
                            : null,
                        borderRadius: BorderRadius.circular(12),
                        child: Card(
                          elevation: 1,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Header row
                                Row(
                                  children: [
                                    Icon(
                                      Icons.notifications_active_outlined,
                                      size: 18,
                                      color: colorScheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Notification recap',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const Spacer(),
                                    if (!hasData)
                                      Text(
                                        'No data yet',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: colorScheme.outline,
                                            ),
                                      )
                                    else
                                      Text(
                                        last!.eval.isCorrect
                                            ? 'Latest: ✅'
                                            : 'Latest: ❌',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: last.eval.isCorrect
                                                  ? Colors.green
                                                  : colorScheme.error,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),

                                if (!hasData) ...[
                                  Text(
                                    'Reply to a FlashEXPress notification and I’ll show your AI-checked answers here.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ] else ...[
                                  for (final quiz in showList) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          quiz.eval.isCorrect
                                              ? Icons.check_circle_outline
                                              : Icons
                                                  .highlight_off_outlined,
                                          size: 18,
                                          color: quiz.eval.isCorrect
                                              ? Colors.green
                                              : colorScheme.error,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                quiz.question,
                                                maxLines: 2,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Your answer: ${quiz.userAnswer}',
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color:
                                                          colorScheme.outline,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                quiz.eval.feedback,
                                                maxLines: 2,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  if (hasMore) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Tap to see more…',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: colorScheme.outline,
                                            fontStyle: FontStyle.italic,
                                          ),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            // ---- DECK LIST ----
            Expanded(
              child: widget.sets.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.inbox_outlined,
                              size: 48,
                              color: colorScheme.outline,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No sets yet',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tap “New set” to create a deck and start studying.',
                              textAlign: TextAlign.center,
                              style:
                                  Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                      itemCount: widget.sets.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final set = widget.sets[index];
                        final cardCount = set.cards.length;

                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => SetDetailPage(
                                  initialSet: set,
                                  onUpdate: (updated) =>
                                      widget.onUpdateSet(index, updated),
                                ),
                              ),
                            );
                          },
                          child: Card(
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  // Colored bar
                                  Container(
                                    width: 4,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      color: colorScheme.primary,
                                      borderRadius:
                                          BorderRadius.circular(999),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  // Circle avatar
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: colorScheme.primary
                                          .withOpacity(0.08),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      set.title.isNotEmpty
                                          ? set.title[0].toUpperCase()
                                          : '?',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),

                                  // Title + subtitle
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          set.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$cardCount card${cardCount == 1 ? '' : 's'}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: colorScheme.outline,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(width: 8),

                                  // “Open” chip
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius:
                                          BorderRadius.circular(999),
                                      color: colorScheme.primary
                                          .withOpacity(0.08),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.play_arrow,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Open',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium,
                                        ),
                                      ],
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
      ),
    );
  }
}
