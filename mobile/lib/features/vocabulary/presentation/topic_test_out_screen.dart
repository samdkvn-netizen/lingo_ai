import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/character_voice_lines.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/domain/gamification_config.dart';
import '../../gamification/domain/lifetime_rank.dart';
import '../../gamification/presentation/victory_card_sheet.dart';
import '../data/vocab_repository.dart';
import '../domain/vocab_srs.dart';

enum _TestOutKind { listenChoice, wordScramble, sentenceBuilder }

class _TestOutQuestion {
  final _TestOutKind kind;
  final VocabItem item;
  final List<String> options;
  final String expectedAnswer;

  const _TestOutQuestion({
    required this.kind,
    required this.item,
    required this.options,
    required this.expectedAnswer,
  });
}

/// 100% Zero-Mistake Topic Test-Out Screen (9 mixed questions:
/// 3 Listen-Choice + 3 Word Scramble + 3 Sentence Builder).
///
/// - 1 mistake immediately stops the challenge, marks the missed word weak
///   (`reviewDue`, `easeFactor = 1.8`) so it surfaces in "Từ hay sai", and
///   offers immediate review of that word (or 15-min cooldown).
/// - 9/9 (100%) grants fixed `+25 XP` (`topic_test_out`, idempotent once per
///   topic, respecting the 120 XP/day cap) and promotes all topic words to
///   long-term SRS (`mastered`, 14-day interval).
class TopicTestOutScreen extends StatefulWidget {
  final String topicKey;
  final String topicTitleVi;
  final List<VocabItem> topicWords;
  final VocabRepository repository;
  final VocabAudioService? audioService;
  final GamificationEngine? gamificationEngine;
  final LingoCharacter character;
  final RexRoastLevel rexLevel;

  const TopicTestOutScreen({
    super.key,
    required this.topicKey,
    required this.topicTitleVi,
    required this.topicWords,
    required this.repository,
    this.audioService,
    this.gamificationEngine,
    this.character = LingoCharacter.milo,
    this.rexLevel = RexRoastLevel.moderate,
  });

  @override
  State<TopicTestOutScreen> createState() => _TopicTestOutScreenState();
}

class _TopicTestOutScreenState extends State<TopicTestOutScreen> {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  late final List<_TestOutQuestion> _questions;

  int _index = 0;
  bool _failed = false;
  bool _passed = false;
  VocabItem? _missedItem;
  int _xpAwarded = 0;
  final List<String> _pickedTiles = [];
  List<String> _remainingTiles = [];

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _questions = _buildQuestions();
    _prepareCurrentQuestion();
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

  List<_TestOutQuestion> _buildQuestions() {
    final rng = Random();
    final pool = List<VocabItem>.of(widget.topicWords)..shuffle(rng);
    if (pool.isEmpty) return const [];

    final questions = <_TestOutQuestion>[];
    final total = pool.length < 9 ? pool.length : 9;
    for (var i = 0; i < total; i++) {
      final item = pool[i];
      final kind = i < 3
          ? _TestOutKind.listenChoice
          : (i < 6 ? _TestOutKind.wordScramble : _TestOutKind.sentenceBuilder);
      if (kind == _TestOutKind.listenChoice) {
        final wrongs = pool
            .where((w) => w.id != item.id)
            .map((w) => w.meaningVi)
            .take(3)
            .toList();
        final opts = [item.meaningVi, ...wrongs]..shuffle(rng);
        questions.add(_TestOutQuestion(
          kind: kind,
          item: item,
          options: opts,
          expectedAnswer: item.meaningVi,
        ));
      } else if (kind == _TestOutKind.wordScramble) {
        final letters = item.word.toLowerCase().split('')..shuffle(rng);
        questions.add(_TestOutQuestion(
          kind: kind,
          item: item,
          options: letters,
          expectedAnswer: item.word.toLowerCase(),
        ));
      } else {
        final tokens = item.exampleSentence
            .replaceAll(RegExp(r'[.!?]+$'), '')
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .toList();
        final shuffled = List<String>.of(tokens)..shuffle(rng);
        questions.add(_TestOutQuestion(
          kind: kind,
          item: item,
          options: shuffled,
          expectedAnswer: tokens.join(' '),
        ));
      }
    }
    return questions;
  }

  void _prepareCurrentQuestion() {
    if (_index >= _questions.length) return;
    final q = _questions[_index];
    _pickedTiles.clear();
    _remainingTiles = List<String>.of(q.options);
    if (q.kind == _TestOutKind.listenChoice) {
      _audio.speakWord(q.item.word, audioUrl: q.item.audioUrl);
    }
  }

  Future<void> _handleAnswer(bool isCorrect) async {
    final q = _questions[_index];
    if (!isCorrect) {
      LingoHaptics.medium();
      // Push missed word into "Từ hay sai" (`reviewDue` + low ease factor).
      await widget.repository.saveState(
        SrsState(
          vocabId: q.item.id,
          status: VocabStatus.reviewDue,
          easeFactor: 1.8,
          intervalDays: 0,
          repetitions: 0,
          nextReviewAt: DateTime.now(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _failed = true;
        _missedItem = q.item;
      });
      return;
    }

    LingoHaptics.light();
    if (_index + 1 >= _questions.length) {
      await _completeTestOutSuccess();
    } else {
      setState(() {
        _index++;
        _prepareCurrentQuestion();
      });
    }
  }

  Future<void> _completeTestOutSuccess() async {
    final now = DateTime.now();
    // Promote all words in this topic to long-term SRS (`mastered`, 14 days).
    for (final w in widget.topicWords) {
      await widget.repository.saveState(
        SrsState(
          vocabId: w.id,
          status: VocabStatus.mastered,
          easeFactor: 2.5,
          intervalDays: 14,
          repetitions: 3,
          nextReviewAt: now.add(const Duration(days: 14)),
        ),
      );
    }

    int awarded = 0;
    final engine = widget.gamificationEngine;
    if (engine != null) {
      final res = await engine.processEvent(
        LearningEvent(
          eventId: 'test_out:${GamificationConfig.defaultLocalUserId}:${widget.topicKey}',
          activityType: GamificationActivityType.topicTestOut,
          sourceId: widget.topicKey,
        ),
      );
      awarded = res.xpAwarded;
    }

    if (!mounted) return;
    setState(() {
      _passed = true;
      _xpAwarded = awarded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text('Thi vượt · ${widget.topicTitleVi}')),
        body: const Center(child: Text('Chủ đề chưa có đủ từ vựng để thi vượt.')),
      );
    }

    if (_failed && _missedItem != null) {
      final msg = CharacterVoiceLines.testOutFail(
        character: widget.character,
        missedWord: _missedItem!.word,
        rexLevel: widget.rexLevel,
      );
      return Scaffold(
        appBar: AppBar(title: Text('Thi vượt · ${widget.topicTitleVi}')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.cancel_outlined, size: 68, color: theme.colorScheme.error),
              const SizedBox(height: 16),
              Text(
                'Tạm dừng bài thi vượt (Yêu cầu 100%)',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(msg, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  title: Text(
                    '${_missedItem!.word}  ${_missedItem!.phoneticIpa}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(_missedItem!.meaningVi),
                  trailing: IconButton(
                    icon: const Icon(Icons.volume_up),
                    onPressed: () => _audio.speakSlow(_missedItem!.word),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Quay lại ôn từ vừa sai'),
              ),
            ],
          ),
        ),
      );
    }

    if (_passed) {
      return Scaffold(
        appBar: AppBar(title: Text('Vượt chủ đề · ${widget.topicTitleVi}')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.emoji_events_rounded,
                  size: 76, color: LingoColors.streakAmber),
              const SizedBox(height: 16),
              Text(
                'Xuất sắc 100% (${_questions.length}/${_questions.length})!',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Đã mở khóa toàn bộ ${widget.topicWords.length} từ trong chủ đề '
                '"${widget.topicTitleVi}" và đưa vào lịch ôn SRS dài hạn (14 ngày).'
                '${_xpAwarded > 0 ? '\n+$_xpAwarded XP đã được cộng vào Chuỗi hôm nay 🔥' : ''}',
                style: theme.textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: () {
                  showVictoryCardSheet(
                    context,
                    data: VictoryCardData(
                      badgeTitle: 'Vượt chủ đề 100% · 0 lỗi',
                      achievementHeadline:
                          'Chinh phục chủ đề "${widget.topicTitleVi}" (${_questions.length}/${_questions.length})',
                      learnerName: 'Học viên LINGO AI',
                      character: widget.character,
                      customQuote: widget.character == LingoCharacter.rex
                          ? '“100% không sai 1 câu nào — tạm tha cho lần này đấy.”'
                          : '“Xuất sắc 100% không sai từ nào! Bạn thật sự đã làm chủ chủ đề này!”',
                      masteredWords: widget.topicWords.length,
                      streakDays: 1,
                      lifetimeRank: LifetimeRankEngine.compute(1).current,
                    ),
                  );
                },
                icon: const Icon(Icons.share_rounded),
                label: const Text('Lưu & Chia sẻ Thẻ Chiến Thắng'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Hoàn tất'),
              ),
            ],
          ),
        ),
      );
    }

    final q = _questions[_index];
    final kindLabel = switch (q.kind) {
      _TestOutKind.listenChoice => 'Nghe & Chọn nghĩa',
      _TestOutKind.wordScramble => 'Xếp chữ (Word Scramble)',
      _TestOutKind.sentenceBuilder => 'Ghép câu (Sentence Builder)',
    };

    return Scaffold(
      appBar: AppBar(
        title: Text('Thi vượt ${_index + 1}/${_questions.length} · 100%'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LingoAnimatedProgressBar(
              progress: (_index + 1) / _questions.length,
              fillColor: LingoColors.streakAmber,
              trackColor: theme.colorScheme.surfaceContainerHigh,
            ),
            const SizedBox(height: 12),
            Text(
              kindLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            if (q.kind == _TestOutKind.listenChoice) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(q.item.word, style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 6),
                      Text(q.item.phoneticIpa,
                          style: LingoTypography.ipaStyle(context)),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _audio.speakWord(q.item.word),
                        icon: const Icon(Icons.volume_up),
                        label: const Text('Nghe lại'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              for (final opt in q.options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OutlinedButton(
                    onPressed: () => _handleAnswer(opt == q.expectedAnswer),
                    child: Text(opt),
                  ),
                ),
            ] else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        q.kind == _TestOutKind.wordScramble
                            ? 'Nghĩa: ${q.item.meaningVi}'
                            : 'Dịch câu: ${q.item.exampleTranslationVi}',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(minHeight: 54),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _pickedTiles.isEmpty
                              ? 'Chạm các thẻ bên dưới để ghép...'
                              : (q.kind == _TestOutKind.wordScramble
                                  ? _pickedTiles.join()
                                  : _pickedTiles.join(' ')),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _remainingTiles.length; i++)
                    ActionChip(
                      label: Text(_remainingTiles[i]),
                      onPressed: () {
                        LingoHaptics.selection();
                        setState(() {
                          _pickedTiles.add(_remainingTiles.removeAt(i));
                        });
                      },
                    ),
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: _pickedTiles.isEmpty
                        ? null
                        : () => setState(() => _prepareCurrentQuestion()),
                    child: const Text('Xếp lại'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _pickedTiles.isEmpty
                          ? null
                          : () {
                              final built = q.kind == _TestOutKind.wordScramble
                                  ? _pickedTiles.join().toLowerCase()
                                  : _pickedTiles.join(' ');
                              _handleAnswer(built == q.expectedAnswer);
                            },
                      child: const Text('Kiểm tra'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
