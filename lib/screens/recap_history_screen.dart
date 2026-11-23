// lib/screens/recap_history_screen.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notification_service.dart';

/// Public model for one recap entry (used by HomePage + this screen).
class RecapItem {
  final String question;
  final String userAnswer;
  final String feedback;
  final bool isCorrect;

  RecapItem({
    required this.question,
    required this.userAnswer,
    required this.feedback,
    required this.isCorrect,
  });

  factory RecapItem.fromJson(Map<String, dynamic> json) {
    final evalRaw = json['eval'];
    final eval = evalRaw is Map<String, dynamic> ? evalRaw : <String, dynamic>{};

    return RecapItem(
      question: json['question']?.toString() ?? '',
      userAnswer: json['userAnswer']?.toString() ?? '',
      feedback: eval['feedback']?.toString() ?? '',
      isCorrect: eval['isCorrect'] == true,
    );
  }
}

/// Full recap screen – shows all notification Q&A entries, with a sync button.
class RecapHistoryScreen extends StatefulWidget {
  final List<RecapItem> items; // initial items from Home

  const RecapHistoryScreen({
    super.key,
    required this.items,
  });

  @override
  State<RecapHistoryScreen> createState() => _RecapHistoryScreenState();
}

class _RecapHistoryScreenState extends State<RecapHistoryScreen> {
  static const String _prefsKeyQuizHistory = 'flash_express_quiz_history_v1';

  List<RecapItem> _items = <RecapItem>[];
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    // start with what Home passed in
    _items = List<RecapItem>.from(widget.items);
  }

  Future<void> _syncFromStorage() async {
    setState(() {
      _isSyncing = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_prefsKeyQuizHistory);

      if (jsonStr == null || jsonStr.isEmpty) {
        setState(() {
          _items = <RecapItem>[];
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No recap data found to sync.')),
          );
        }
        return;
      }

      final decoded = jsonDecode(jsonStr);
      if (decoded is! List) {
        setState(() {
          _items = <RecapItem>[];
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Stored recap data is corrupted.')),
          );
        }
        return;
      }

      final list = decoded
          .map((e) => e as Map<String, dynamic>)
          .map(RecapItem.fromJson)
          .toList();

      setState(() {
        _items = list;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Recap synced.')),
        );
      }
    } catch (e) {
      debugPrint('[RecapHistoryScreen] Error syncing recap: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to sync recap data.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }

  Future<void> _clearRecapHistory() async {
    try {
      await NotificationService().clearQuizHistory();

      if (!mounted) return;

      setState(() {
        _items = <RecapItem>[];
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notification recap cleared.')),
      );
    } catch (e) {
      debugPrint('[RecapHistoryScreen] Error clearing recap: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to clear recap data.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // Show newest first
    final reversed = _items.reversed.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification recap'),
        actions: [
          IconButton(
            onPressed: _isSyncing ? null : _syncFromStorage,
            tooltip: 'Sync',
            icon: _isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
          IconButton(
            onPressed: _items.isEmpty ? null : _clearRecapHistory,
            tooltip: 'Clear',
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: reversed.isEmpty
          ? Center(
              child: Text(
                _isSyncing
                    ? 'Syncing recap data...'
                    : 'No notification answers yet.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: reversed.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final quiz = reversed[index];
                return Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              quiz.isCorrect
                                  ? Icons.check_circle_outline
                                  : Icons.highlight_off_outlined,
                              size: 20,
                              color: quiz.isCorrect
                                  ? Colors.green
                                  : colorScheme.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                quiz.question,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Your answer: ${quiz.userAnswer}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'AI feedback:',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          quiz.feedback,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
