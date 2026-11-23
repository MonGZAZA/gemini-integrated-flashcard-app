import 'package:flutter/material.dart';
import 'models/flashcard.dart';
import 'models/flashcard_set.dart';
import 'screens/home_page.dart';
import 'notification_service.dart';
import 'storage/flashcard_storage.dart';

void main() async {
  debugPrint('[main] START');
  WidgetsFlutterBinding.ensureInitialized();
  debugPrint('[main] WidgetsFlutterBinding.ensureInitialized DONE');

  // Initialize local notifications
  await NotificationService().init();
  debugPrint('[main] NotificationService.init DONE');

  runApp(const RootApp());
  debugPrint('[main] runApp CALLED');
}

class RootApp extends StatefulWidget {
  const RootApp({super.key});

  @override
  State<RootApp> createState() => _RootAppState();
}

class _RootAppState extends State<RootApp> {
  final FlashcardStorage _storage = FlashcardStorage.instance;

  /// Not final anymore: will be loaded from storage.
  List<FlashcardSet> _sets = [];

  @override
  void initState() {
    super.initState();
    debugPrint('[RootAppState.initState] called');
    _loadInitialSets();
  }

  Future<void> _loadInitialSets() async {
    final loaded = await _storage.loadSets();
    if (!mounted) return;
    setState(() {
      if (loaded.isEmpty) {
        // Use your built-in sample set as default
        _sets = [FlashcardSet.defaultSample()];
      } else {
        _sets = loaded;
      }
    });

    // Persist initial default too
    await _storage.saveSets(_sets);
  }

  void _addSet(FlashcardSet newSet) async {
    setState(() {
      _sets.add(newSet);
    });
    await _storage.saveSets(_sets);
  }

  void _updateSet(int index, FlashcardSet updatedSet) async {
    setState(() {
      _sets[index] = updatedSet;
    });
    await _storage.saveSets(_sets);
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('[RootAppState.build] building MaterialApp');
    return MaterialApp(
      title: 'FlashEXPress',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: HomePage(
        sets: _sets,
        onAddSet: _addSet,
        onUpdateSet: _updateSet,
      ),
    );
  }
}
