import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/flashcard_set.dart';

class FlashcardStorage {
  FlashcardStorage._internal();
  static final FlashcardStorage instance = FlashcardStorage._internal();

  static const String _fileName = 'flash_sets.json';

  Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  Future<List<FlashcardSet>> loadSets() async {
    try {
      final file = await _getFile();
      if (!await file.exists()) {
        return [];
      }
      final text = await file.readAsString();
      if (text.trim().isEmpty) {
        return [];
      }
      final List<dynamic> jsonList = jsonDecode(text) as List<dynamic>;
      return jsonList
          .map((e) => FlashcardSet.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      // On any error, just return empty => app will recreate default set
      return [];
    }
  }

  Future<void> saveSets(List<FlashcardSet> sets) async {
    final file = await _getFile();
    final jsonList = sets.map((s) => s.toJson()).toList();
    await file.writeAsString(
      jsonEncode(jsonList),
      flush: true,
    );
  }
}
