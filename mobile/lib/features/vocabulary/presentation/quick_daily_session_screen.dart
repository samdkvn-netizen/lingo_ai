import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/widgets/lesson_celebration.dart';
import '../../ai_call/data/ai_call_service.dart';
import '../../ai_call/presentation/ai_call_screen.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../profile/data/user_profile_repository.dart';
import '../data/vocab_repository.dart';
import '../domain/vocab_srs.dart';
import 'widgets/word_tile_builder.dart';

enum _QuickStep { flashcards, matching, sentences, done }

/// 3-minute closed-loop offline daily study session:
/// 1. 4 Flashcards (prioritizing due SRS words, then new words).
/// 2. 1 Matching Pairs round with those exact 4 words (with audio).
/// 3. 2 short Sentence Builder questions (4–8 words).
///
/// Completing all 3 steps awards `+15 XP`, updates daily Streak, and offers a
/// direct CTA to practice those exact words with Milo/Rex in `Learning Mode`.
class QuickDailySessionScreen extends StatefulWidget {
  final VocabRepository vocabRepository;
  final VocabAudioService? audioService;
  final AiCallService? aiCallService;
  final SqliteUserProfileRepository? profileRepository;
  final LingoCharacter defaultCharacter;
  final Future<void> Function(int xp)? onSessionCompleted;
  final Random? random;

  const QuickDailySessionScreen({
    super.key,
    required this.vocabRepository,
    this.audioService,
    this.aiCallService,
    this.profileRepository,
    this.defaultCharacter = LingoCharacter.milo,
    this.onSessionCompleted,
    this.random,
  });

  @override
  State<QuickDailySessionScreen> createState() =>
      _QuickDailySessionScreenState();
}

class _QuickDailySessionScreenState extends State<QuickDailySessionScreen> {
  static const int _xpReward = 15;
  static const List<VocabItem> _fallbackSentenceItems = [
    VocabItem(
      id: 'qds_fb_1',
      word: 'morning',
      phoneticIpa: '/ˈmɔːrnɪŋ/',
      partOfSpeech: 'noun',
      meaningVi: 'buổi sáng',
      exampleSentence: 'I drink coffee every morning.',
      exampleTranslationVi: 'Tôi uống cà phê mỗi sáng.',
      topic: 'daily_life',
      dayIndex: 1,
    ),
    VocabItem(
      id: 'qds_fb_2',
      word: 'today',
      phoneticIpa: '/təˈdeɪ/',
      partOfSpeech: 'noun',
      meaningVi: 'hôm nay',
      exampleSentence: 'I am very happy today.',
      exampleTranslationVi: 'Hôm nay tôi rất vui.',
      topic: 'daily_life',
      dayIndex: 1,
    ),
  ];

  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  bool _loading = true;
  _QuickStep _step = _QuickStep.flashcards;

  List<VocabItem> _sessionWords = const [];
  List<VocabItem> _sentenceItems = const [];

  // Step 1: Flashcards
  int _cardIndex = 0;

  // Step 2: Matching Pairs
  List<VocabItem> _rightMatchItems = const [];
  final Set<String> _matchedIds = <String>{};
  String? _selectedLeftId;
  String? _selectedRightId;
  String? _wrongLeftId;
  String? _wrongRightId;
  Timer? _mismatchTimer;

  // Step 3: Sentence Builder
  int _sentenceIndex = 0;
  List<String> _expectedTokens = const [];
  List<String> _bankTokens = const [];
  List<int> _selectedTileIndices = <int>[];
  bool _sentenceSolved = false;
  bool _sentenceWrong = false;

  bool _rewardCommitted = false;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _prepareSession();
  }

  @override
  void dispose() {
    _mismatchTimer?.cancel();
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  Future<void> _prepareSession() async {
    await widget.vocabRepository.ensureSeeded();
    final due = await widget.vocabRepository.dueForReview();
    final all = await widget.vocabRepository.filterVocab();

    final seen = <String>{};
    final picked = <VocabItem>[];
    for (final item in [...due, ...all]) {
      final key = item.word.trim().toLowerCase();
      if (key.isEmpty || item.meaningVi.trim().isEmpty) continue;
      if (seen.add(key)) {
        picked.add(item);
        if (picked.length == 4) break;
      }
    }

    // Pick 2 short sentences (4–8 words), preferring the 4 session words.
    final sentencePool = <VocabItem>[];
    final seenSentence = <String>{};
    for (final item in [...picked, ...all, ..._fallbackSentenceItems]) {
      final en = item.exampleSentence.trim();
      final vi = item.exampleTranslationVi.trim();
      if (en.isEmpty || vi.isEmpty) continue;
      if (!SentenceTileHelper.isEligibleSentence(en)) continue;
      if (seenSentence.add(en.toLowerCase())) {
        sentencePool.add(item);
        if (sentencePool.length == 2) break;
      }
    }

    final rng = widget.random ?? Random();
    final rightShuffled = List<VocabItem>.from(picked)..shuffle(rng);
    if (picked.length > 1 &&
        List.generate(picked.length, (i) => picked[i].id == rightShuffled[i].id)
            .every((same) => same)) {
      final first = rightShuffled.removeAt(0);
      rightShuffled.add(first);
    }

    if (!mounted) return;
    setState(() {
      _sessionWords = picked;
      _rightMatchItems = rightShuffled;
      _sentenceItems = sentencePool;
      _loading = false;
      _step = _QuickStep.flashcards;
      _cardIndex = 0;
    });
  }

  // ── Step 1: Flashcards ────────────────────────────────────────────────────

  Future<void> _nextFlashcard() async {
    await _audio.stop();
    if (_cardIndex + 1 >= _sessionWords.length) {
      setState(() {
        _step = _QuickStep.matching;
        _matchedIds.clear();
        _selectedLeftId = null;
        _selectedRightId = null;
      });
      return;
    }
    setState(() => _cardIndex++);
  }

  // ── Step 2: Matching Pairs ────────────────────────────────────────────────

  void _tapMatchEn(VocabItem item) {
    if (_matchedIds.contains(item.id)) return;
    _mismatchTimer?.cancel();
    _audio.speakWord(item.word, audioUrl: item.audioUrl);
    setState(() {
      _wrongLeftId = null;
      _wrongRightId = null;
      _selectedLeftId = item.id;
    });
    _checkMatchPair();
  }

  void _tapMatchVi(VocabItem item) {
    if (_matchedIds.contains(item.id)) return;
    _mismatchTimer?.cancel();
    setState(() {
      _wrongLeftId = null;
      _wrongRightId = null;
      _selectedRightId = item.id;
    });
    _checkMatchPair();
  }

  void _checkMatchPair() {
    final left = _selectedLeftId;
    final right = _selectedRightId;
    if (left == null || right == null) return;
    if (left == right) {
      setState(() {
        _matchedIds.add(left);
        _selectedLeftId = null;
        _selectedRightId = null;
      });
      if (_matchedIds.length == _sessionWords.length) {
        _enterSentenceStep();
      }
    } else {
      setState(() {
        _wrongLeftId = left;
        _wrongRightId = right;
        _selectedLeftId = null;
        _selectedRightId = null;
      });
      _mismatchTimer = Timer(const Duration(milliseconds: 420), () {
        if (!mounted) return;
        setState(() {
          _wrongLeftId = null;
          _wrongRightId = null;
        });
      });
    }
  }

  // ── Step 3: Sentence Builder ──────────────────────────────────────────────

  void _enterSentenceStep() {
    _audio.stop();
    setState(() {
      _step = _QuickStep.sentences;
      _sentenceIndex = 0;
    });
    _setupCurrentSentence();
  }

  void _setupCurrentSentence() {
    final item = _sentenceItems[_sentenceIndex];
    final rng = widget.random ?? Random();
    final expected = SentenceTileHelper.tokenize(item.exampleSentence);
    final bank = SentenceTileHelper.shuffleDistinct(expected, random: rng);
    setState(() {
      _expectedTokens = expected;
      _bankTokens = bank;
      _selectedTileIndices = <int>[];
      _sentenceSolved = false;
      _sentenceWrong = false;
    });
  }

  void _tapSentenceBank(int bankIndex) {
    if (_sentenceSolved || _selectedTileIndices.contains(bankIndex)) return;
    setState(() {
      _selectedTileIndices = [..._selectedTileIndices, bankIndex];
      _sentenceWrong = false;
    });
    if (_selectedTileIndices.length == _expectedTokens.length) {
      final chosen = _selectedTileIndices.map((i) => _bankTokens[i]).toList();
      if (SentenceTileHelper.matchesOrder(chosen, _expectedTokens)) {
        setState(() {
          _sentenceSolved = true;
          _sentenceWrong = false;
        });
        _audio.speakSentence(_sentenceItems[_sentenceIndex].exampleSentence);
      } else {
        setState(() => _sentenceWrong = true);
      }
    }
  }

  void _tapSentenceSelected(int pos) {
    if (_sentenceSolved) return;
    setState(() {
      final copy = List<int>.from(_selectedTileIndices)..removeAt(pos);
      _selectedTileIndices = copy;
      _sentenceWrong = false;
    });
  }

  Future<void> _nextSentence() async {
    await _audio.stop();
    if (_sentenceIndex + 1 >= _sentenceItems.length) {
      await _finishSession();
      return;
    }
    setState(() => _sentenceIndex++);
    _setupCurrentSentence();
  }

  Future<void> _finishSession() async {
    setState(() => _step = _QuickStep.done);
    if (_rewardCommitted) return;
    _rewardCommitted = true;
    try {
      if (widget.profileRepository != null) {
        await widget.profileRepository!.recordStudySession(xpDelta: _xpReward);
      }
      if (widget.onSessionCompleted != null) {
        await widget.onSessionCompleted!(_xpReward);
      }
    } catch (_) {
      // Non-fatal: still show celebration.
    }
  }

  Future<void> _openAiCallWithSessionWords() async {
    await _audio.stop();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AiCallScreen(
          character: widget.defaultCharacter,
          vocabRepository: widget.vocabRepository,
          audioService: widget.audioService,
          aiCallService: widget.aiCallService,
          profileRepository: widget.profileRepository,
          initialMode: AiCallMode.learning,
          initialWords: _sessionWords,
        ),
      ),
    );
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Học nhanh 3 phút')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_sessionWords.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Học nhanh 3 phút')),
        body: const Center(child: Text('Chưa có từ vựng để bắt đầu phiên học.')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Học nhanh 3 phút')),
      body: SafeArea(
        child: Column(
          children: [
            if (_step != _QuickStep.done) _buildStepper(context),
            Expanded(
              child: switch (_step) {
                _QuickStep.flashcards => _buildFlashcardStep(context),
                _QuickStep.matching => _buildMatchingStep(context),
                _QuickStep.sentences => _buildSentenceStep(context),
                _QuickStep.done => _buildDoneStep(context),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepper(BuildContext context) {
    final stepNum = switch (_step) {
      _QuickStep.flashcards => 1,
      _QuickStep.matching => 2,
      _QuickStep.sentences => 3,
      _QuickStep.done => 3,
    };
    final label = switch (_step) {
      _QuickStep.flashcards => 'Bước 1/3 · Nghe 4 Flashcard',
      _QuickStep.matching => 'Bước 2/3 · Nối cặp 4 từ vừa học',
      _QuickStep.sentences => 'Bước 3/3 · Xếp 2 câu mẫu',
      _QuickStep.done => '',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: stepNum / 3,
              minHeight: 8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlashcardStep(BuildContext context) {
    final item = _sessionWords[_cardIndex];
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  'Thẻ ${_cardIndex + 1}/${_sessionWords.length}',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Text(
                  item.word,
                  style: Theme.of(context).textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                if (item.phoneticIpa.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    item.phoneticIpa,
                    style:
                        TextStyle(fontSize: 17, color: scheme.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  item.meaningVi,
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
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
        FilledButton.icon(
          key: const ValueKey('qds_next_card_btn'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
          onPressed: _nextFlashcard,
          icon: const Icon(Icons.arrow_forward_rounded),
          label: Text(
            _cardIndex + 1 >= _sessionWords.length
                ? 'Qua bước Nối cặp'
                : 'Thẻ tiếp theo',
          ),
        ),
      ],
    );
  }

  Widget _buildMatchingStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Chạm thẻ tiếng Anh (tự phát âm) rồi chọn nghĩa tiếng Việt tương ứng.',
          style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in _sessionWords)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _QuickMatchTile(
                        key: ValueKey('qds_match_en_${item.id}'),
                        label: item.word,
                        isMatched: _matchedIds.contains(item.id),
                        isSelected: _selectedLeftId == item.id,
                        isWrong: _wrongLeftId == item.id,
                        onTap: () => _tapMatchEn(item),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in _rightMatchItems)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _QuickMatchTile(
                        key: ValueKey('qds_match_vi_${item.id}'),
                        label: item.meaningVi,
                        isMatched: _matchedIds.contains(item.id),
                        isSelected: _selectedRightId == item.id,
                        isWrong: _wrongRightId == item.id,
                        onTap: () => _tapMatchVi(item),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSentenceStep(BuildContext context) {
    final item = _sentenceItems[_sentenceIndex];
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  'Câu ${_sentenceIndex + 1}/${_sentenceItems.length}',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                Text(
                  item.exampleTranslationVi,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                  ),
                  onPressed: () => _audio.speakSentence(item.exampleSentence),
                  icon: const Icon(Icons.volume_up_rounded),
                  label: const Text('Nghe mẫu'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        WordTileBuilderWidget(
          bankTokens: _bankTokens,
          selectedBankIndices: _selectedTileIndices,
          locked: _sentenceSolved,
          isCorrect: _sentenceSolved ? true : (_sentenceWrong ? false : null),
          onTapBankIndex: _tapSentenceBank,
          onTapSelectedPosition: _tapSentenceSelected,
          onClear: () => setState(() {
            _selectedTileIndices = <int>[];
            _sentenceWrong = false;
          }),
        ),
        const SizedBox(height: 14),
        if (_sentenceWrong)
          Text(
            'Thứ tự từ chưa khớp — chạm vào từ phía trên để đổi lại nhé!',
            style: TextStyle(color: scheme.error, fontSize: 15),
            textAlign: TextAlign.center,
          ),
        if (_sentenceSolved) ...[
          Card(
            color: Colors.green.withValues(alpha: 0.14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                item.exampleSentence,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.green.shade800,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('qds_next_sentence_btn'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: _nextSentence,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text(
              _sentenceIndex + 1 >= _sentenceItems.length
                  ? 'Hoàn thành phiên học'
                  : 'Câu tiếp theo',
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDoneStep(BuildContext context) {
    return LessonCelebration(
      icon: Icons.bolt_rounded,
      accentColor: Theme.of(context).colorScheme.secondary,
      title: 'Hoàn thành phiên 3 phút!',
      subtitle:
          'Bạn đã ôn 4 từ mới, nối cặp và ghép 2 câu mẫu. Streak hôm nay đã được giữ vững!',
      xpAwarded: _xpReward,
      primaryActionLabel:
          'Gọi ${widget.defaultCharacter.displayName} dùng ngay từ vừa học',
      onPrimaryAction: _openAiCallWithSessionWords,
      secondaryActionLabel: 'Về Trang chủ',
      onSecondaryAction: () => Navigator.of(context).pop(),
    );
  }
}

class _QuickMatchTile extends StatelessWidget {
  final String label;
  final bool isMatched;
  final bool isSelected;
  final bool isWrong;
  final VoidCallback onTap;

  const _QuickMatchTile({
    super.key,
    required this.label,
    required this.isMatched,
    required this.isSelected,
    required this.isWrong,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color bg;
    final Color border;
    if (isMatched) {
      bg = Colors.green.withValues(alpha: 0.16);
      border = Colors.green.shade600;
    } else if (isWrong) {
      bg = scheme.errorContainer;
      border = scheme.error;
    } else if (isSelected) {
      bg = scheme.primaryContainer;
      border = scheme.primary;
    } else {
      bg = scheme.surface;
      border = scheme.outlineVariant;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: border,
          width: (isMatched || isSelected || isWrong) ? 2 : 1.2,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: isMatched ? null : onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}
