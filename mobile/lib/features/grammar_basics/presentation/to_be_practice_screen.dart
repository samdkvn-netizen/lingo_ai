import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/widgets/lesson_celebration.dart';
import '../../vocabulary/presentation/widgets/word_tile_builder.dart';
import '../data/to_be_lessons.dart';

/// Offline A1 Grammar Basics screen for the verb **`to be` (`am / is / are`)**.
///
/// Includes a super-compact cheat-sheet card at the top and alternates between:
/// 1. Quick fill-in-the-blank with 3 large `[am]` `[is]` `[are]` buttons.
/// 2. Short `to be` sentence arrangement reusing [WordTileBuilderWidget].
class ToBePracticeScreen extends StatefulWidget {
  final List<ToBeLessonItem> lessons;
  final VocabAudioService? audioService;
  final int roundLength;
  final Future<void> Function(int xp)? onAwardXp;
  final Random? random;

  const ToBePracticeScreen({
    super.key,
    this.lessons = kToBeLessons,
    this.audioService,
    this.roundLength = 8,
    this.onAwardXp,
    this.random,
  });

  @override
  State<ToBePracticeScreen> createState() => _ToBePracticeScreenState();
}

class _ToBePracticeScreenState extends State<ToBePracticeScreen> {
  static const int _xpReward = 10;
  static const List<String> _beOptions = ['am', 'is', 'are'];

  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  List<ToBeLessonItem> _roundItems = const [];
  int _index = 0;

  // Fill-blank state
  String? _selectedBe;

  // Arrange-sentence state
  List<String> _expectedTokens = const [];
  List<String> _bankTokens = const [];
  List<int> _selectedIndices = <int>[];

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
    final fillPool = widget.lessons
        .where((e) => e.type == ToBeQuestionType.fillBlank)
        .toList();
    final arrangePool = widget.lessons
        .where((e) => e.type == ToBeQuestionType.arrangeSentence)
        .toList();
    if (widget.random != null || widget.lessons == kToBeLessons) {
      fillPool.shuffle(rng);
      arrangePool.shuffle(rng);
    }

    // Interleave fill-blank and arrange-sentence items for variety.
    final mixed = <ToBeLessonItem>[];
    var f = 0;
    var a = 0;
    while (mixed.length < widget.roundLength &&
        (f < fillPool.length || a < arrangePool.length)) {
      if (f < fillPool.length) {
        mixed.add(fillPool[f++]);
      }
      if (mixed.length < widget.roundLength && a < arrangePool.length) {
        mixed.add(arrangePool[a++]);
      }
    }

    setState(() {
      _roundItems = mixed;
      _index = 0;
      _wrongAttempts = 0;
      _completed = false;
      _xpAwarded = false;
    });
    if (mixed.isNotEmpty) {
      _setupCurrentItem();
    }
  }

  void _setupCurrentItem() {
    final item = _roundItems[_index];
    final rng = widget.random ?? Random();
    if (item.type == ToBeQuestionType.arrangeSentence) {
      final expected = SentenceTileHelper.tokenize(item.fullSentenceEn);
      final bank = SentenceTileHelper.shuffleDistinct(expected, random: rng);
      setState(() {
        _expectedTokens = expected;
        _bankTokens = bank;
        _selectedIndices = <int>[];
        _selectedBe = null;
        _solved = false;
        _showWrongHint = false;
      });
    } else {
      setState(() {
        _expectedTokens = const [];
        _bankTokens = const [];
        _selectedIndices = <int>[];
        _selectedBe = null;
        _solved = false;
        _showWrongHint = false;
      });
    }
  }

  ToBeLessonItem get _current => _roundItems[_index];

  void _chooseBe(String choice) {
    if (_solved) return;
    final isRight =
        choice.toLowerCase() == _current.correctBe.trim().toLowerCase();
    if (isRight) {
      setState(() {
        _selectedBe = choice;
        _solved = true;
        _showWrongHint = false;
      });
      _audio.speakSentence(_current.fullSentenceEn);
    } else {
      setState(() {
        _selectedBe = choice;
        _wrongAttempts++;
        _showWrongHint = true;
      });
    }
  }

  void _tapArrangeBank(int bankIndex) {
    if (_solved || _selectedIndices.contains(bankIndex)) return;
    setState(() {
      _selectedIndices = [..._selectedIndices, bankIndex];
      _showWrongHint = false;
    });
    if (_selectedIndices.length == _expectedTokens.length) {
      final chosen = _selectedIndices.map((i) => _bankTokens[i]).toList();
      if (SentenceTileHelper.matchesOrder(chosen, _expectedTokens)) {
        setState(() {
          _solved = true;
          _showWrongHint = false;
        });
        _audio.speakSentence(_current.fullSentenceEn);
      } else {
        setState(() {
          _wrongAttempts++;
          _showWrongHint = true;
        });
      }
    }
  }

  void _tapArrangeSelected(int pos) {
    if (_solved) return;
    setState(() {
      final copy = List<int>.from(_selectedIndices)..removeAt(pos);
      _selectedIndices = copy;
      _showWrongHint = false;
    });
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
    setState(() => _index++);
    _setupCurrentItem();
  }

  @override
  Widget build(BuildContext context) {
    if (_roundItems.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Động từ to be (am / is / are)')),
        body: const Center(child: Text('Chưa có bài luyện tập nào.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _completed
              ? 'Động từ to be'
              : 'Động từ to be (${_index + 1}/${_roundItems.length})',
        ),
      ),
      body: SafeArea(
        child: _completed ? _buildSummary(context) : _buildPractice(context),
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.secondaryContainer.withValues(alpha: 0.45),
      child: const Padding(
        padding: EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mẹo nhớ nhanh "to be" (A1)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 6),
            Text(
              '• I → am   ·   He / She / It → is   ·   You / We / They → are\n'
              '• Phủ định: thêm not (am not / is not / are not)\n'
              '• Câu hỏi: đảo Am / Is / Are lên đầu câu',
              style: TextStyle(fontSize: 14, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPractice(BuildContext context) {
    final item = _current;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSummaryCard(context),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(
                  item.type == ToBeQuestionType.fillBlank
                      ? 'Chọn am / is / are điền vào chỗ trống:'
                      : 'Xếp lại câu đúng với động từ to be:',
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                if (item.type == ToBeQuestionType.fillBlank) ...[
                  Text(
                    _solved ? item.fullSentenceEn : item.promptEn,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  item.meaningVi,
                  style: TextStyle(
                    fontSize:
                        item.type == ToBeQuestionType.arrangeSentence ? 21 : 17,
                    fontWeight: item.type == ToBeQuestionType.arrangeSentence
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: item.type == ToBeQuestionType.arrangeSentence
                        ? null
                        : scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (item.type == ToBeQuestionType.fillBlank)
          Row(
            children: [
              for (final opt in _beOptions)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilledButton.tonal(
                      key: ValueKey('to_be_btn_$opt'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 56),
                        backgroundColor: _solved && opt == item.correctBe
                            ? Colors.green.withValues(alpha: 0.22)
                            : (_showWrongHint && _selectedBe == opt
                                ? scheme.errorContainer
                                : null),
                      ),
                      onPressed: _solved ? null : () => _chooseBe(opt),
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
          )
        else
          WordTileBuilderWidget(
            bankTokens: _bankTokens,
            selectedBankIndices: _selectedIndices,
            locked: _solved,
            isCorrect: _solved ? true : (_showWrongHint ? false : null),
            onTapBankIndex: _tapArrangeBank,
            onTapSelectedPosition: _tapArrangeSelected,
            onClear: () => setState(() {
              _selectedIndices = <int>[];
              _showWrongHint = false;
            }),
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
      accentColor: Theme.of(context).colorScheme.secondary,
      title: 'Hoàn thành bài "to be"!',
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
