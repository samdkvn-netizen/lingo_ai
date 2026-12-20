import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../domain/vocab_srs.dart';

/// Vocabulary Detail screen (PRD M4.2) — word, IPA, meaning, example, and
/// offline pronunciation (normal, slow, example sentence).
/// Viewing a word NEVER marks it `mastered`; SRS transitions happen only via
/// explicit Flashcard / Quiz review.
class VocabularyDetailScreen extends StatefulWidget {
  final VocabItem item;
  final SrsState state;
  final VocabAudioService? audioService;

  const VocabularyDetailScreen({
    super.key,
    required this.item,
    required this.state,
    this.audioService,
  });

  @override
  State<VocabularyDetailScreen> createState() => _VocabularyDetailScreenState();
}

class _VocabularyDetailScreenState extends State<VocabularyDetailScreen> {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
  }

  @override
  void dispose() {
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  Future<void> _play(Future<AudioPlaybackResult> Function() action) async {
    final result = await action();
    if (!result.ok && mounted && result.errorMessageVi != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(result.errorMessageVi!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final state = widget.state;
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: Text(item.word)),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: ListView(
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(label: Text(item.cefrLevel)),
                Chip(label: Text('Ngày ${item.dayIndex}')),
                Chip(label: Text(item.topic)),
              ],
            ),
            const SizedBox(height: 12),
            Text(item.word, style: Theme.of(context).textTheme.headlineSmall),
            Text(
              '${item.phoneticIpa}  ·  ${item.partOfSpeech}',
              style: TextStyle(color: mutedColor, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _play(
                    () => _audio.speakWord(item.word, audioUrl: item.audioUrl),
                  ),
                  icon: const Icon(Icons.volume_up),
                  label: const Text('Nghe'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 56),
                  ),
                  onPressed: () => _play(
                    () => _audio.speakSlow(item.word, audioUrl: item.audioUrl),
                  ),
                  icon: const Icon(Icons.slow_motion_video),
                  label: const Text('Nghe chậm'),
                ),
              ),
            ]),
            const Divider(height: 32),
            Text(item.meaningVi,
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Text(item.exampleSentence, style: const TextStyle(fontSize: 17)),
            Text(
              item.exampleTranslationVi,
              style: TextStyle(color: mutedColor, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                onPressed: () => _play(
                  () => _audio.speakSentence(item.exampleSentence),
                ),
                icon: const Icon(Icons.record_voice_over),
                label: const Text('Nghe câu ví dụ'),
              ),
            ),
            const Divider(height: 32),
            Text('Trạng thái học',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Trạng thái: ${vocabStatusLabel(state.status)}\n'
              'Lượt ôn đã qua: ${state.repetitions}\n'
              'Độ nhớ (ease): ${state.easeFactor.toStringAsFixed(2)}\n'
              'Khoảng cách ôn: ${state.intervalDays} ngày',
              style: const TextStyle(fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}
