import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/widgets/lesson_celebration.dart';
import '../data/grammar_decks.dart';

/// Reusable offline A1 grammar practice screen for `a / an / the`, `do / does`,
/// and `have / has` (same large-button style as `ToBePracticeScreen`).
class GrammarDeckPracticeScreen extends StatefulWidget {
  final GrammarDeck deck;
  final VocabAudioService? audioService;
  final int roundLength;
  final Future<void> Function(int xp)? onAwardXp;
  final Random? random;

  const GrammarDeckPracticeScreen({
    super.key,
    required this.deck,
    this.audioService,
    this.roundLength = 8,
    this.onAwardXp,
    this.random,
  });

  @override
  State<GrammarDeckPracticeScreen> createState() =>
      _GrammarDeckPracticeScreenState();
}

class _GrammarDeckPracticeScreenState extends State<GrammarDeckPracticeScreen> {
  static const int _xpReward = 10;

  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  List<GrammarLessonItem> _roundItems = const [];
  int _index = 0;
  String? _selectedOption;
  bool _solved = false;
  bool _showWrongHint = false;
  int _wrongAttempts = 0;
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
    final copy = List<GrammarLessonItem>.from(widget.deck.lessons)
      ..shuffle(rng);
    final picked = copy.take(widget.roundLength).toList();

    setState(() {
      _roundItems = picked;
      _index = 0;
      _selectedOption = null;
      _solved = false;
      _showWrongHint = false;
      _wrongAttempts = 0;
      _completed = false;
      _xpAwarded = false;
    });
  }

  GrammarLessonItem get _current => _roundItems[_index];

  void _choose(String option) {
    if (_solved) return;
    final isRight =
        option.toLowerCase() == _current.correctOption.trim().toLowerCase();
    if (isRight) {
      setState(() {
        _selectedOption = option;
        _solved = true;
        _showWrongHint = false;
      });
      _audio.speakSentence(_current.fullSentenceEn);
    } else {
      setState(() {
        _selectedOption = option;
        _wrongAttempts++;
        _showWrongHint = true;
      });
    }
  }

  Future<void> _nextItem() async {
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
    setState(() {
      _index++;
      _selectedOption = null;
      _solved = false;
      _showWrongHint = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_roundItems.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.deck.title)),
        body: const Center(child: Text('Chưa có câu luyện tập nào.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _completed
              ? widget.deck.shortLabel
              : '${widget.deck.shortLabel} (${_index + 1}/${_roundItems.length})',
        ),
      ),
      body: SafeArea(
        child: _completed ? _buildSummary(context) : _buildPractice(context),
      ),
    );
  }

  Widget _buildPractice(BuildContext context) {
    final item = _current;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: scheme.secondaryContainer.withValues(alpha: 0.45),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.deck.cheatSheetTitle,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.deck.cheatSheetBody,
                  style: const TextStyle(fontSize: 14, height: 1.45),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(
                  'Chọn đáp án đúng để điền vào chỗ trống:',
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _solved ? item.fullSentenceEn : item.promptEn,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  item.meaningVi,
                  style: TextStyle(
                    fontSize: 17,
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final opt in widget.deck.options)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilledButton.tonal(
                    key: ValueKey('grammar_btn_$opt'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                      backgroundColor: _solved && opt == item.correctOption
                          ? Colors.green.withValues(alpha: 0.22)
                          : (_showWrongHint && _selectedOption == opt
                              ? scheme.errorContainer
                              : null),
                    ),
                    onPressed: _solved ? null : () => _choose(opt),
                    child: Text(
                      opt,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (_showWrongHint)
          Card(
            color: scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.explanationVi,
                      style: TextStyle(
                        fontSize: 15,
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
                      item.fullSentenceEn,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Nghe lại câu',
                    onPressed: () => _audio.speakSentence(item.fullSentenceEn),
                    icon: const Icon(Icons.volume_up_rounded),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: _nextItem,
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
      icon: Icons.auto_stories_rounded,
      accentColor: Theme.of(context).colorScheme.primary,
      title: 'Hoàn thành "${widget.deck.shortLabel}"!',
      subtitle:
          'Đã hoàn thành ${_roundItems.length}/${_roundItems.length} câu · '
          'Số lần chọn nhầm: $_wrongAttempts',
      xpAwarded: widget.onAwardXp != null ? _xpReward : null,
      primaryActionLabel: 'Luyện lượt mới',
      onPrimaryAction: _startNewRound,
      onSecondaryAction: () => Navigator.of(context).pop(),
    );
  }
}
