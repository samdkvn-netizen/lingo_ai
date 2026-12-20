import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/widgets/lesson_celebration.dart';
import '../domain/vocab_srs.dart';
import 'widgets/word_tile_builder.dart';

/// Interactive offline **Sentence Builder** screen.
///
/// Draws short (4–8 word) example sentences from the bundled A1–A2 vocabulary
/// pack, offers an optional **Nghe mẫu** button, and auto-speaks the complete
/// sentence once arranged correctly. Independent of SRS.
class SentenceBuilderScreen extends StatefulWidget {
  final List<VocabItem> words;
  final VocabAudioService? audioService;
  final int roundLength;
  final Future<void> Function(int xp)? onAwardXp;
  final Random? random;

  const SentenceBuilderScreen({
    super.key,
    required this.words,
    this.audioService,
    this.roundLength = 6,
    this.onAwardXp,
    this.random,
  });

  static List<VocabItem> filterEligibleItems(List<VocabItem> words) {
    final seen = <String>{};
    final result = <VocabItem>[];
    for (final item in words) {
      final en = item.exampleSentence.trim();
      final vi = item.exampleTranslationVi.trim();
      if (en.isEmpty || vi.isEmpty) continue;
      if (!SentenceTileHelper.isEligibleSentence(en)) continue;
      if (seen.add(en.toLowerCase())) {
        result.add(item);
      }
    }
    return List.unmodifiable(result);
  }

  @override
  State<SentenceBuilderScreen> createState() => _SentenceBuilderScreenState();
}

class _SentenceBuilderScreenState extends State<SentenceBuilderScreen> {
  static const int _xpReward = 10;

  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  List<VocabItem> _roundItems = const [];
  int _index = 0;

  List<String> _expectedTokens = const [];
  List<String> _bankTokens = const [];
  List<int> _selectedIndices = <int>[];

  bool _solved = false;
  bool _wrongAttempt = false;
  bool _completed = false;
  bool _xpAwarded = false;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _startNewRound();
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

  void _startNewRound() {
    _audio.stop();
    final rng = widget.random ?? Random();
    final eligible = List<VocabItem>.from(
      SentenceBuilderScreen.filterEligibleItems(widget.words),
    )..shuffle(rng);
    final picked = eligible.take(widget.roundLength).toList();

    setState(() {
      _roundItems = picked;
      _index = 0;
      _completed = false;
      _xpAwarded = false;
    });
    if (picked.isNotEmpty) {
      _setupCurrentSentence();
    }
  }

  void _setupCurrentSentence() {
    final item = _roundItems[_index];
    final rng = widget.random ?? Random();
    final expected = SentenceTileHelper.tokenize(item.exampleSentence);
    final bank = SentenceTileHelper.shuffleDistinct(expected, random: rng);
    setState(() {
      _expectedTokens = expected;
      _bankTokens = bank;
      _selectedIndices = <int>[];
      _solved = false;
      _wrongAttempt = false;
    });
  }

  VocabItem get _current => _roundItems[_index];

  void _tapBank(int bankIndex) {
    if (_solved || _selectedIndices.contains(bankIndex)) return;
    setState(() {
      _selectedIndices = [..._selectedIndices, bankIndex];
      _wrongAttempt = false;
    });
    if (_selectedIndices.length == _expectedTokens.length) {
      _checkAnswer();
    }
  }

  void _tapSelected(int pos) {
    if (_solved) return;
    setState(() {
      final copy = List<int>.from(_selectedIndices)..removeAt(pos);
      _selectedIndices = copy;
      _wrongAttempt = false;
    });
  }

  void _clearSelection() {
    if (_solved) return;
    setState(() {
      _selectedIndices = <int>[];
      _wrongAttempt = false;
    });
  }

  void _checkAnswer() {
    final chosen = _selectedIndices.map((i) => _bankTokens[i]).toList();
    if (SentenceTileHelper.matchesOrder(chosen, _expectedTokens)) {
      setState(() {
        _solved = true;
        _wrongAttempt = false;
      });
      // Auto-speak complete sentence on correct arrangement.
      _audio.speakSentence(_current.exampleSentence);
    } else {
      setState(() => _wrongAttempt = true);
    }
  }

  Future<void> _nextSentence() async {
    await _audio.stop();
    if (_index + 1 >= _roundItems.length) {
      setState(() => _completed = true);
      if (!_xpAwarded && widget.onAwardXp != null) {
        _xpAwarded = true;
        try {
          await widget.onAwardXp!(_xpReward);
        } catch (_) {}
      }
      return;
    }
    setState(() => _index++);
    _setupCurrentSentence();
  }

  @override
  Widget build(BuildContext context) {
    if (_roundItems.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Sắp xếp câu')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Không có câu mẫu ngắn (4–8 từ) phù hợp trong bộ lọc hiện tại.',
              style: TextStyle(fontSize: 18),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _completed
              ? 'Sắp xếp câu'
              : 'Sắp xếp câu (${_index + 1}/${_roundItems.length})',
        ),
      ),
      body: SafeArea(
        child: _completed ? _buildSummary(context) : _buildQuestion(context),
      ),
    );
  }

  Widget _buildQuestion(BuildContext context) {
    final item = _current;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(
                  'Xếp câu tiếng Anh theo nghĩa sau:',
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  item.exampleTranslationVi,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => _audio.speakSentence(item.exampleSentence),
                  icon: const Icon(Icons.volume_up_rounded),
                  label: const Text('Nghe mẫu'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        WordTileBuilderWidget(
          bankTokens: _bankTokens,
          selectedBankIndices: _selectedIndices,
          locked: _solved,
          isCorrect: _solved ? true : (_wrongAttempt ? false : null),
          onTapBankIndex: _tapBank,
          onTapSelectedPosition: _tapSelected,
          onClear: _clearSelection,
        ),
        const SizedBox(height: 14),
        if (_wrongAttempt)
          Text(
            'Thứ tự từ chưa khớp — chạm vào từ phía trên để đổi lại nhé!',
            style: TextStyle(color: scheme.error, fontSize: 15),
            textAlign: TextAlign.center,
          ),
        if (_solved) ...[
          Card(
            color: Colors.green.withValues(alpha: 0.14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.green.shade700),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.exampleSentence,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: _nextSentence,
            icon: const Icon(Icons.arrow_forward),
            label: Text(
              _index + 1 >= _roundItems.length
                  ? 'Xem kết quả'
                  : 'Câu tiếp theo',
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSummary(BuildContext context) {
    return LessonCelebration(
      icon: Icons.short_text_rounded,
      accentColor: Theme.of(context).colorScheme.primary,
      title: 'Hoàn thành xếp câu!',
      subtitle:
          'Bạn đã ghép đúng ${_roundItems.length}/${_roundItems.length} câu mẫu.',
      xpAwarded: widget.onAwardXp != null ? _xpReward : null,
      primaryActionLabel: 'Chơi lượt mới',
      onPrimaryAction: _startNewRound,
      onSecondaryAction: () => Navigator.of(context).pop(),
    );
  }
}
