import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../domain/study_session_mixer.dart';
import '../domain/vocab_srs.dart';

/// Quick Quiz — multiple choice EN→VI with clear listening replay controls,
/// in-session wrong-answer re-insertion (2–3 turns later), 2-color Combo
/// Sentence highlight, and Endless Practice ("Học tiếp +5 câu nữa").
class QuickQuizScreen extends StatefulWidget {
  final List<VocabItem> words;
  final void Function(VocabItem word, bool correct) onAnswered;
  final VoidCallback onFinish;
  final VocabAudioService? audioService;
  final Set<String> knownWordsLower;
  final List<VocabItem> extraPool;
  final bool enableEndless;
  final bool dailyCapReached;

  const QuickQuizScreen({
    super.key,
    required this.words,
    required this.onAnswered,
    required this.onFinish,
    this.audioService,
    this.knownWordsLower = const {},
    this.extraPool = const [],
    this.enableEndless = false,
    this.dailyCapReached = false,
  });

  @override
  State<QuickQuizScreen> createState() => _QuickQuizScreenState();
}

class _QuickQuizScreenState extends State<QuickQuizScreen> {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  late List<VocabItem> _queue;
  final Set<String> _reinsertedIds = {};
  int _index = 0;
  int _correctCount = 0;
  String? _selected;
  List<String> _currentOptions = const [];

  List<VocabItem> get _pool => _queue;

  VocabItem get _currentItem => _pool[_index];
  String get _questionWord => _currentItem.word;
  String get _questionMeaning => _currentItem.meaningVi;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _queue = List<VocabItem>.of(widget.words);
    if (_pool.isNotEmpty) {
      _currentOptions = _buildOptions();
    }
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

  List<String> _buildOptions() {
    final correct = _questionMeaning;
    final wrongs = _pool
        .where((w) => w.meaningVi != correct)
        .map((w) => w.meaningVi)
        .toSet()
        .toList();
    wrongs.shuffle();
    final opts = [correct, ...wrongs.take(3)];
    opts.shuffle();
    return opts;
  }

  void _answer(String meaning) {
    if (_selected != null) return;
    _audio.stop();
    final item = _pool[_index];
    final correct = meaning == _questionMeaning;
    if (correct) {
      LingoHaptics.light();
    } else {
      LingoHaptics.medium();
      if (widget.enableEndless && _reinsertedIds.add(item.id)) {
        _queue = StudySessionMixer.reinsertWrongItem(_queue, _index, item, offset: 2);
      }
    }
    setState(() => _selected = meaning);
    if (correct) _correctCount++;
    widget.onAnswered(item, correct);
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      _audio.stop();
      setState(() {
        _index++;
        _selected = null;
        if (_index < _pool.length) {
          _currentOptions = _buildOptions();
        }
      });
      if (_index >= _pool.length && !widget.enableEndless) {
        widget.onFinish();
      }
    });
  }

  void _appendEndlessBatch() {
    final source = widget.extraPool.isNotEmpty ? widget.extraPool : widget.words;
    if (source.isEmpty) return;
    final more = List<VocabItem>.of(source)..shuffle();
    setState(() {
      _queue = [..._queue, ...more.take(5)];
      _currentOptions = _buildOptions();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_index >= _pool.length) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kết quả Quiz')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Đúng $_correctCount/${_pool.length} câu\n'
                'Các từ sai sẽ được đưa vào lịch ôn tập SRS.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (widget.dailyCapReached) ...[
                const SizedBox(height: 12),
                const Chip(
                  avatar: Icon(Icons.all_inclusive, color: LingoColors.successDark),
                  label: Text(
                    'Đã đạt trần 120 XP/ngày · Luyện tập tự do (vẫn lưu SRS)',
                  ),
                ),
              ],
              if (widget.enableEndless) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const ValueKey('quiz_endless_more_btn'),
                  onPressed: _appendEndlessBatch,
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Học tiếp (+5 câu nữa)'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: widget.onFinish,
                  child: const Text('Chốt bài & quay lại'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final opts = _currentOptions;
    return Scaffold(
      appBar: AppBar(
        title:
            Text('Quiz  ${_index + 1}/${_pool.length}  ·  Đúng $_correctCount'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: ListView(
          children: [
            Text(
              'Nghĩa của từ "$_questionWord" là gì?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                    ),
                    onPressed: () => _play(
                      () => _audio.speakWord(
                        _currentItem.word,
                        audioUrl: _currentItem.audioUrl,
                      ),
                    ),
                    icon: const Icon(Icons.volume_up, size: 26),
                    label: const Text('Nghe phát âm'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 56),
                  ),
                  onPressed: () => _play(
                    () => _audio.speakSlow(
                      _currentItem.word,
                      audioUrl: _currentItem.audioUrl,
                    ),
                  ),
                  icon: const Icon(Icons.slow_motion_video),
                  label: const Text('Chậm'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            for (final o in opts)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ElevatedButton(
                  style: _selected == null
                      ? null
                      : ElevatedButton.styleFrom(
                          backgroundColor: o == _questionMeaning
                              ? Colors.green.shade100
                              : (o == _selected ? Colors.red.shade100 : null),
                        ),
                  onPressed: () => _answer(o),
                  child: Text(o),
                ),
              ),
            if (_selected != null && _currentItem.exampleSentence.isNotEmpty) ...[
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ComboSentenceText(
                        sentence: _currentItem.exampleSentence,
                        newWord: _currentItem.word,
                        knownWordsLower: widget.knownWordsLower,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _currentItem.exampleTranslationVi,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
