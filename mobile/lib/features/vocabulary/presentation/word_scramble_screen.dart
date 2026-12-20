import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/widgets/lesson_celebration.dart';
import '../domain/vocab_srs.dart';

/// Pure helper logic for `WordScrambleScreen` (easy to unit test).
class WordScrambleHelper {
  const WordScrambleHelper._();

  static final RegExp _singleAsciiWord = RegExp(r'^[a-zA-Z]{3,8}$');

  /// Keeps only single words without spaces, 3–8 ASCII letters long.
  static List<VocabItem> filterEligibleWords(List<VocabItem> words) {
    final seen = <String>{};
    final result = <VocabItem>[];
    for (final item in words) {
      final w = item.word.trim();
      if (!_singleAsciiWord.hasMatch(w)) continue;
      final lower = w.toLowerCase();
      if (seen.add(lower)) {
        result.add(item);
      }
    }
    return List.unmodifiable(result);
  }

  /// Splits [word] into scrambled single-letter strings. Guaranteed not to
  /// match the exact original order when at least 2 distinct letters exist.
  static List<String> scrambleLetters(String word, {Random? random}) {
    final letters = word.trim().toLowerCase().split('');
    if (letters.length <= 1) return letters;
    final rng = random ?? Random();
    final copy = List<String>.from(letters);
    final hasDistinct = letters.toSet().length > 1;
    for (var attempt = 0; attempt < 8; attempt++) {
      copy.shuffle(rng);
      if (!hasDistinct || copy.join() != letters.join()) {
        return copy;
      }
    }
    final first = copy.removeAt(0);
    copy.add(first);
    return copy;
  }

  /// Checks whether [selectedLetters] forms [targetWord] (case-insensitive).
  static bool isCorrect(List<String> selectedLetters, String targetWord) {
    return selectedLetters.join().toLowerCase() ==
        targetWord.trim().toLowerCase();
  }

  /// Computes the next selected-bank-indices list after applying **Gợi ý 1 chữ**.
  ///
  /// Keeps any already-correct prefix, removes any wrong suffix, and appends
  /// the next correct letter from unused tiles in [bankLetters].
  static List<int> applyOneLetterHint({
    required List<String> bankLetters,
    required List<int> selectedIndices,
    required String targetWord,
  }) {
    final target = targetWord.trim().toLowerCase().split('');
    // Keep only the valid prefix matching `target`.
    final prefix = <int>[];
    for (var i = 0; i < selectedIndices.length && i < target.length; i++) {
      final idx = selectedIndices[i];
      if (bankLetters[idx].toLowerCase() == target[i]) {
        prefix.add(idx);
      } else {
        break;
      }
    }
    if (prefix.length >= target.length) {
      return prefix;
    }
    final neededChar = target[prefix.length];
    for (var i = 0; i < bankLetters.length; i++) {
      if (!prefix.contains(i) && bankLetters[i].toLowerCase() == neededChar) {
        prefix.add(i);
        break;
      }
    }
    return prefix;
  }
}

/// Interactive offline **Word Scramble** screen with audio & 1-letter hint.
///
/// Independent of SRS so learners can practice spelling freely without
/// perturbing their spaced-repetition schedule.
class WordScrambleScreen extends StatefulWidget {
  final List<VocabItem> words;
  final VocabAudioService? audioService;
  final int roundLength;
  final Future<void> Function(int xp)? onAwardXp;
  final Random? random;

  const WordScrambleScreen({
    super.key,
    required this.words,
    this.audioService,
    this.roundLength = 6,
    this.onAwardXp,
    this.random,
  });

  @override
  State<WordScrambleScreen> createState() => _WordScrambleScreenState();
}

class _WordScrambleScreenState extends State<WordScrambleScreen> {
  static const int _xpReward = 10;

  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  List<VocabItem> _roundWords = const [];
  int _index = 0;
  List<String> _bankLetters = const [];
  List<int> _selectedIndices = <int>[];

  bool _solved = false;
  bool _wrongAttempt = false;
  int _hintsUsed = 0;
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
      WordScrambleHelper.filterEligibleWords(widget.words),
    )..shuffle(rng);
    final picked = eligible.take(widget.roundLength).toList();

    setState(() {
      _roundWords = picked;
      _index = 0;
      _hintsUsed = 0;
      _completed = false;
      _xpAwarded = false;
    });
    if (picked.isNotEmpty) {
      _setupCurrentWord();
    }
  }

  void _setupCurrentWord() {
    final item = _roundWords[_index];
    final rng = widget.random ?? Random();
    setState(() {
      _bankLetters =
          WordScrambleHelper.scrambleLetters(item.word, random: rng);
      _selectedIndices = <int>[];
      _solved = false;
      _wrongAttempt = false;
    });
  }

  VocabItem get _current => _roundWords[_index];

  void _tapBankTile(int bankIndex) {
    if (_solved || _selectedIndices.contains(bankIndex)) return;
    setState(() {
      _selectedIndices = [..._selectedIndices, bankIndex];
      _wrongAttempt = false;
    });
    _checkIfFilled();
  }

  void _tapSelectedSlot(int slotPos) {
    if (_solved) return;
    setState(() {
      final copy = List<int>.from(_selectedIndices)..removeAt(slotPos);
      _selectedIndices = copy;
      _wrongAttempt = false;
    });
  }

  void _useHint() {
    if (_solved) return;
    final nextIndices = WordScrambleHelper.applyOneLetterHint(
      bankLetters: _bankLetters,
      selectedIndices: _selectedIndices,
      targetWord: _current.word,
    );
    setState(() {
      _selectedIndices = nextIndices;
      _hintsUsed++;
      _wrongAttempt = false;
    });
    _checkIfFilled();
  }

  void _checkIfFilled() {
    if (_selectedIndices.length < _bankLetters.length) return;
    final formed = _selectedIndices.map((i) => _bankLetters[i]).toList();
    if (WordScrambleHelper.isCorrect(formed, _current.word)) {
      setState(() {
        _solved = true;
        _wrongAttempt = false;
      });
      // Auto-speak the solved word.
      _audio.speakWord(_current.word, audioUrl: _current.audioUrl);
    } else {
      setState(() => _wrongAttempt = true);
    }
  }

  Future<void> _nextQuestion() async {
    await _audio.stop();
    if (_index + 1 >= _roundWords.length) {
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
    _setupCurrentWord();
  }

  @override
  Widget build(BuildContext context) {
    if (_roundWords.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Sắp xếp chữ cái')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Không có từ đơn (3–8 chữ cái) phù hợp trong bộ lọc hiện tại.',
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
              ? 'Sắp xếp chữ cái'
              : 'Sắp xếp chữ cái (${_index + 1}/${_roundWords.length})',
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
                  'Nghĩa tiếng Việt',
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.meaningVi,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: () =>
                          _audio.speakWord(item.word, audioUrl: item.audioUrl),
                      icon: const Icon(Icons.volume_up_rounded),
                      label: const Text('Nghe'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: () =>
                          _audio.speakSlow(item.word, audioUrl: item.audioUrl),
                      icon: const Icon(Icons.slow_motion_video_rounded),
                      label: const Text('Nghe chậm'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        // Answer letter slots
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (var pos = 0; pos < _bankLetters.length; pos++)
              _LetterSlot(
                key: ValueKey('scramble_slot_$pos'),
                letter: pos < _selectedIndices.length
                    ? _bankLetters[_selectedIndices[pos]].toUpperCase()
                    : '',
                isSolved: _solved,
                isWrong: _wrongAttempt,
                onTap: pos < _selectedIndices.length && !_solved
                    ? () => _tapSelectedSlot(pos)
                    : null,
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_wrongAttempt)
          Text(
            'Chưa đúng thứ tự — chạm vào ô chữ để bỏ ra hoặc bấm "Gợi ý 1 chữ".',
            style: TextStyle(color: scheme.error, fontSize: 15),
            textAlign: TextAlign.center,
          ),
        if (_solved)
          Card(
            color: Colors.green.withValues(alpha: 0.14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle, color: Colors.green.shade700),
                      const SizedBox(width: 8),
                      Text(
                        'Chính xác! ${item.word}',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.green.shade800,
                        ),
                      ),
                    ],
                  ),
                  if (item.phoneticIpa.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.phoneticIpa,
                      style: TextStyle(
                        fontSize: 17,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 20),
        // Scrambled bank tiles
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            for (var i = 0; i < _bankLetters.length; i++)
              SizedBox(
                width: 54,
                height: 54,
                child: FilledButton.tonal(
                  key: ValueKey('scramble_bank_$i'),
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: (_solved || _selectedIndices.contains(i))
                      ? null
                      : () => _tapBankTile(i),
                  child: Text(
                    _selectedIndices.contains(i)
                        ? ''
                        : _bankLetters[i].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 24),
        if (!_solved)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                  ),
                  onPressed: _selectedIndices.isEmpty
                      ? null
                      : () => setState(() {
                            _selectedIndices = <int>[];
                            _wrongAttempt = false;
                          }),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Xóa hết'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 50),
                  ),
                  onPressed: _useHint,
                  icon: const Icon(Icons.lightbulb_outline),
                  label: const Text('Gợi ý 1 chữ'),
                ),
              ),
            ],
          )
        else
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: _nextQuestion,
            icon: const Icon(Icons.arrow_forward),
            label: Text(
              _index + 1 >= _roundWords.length
                  ? 'Xem kết quả'
                  : 'Câu tiếp theo',
            ),
          ),
      ],
    );
  }

  Widget _buildSummary(BuildContext context) {
    return LessonCelebration(
      icon: Icons.spellcheck_rounded,
      accentColor: Theme.of(context).colorScheme.primary,
      title: 'Hoàn thành xếp chữ!',
      subtitle:
          'Đã ghép đúng ${_roundWords.length}/${_roundWords.length} từ · '
          'Gợi ý đã dùng: $_hintsUsed',
      xpAwarded: widget.onAwardXp != null ? _xpReward : null,
      primaryActionLabel: 'Chơi lượt mới',
      onPrimaryAction: _startNewRound,
      onSecondaryAction: () => Navigator.of(context).pop(),
    );
  }
}

class _LetterSlot extends StatelessWidget {
  final String letter;
  final bool isSolved;
  final bool isWrong;
  final VoidCallback? onTap;

  const _LetterSlot({
    super.key,
    required this.letter,
    required this.isSolved,
    required this.isWrong,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color border;
    final Color bg;
    if (isSolved) {
      border = Colors.green.shade600;
      bg = Colors.green.withValues(alpha: 0.16);
    } else if (isWrong) {
      border = scheme.error;
      bg = scheme.errorContainer;
    } else if (letter.isNotEmpty) {
      border = scheme.primary;
      bg = scheme.primaryContainer;
    } else {
      border = scheme.outlineVariant;
      bg = scheme.surfaceContainerLowest;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: 48,
      height: 52,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 2),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Center(
            child: Text(
              letter,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ),
    );
  }
}
