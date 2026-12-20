import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../gamification/domain/lifetime_rank.dart';
import '../../gamification/presentation/victory_card_sheet.dart';
import '../../vocabulary/domain/vocab_srs.dart';

enum _SprintQuestionType { listenMeaning, wordMeaning, fillSentence }

class _SprintQuestion {
  final _SprintQuestionType type;
  final VocabItem item;
  final String prompt;
  final List<String> options;
  final String correctOption;

  const _SprintQuestion({
    required this.type,
    required this.item,
    required this.prompt,
    required this.options,
    required this.correctOption,
  });
}

/// Weekend Sprint ("Đấu Trường Tốc Độ"):
/// 20 mixed questions (Listening + Meaning + Fill-in-Sentence) in 120 seconds,
/// ranked by Accuracy -> Speed.
class WeekendSprintScreen extends StatefulWidget {
  final String cefrTier;
  final List<VocabItem> words;
  final VocabAudioService? audioService;
  final String learnerName;
  final LingoCharacter character;
  final int masteredWords;
  final int streakDays;
  final LifetimeRankTier lifetimeRank;
  final String? profileThemeCode;
  final String? friendCode;
  final Future<int?> Function(int score, int total, int durationMs)? onSubmit;

  const WeekendSprintScreen({
    super.key,
    required this.cefrTier,
    required this.words,
    this.audioService,
    required this.learnerName,
    required this.character,
    required this.masteredWords,
    required this.streakDays,
    required this.lifetimeRank,
    this.profileThemeCode,
    this.friendCode,
    this.onSubmit,
  });

  @override
  State<WeekendSprintScreen> createState() => _WeekendSprintScreenState();
}

class _WeekendSprintScreenState extends State<WeekendSprintScreen> {
  static const int _maxQuestions = 20;
  static const int _totalSeconds = 120;

  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  late final List<_SprintQuestion> _questions;
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _timer;

  int _secondsLeft = _totalSeconds;
  int _index = 0;
  int _correct = 0;
  bool _finished = false;
  int? _submittedRank;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _questions = _generateQuestions();
    _stopwatch.start();
    if (_questions.isNotEmpty) {
      _speakIfListening();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        if (_secondsLeft <= 1) {
          t.cancel();
          _finish();
        } else {
          setState(() => _secondsLeft--);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _stopwatch.stop();
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  List<_SprintQuestion> _generateQuestions() {
    final rng = Random();
    final pool = List<VocabItem>.of(widget.words)..shuffle(rng);
    if (pool.isEmpty) return const [];
    final count = min(_maxQuestions, pool.length);
    final out = <_SprintQuestion>[];
    for (var i = 0; i < count; i++) {
      final item = pool[i];
      final type = switch (i % 3) {
        0 => _SprintQuestionType.listenMeaning,
        1 => _SprintQuestionType.wordMeaning,
        _ => _SprintQuestionType.fillSentence,
      };
      if (type == _SprintQuestionType.fillSentence) {
        final masked = item.exampleSentence.replaceAll(
          RegExp(RegExp.escape(item.word), caseSensitive: false),
          '_____',
        );
        final wrongs = pool
            .where((w) => w.id != item.id)
            .map((w) => w.word)
            .take(3)
            .toList();
        final opts = [item.word, ...wrongs]..shuffle(rng);
        out.add(_SprintQuestion(
          type: type,
          item: item,
          prompt: masked.contains('_____')
              ? '$masked\n(${item.exampleTranslationVi})'
              : 'Từ tiếng Anh của "${item.meaningVi}" là gì?',
          options: opts,
          correctOption: item.word,
        ));
      } else {
        final wrongs = pool
            .where((w) => w.id != item.id)
            .map((w) => w.meaningVi)
            .take(3)
            .toList();
        final opts = [item.meaningVi, ...wrongs]..shuffle(rng);
        out.add(_SprintQuestion(
          type: type,
          item: item,
          prompt: type == _SprintQuestionType.listenMeaning
              ? 'Nghe phát âm và chọn nghĩa đúng:'
              : item.word,
          options: opts,
          correctOption: item.meaningVi,
        ));
      }
    }
    return out;
  }

  void _speakIfListening() {
    if (_index >= _questions.length) return;
    final q = _questions[_index];
    if (q.type == _SprintQuestionType.listenMeaning) {
      _audio.speakWord(q.item.word, audioUrl: q.item.audioUrl);
    }
  }

  void _answer(String selected) {
    if (_finished || _index >= _questions.length) return;
    final q = _questions[_index];
    final isOk = selected == q.correctOption;
    if (isOk) {
      _correct++;
      LingoHaptics.light();
    } else {
      LingoHaptics.medium();
    }
    if (_index + 1 >= _questions.length) {
      _finish();
    } else {
      setState(() => _index++);
      _speakIfListening();
    }
  }

  Future<void> _finish() async {
    if (_finished) return;
    _timer?.cancel();
    _stopwatch.stop();
    setState(() => _finished = true);
    if (widget.onSubmit != null) {
      final rank = await widget.onSubmit!(
        _correct,
        _questions.length,
        _stopwatch.elapsedMilliseconds,
      );
      if (mounted) setState(() => _submittedRank = rank);
    }
  }

  void _openVictoryCard() {
    final acc = _questions.isEmpty
        ? 0
        : ((_correct / _questions.length) * 100).round();
    final sec = (_stopwatch.elapsedMilliseconds / 1000).toStringAsFixed(1);
    final headline = _submittedRank != null
        ? 'Hạng #$_submittedRank Đấu Trường ${widget.cefrTier} ($acc% · ${sec}s)'
        : 'Đấu Trường ${widget.cefrTier}: $_correct/${_questions.length} câu (${sec}s)';
    showVictoryCardSheet(
      context,
      data: VictoryCardData(
        badgeTitle: 'Đấu Trường Cuối Tuần · ${widget.cefrTier}',
        achievementHeadline: headline,
        learnerName: widget.learnerName,
        character: widget.character,
        customQuote: widget.character == LingoCharacter.rex
            ? '“$acc% trong ${sec}s à? Tốc độ này tạm chấp nhận được đấy.”'
            : '“Bạn hoàn thành $_correct/${_questions.length} câu cực kỳ bình tĩnh, tuyệt lắm!”',
        masteredWords: widget.masteredWords,
        streakDays: widget.streakDays,
        lifetimeRank: widget.lifetimeRank,
        profileThemeCode: widget.profileThemeCode,
        friendCode: widget.friendCode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_finished) {
      final acc = _questions.isEmpty
          ? 0
          : ((_correct / _questions.length) * 100).round();
      final sec = (_stopwatch.elapsedMilliseconds / 1000).toStringAsFixed(1);
      return Scaffold(
        appBar: AppBar(title: Text('Kết quả · Đấu Trường ${widget.cefrTier}')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.emoji_events_rounded,
                size: 72,
                color: LingoColors.streakAmber,
              ),
              const SizedBox(height: 16),
              Text(
                '$_correct / ${_questions.length} câu đúng ($acc%)',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _submittedRank != null
                    ? 'Thời gian: ${sec}s  •  Hạng tạm thời: #$_submittedRank (Bảng ${widget.cefrTier})'
                    : 'Thời gian: ${sec}s',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: _openVictoryCard,
                icon: const Icon(Icons.share_rounded),
                label: const Text('Lưu & Chia sẻ Thẻ Chiến Thắng'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Quay lại Đấu Trường'),
              ),
            ],
          ),
        ),
      );
    }

    if (_questions.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Chưa đủ từ vựng cho bảng thi này.')),
      );
    }

    final q = _questions[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text('Tốc Độ ${widget.cefrTier}  ${_index + 1}/${_questions.length}'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Chip(
                avatar: const Icon(Icons.timer_rounded, size: 16),
                label: Text(
                  '${_secondsLeft}s',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: _secondsLeft <= 20 ? Colors.red : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              value: (_index + 1) / _questions.length,
              borderRadius: BorderRadius.circular(999),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    if (q.type == _SprintQuestionType.listenMeaning) ...[
                      IconButton.filled(
                        iconSize: 34,
                        onPressed: () => _audio.speakWord(
                          q.item.word,
                          audioUrl: q.item.audioUrl,
                        ),
                        icon: const Icon(Icons.volume_up_rounded),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(
                      q.prompt,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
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
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _answer(opt),
                  child: Text(opt, style: const TextStyle(fontSize: 16)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
