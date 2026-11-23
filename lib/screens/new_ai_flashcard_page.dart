import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/flashcard_set.dart';
import '../models/flashcard.dart';
import '../services/gemini_flashcard_service.dart';

enum GenerationMode {
  promptOnly,
  fileOnly,
  promptAndFile,
}

class NewAiFlashcardPage extends StatefulWidget {
  final void Function(FlashcardSet) onGenerated;

  const NewAiFlashcardPage({
    super.key,
    required this.onGenerated,
  });

  @override
  State<NewAiFlashcardPage> createState() => _NewAiFlashcardPageState();
}

class _NewAiFlashcardPageState extends State<NewAiFlashcardPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _promptController = TextEditingController();
  final TextEditingController _levelController = TextEditingController();
  final TextEditingController _countController =
      TextEditingController(text: '20');

  GenerationMode _mode = GenerationMode.promptOnly;

  File? _selectedFile;
  bool _loading = false;

  @override
  void dispose() {
    _titleController.dispose();
    _promptController.dispose();
    _levelController.dispose();
    _countController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'txt',
        'docx',
        'pptx',
        'md',
      ],
    );

    if (result != null && result.files.isNotEmpty) {
      final path = result.files.single.path;
      if (path != null) {
        setState(() {
          _selectedFile = File(path);
        });
      }
    }
  }

  Future<void> _onGenerate() async {
    if (!_formKey.currentState!.validate()) return;

    if (_mode == GenerationMode.fileOnly ||
        _mode == GenerationMode.promptAndFile) {
      if (_selectedFile == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('กรุณาเลือกไฟล์ก่อน')),
        );
        return;
      }
    }

    final count = int.tryParse(_countController.text.trim()) ?? 20;
    final level = _levelController.text.trim();
    final prompt = _promptController.text.trim().isEmpty
        ? null
        : _promptController.text.trim();

    File? file;
    if (_mode == GenerationMode.promptOnly) {
      file = null;
    } else {
      file = _selectedFile;
    }

    setState(() => _loading = true);
    try {
      final cards = await GeminiFlashcardService.instance.generateFlashcards(
        nCards: count,
        level: level,
        prompt: _mode == GenerationMode.fileOnly ? null : prompt,
        file: file,
      );

      final titleText = _titleController.text.trim();
      String title = titleText;
      if (title.isEmpty) {
        if (prompt != null && prompt.isNotEmpty) {
          title = prompt.length > 30 ? '${prompt.substring(0, 30)}…' : prompt;
        } else if (_selectedFile != null) {
          title = _selectedFile!.uri.pathSegments.last;
        } else {
          title = 'AI Flashcards';
        }
      }

      final set = FlashcardSet(
        title: title,
        cards: cards,
      );

      widget.onGenerated(set);

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error generating flashcards: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  bool _showPromptField() =>
      _mode == GenerationMode.promptOnly ||
      _mode == GenerationMode.promptAndFile;

  bool _showFileSection() =>
      _mode == GenerationMode.fileOnly ||
      _mode == GenerationMode.promptAndFile;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New AI Flashcard Set'),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title
                    TextFormField(
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Set title (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Level
                    TextFormField(
                      controller: _levelController,
                      decoration: const InputDecoration(
                        labelText: 'Educational level (เช่น ป.6, ม.4, ป.ตรี)',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'กรุณาระบุระดับชั้น';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Number of cards
                    TextFormField(
                      controller: _countController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Number of cards',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        if (n == null || n <= 0) {
                          return 'กรุณาระบุจำนวนเป็นตัวเลข > 0';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    // Mode
                    const Text(
                      'Generation mode',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    RadioListTile<GenerationMode>(
                      title: const Text('Prompt only'),
                      value: GenerationMode.promptOnly,
                      groupValue: _mode,
                      onChanged: (mode) {
                        if (mode != null) {
                          setState(() => _mode = mode);
                        }
                      },
                    ),
                    RadioListTile<GenerationMode>(
                      title: const Text('File only'),
                      value: GenerationMode.fileOnly,
                      groupValue: _mode,
                      onChanged: (mode) {
                        if (mode != null) {
                          setState(() => _mode = mode);
                        }
                      },
                    ),
                    RadioListTile<GenerationMode>(
                      title: const Text('Prompt + File'),
                      value: GenerationMode.promptAndFile,
                      groupValue: _mode,
                      onChanged: (mode) {
                        if (mode != null) {
                          setState(() => _mode = mode);
                        }
                      },
                    ),
                    const SizedBox(height: 16),

                    if (_showPromptField()) ...[
                      const Text(
                        'Prompt / Topic',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _promptController,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'เช่น Chapter 3: Photosynthesis...',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          if (_mode == GenerationMode.promptOnly ||
                              _mode == GenerationMode.promptAndFile) {
                            if (v == null || v.trim().isEmpty) {
                              return 'กรุณาใส่ prompt';
                            }
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (_showFileSection()) ...[
                      const Text(
                        'Source file',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _selectedFile == null
                                  ? 'No file selected'
                                  : _selectedFile!.path.split('/').last,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _pickFile,
                            icon: const Icon(Icons.attach_file),
                            label: const Text('Choose file'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],

                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _loading ? null : _onGenerate,
                        icon: const Icon(Icons.bolt),
                        label: const Text('Generate flashcards'),
                      ),
                    ),
                    const SizedBox(height: 80),
                  ],
                ),
              ),
            ),

            if (_loading)
              Container(
                color: Colors.black.withOpacity(0.2),
                child: const Center(
                  child: CircularProgressIndicator(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
