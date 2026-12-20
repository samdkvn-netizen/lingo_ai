import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/domain/gamification_config.dart';
import '../data/vocab_repository.dart';
import '../domain/study_session_mixer.dart';
import '../domain/vocab_srs.dart';
import 'flashcard_screen.dart';
import 'matching_pairs_screen.dart';
import 'quick_quiz_screen.dart';
import 'sentence_builder_screen.dart';
import 'topic_test_out_screen.dart';
import 'word_scramble_screen.dart';

/// Topic detail hub: splits a topic's 20 words into 2 stages of 10 words,
/// each offering all 4 interactive steps (Flashcard -> Matching ->
/// Scramble/Quiz -> Sentence Builder) backed by the single SRS & Gamification
/// engines.
class TopicHubScreen extends StatefulWidget {
  final String topicKey;
  final String topicTitleVi;
  final String cefrBadge;
  final List<VocabItem> words;
  final VocabRepository repository;
  final VocabAudioService? audioService;
  final GamificationEngine? gamificationEngine;
  final VoidCallback? onProgressUpdated;

  const TopicHubScreen({
    super.key,
    required this.topicKey,
    required this.topicTitleVi,
    required this.cefrBadge,
    required this.words,
    required this.repository,
    this.audioService,
    this.gamificationEngine,
    this.onProgressUpdated,
  });

  @override
  State<TopicHubScreen> createState() => _TopicHubScreenState();
}

class _TopicHubScreenState extends State<TopicHubScreen> {
  Map<String, SrsState> _states = const {};
  List<VocabItem> _learnedPool = const [];
  bool _dailyCapReached = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadStates();
  }

  Future<void> _loadStates() async {
    final map = <String, SrsState>{};
    for (final w in widget.words) {
      map[w.id] = await widget.repository.stateFor(w.id);
    }
    final learned = await widget.repository.recentlyLearnedWords(limit: 40);
    bool capReached = false;
    if (widget.gamificationEngine != null) {
      final snap = await widget.gamificationEngine!.getLocalStreakSnapshot();
      capReached = snap.todayXp >= GamificationConfig.dailyTotalXpCap;
    }
    if (!mounted) return;
    setState(() {
      _states = map;
      _learnedPool = learned;
      _dailyCapReached = capReached;
      _loading = false;
    });
  }

  Future<void> _openTestOut() async {
    final passed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TopicTestOutScreen(
          topicKey: widget.topicKey,
          topicTitleVi: widget.topicTitleVi,
          topicWords: widget.words,
          repository: widget.repository,
          audioService: widget.audioService,
          gamificationEngine: widget.gamificationEngine,
        ),
      ),
    );
    if (passed == true) {
      widget.onProgressUpdated?.call();
    }
    await _loadStates();
  }

  List<List<VocabItem>> get _stages {
    const stageSize = 10;
    final chunks = <List<VocabItem>>[];
    for (var i = 0; i < widget.words.length; i += stageSize) {
      final end = (i + stageSize).clamp(0, widget.words.length);
      chunks.add(widget.words.sublist(i, end));
    }
    return chunks;
  }

  Future<void> _recordEvent(GamificationActivityType type, String sourceId) async {
    final engine = widget.gamificationEngine;
    if (engine == null) return;
    await engine.processEvent(
      LearningEvent(
        eventId: engine.generateEventId(type, sourceId: sourceId),
        activityType: type,
        sourceId: sourceId,
      ),
    );
  }

  Future<void> _openFlashcards(List<VocabItem> stageWords, int stageIndex) async {
    final cards = [
      for (final w in stageWords)
        MapEntry(w, _states[w.id] ?? SrsState(vocabId: w.id, nextReviewAt: DateTime.now())),
    ];
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FlashcardScreen(
          cards: cards,
          audioService: widget.audioService,
          resultToRating: (r) => switch (r) {
            FlashcardResult.forgot => SrsRating.forgot,
            FlashcardResult.hard => SrsRating.hard,
            FlashcardResult.good => SrsRating.good,
          },
          onReviewed: (item, result) async {
            final current = _states[item.id] ??
                SrsState(vocabId: item.id, nextReviewAt: DateTime.now());
            final rating = switch (result) {
              FlashcardResult.forgot => SrsRating.forgot,
              FlashcardResult.hard => SrsRating.hard,
              FlashcardResult.good => SrsRating.good,
            };
            final next = SrsEngine.review(current: current, rating: rating);
            await widget.repository.saveState(next);
            await _recordEvent(GamificationActivityType.srsReview, item.id);
          },
          onFinish: () {
            _recordEvent(
              GamificationActivityType.lessonComplete,
              '${widget.topicKey}_s${stageIndex + 1}_fc',
            );
            Navigator.of(context).pop();
          },
        ),
      ),
    );
    widget.onProgressUpdated?.call();
    await _loadStates();
  }

  Future<void> _openMatching(List<VocabItem> stageWords, int stageIndex) async {
    final mixed = StudySessionMixer.buildMixedPool(
      newWords: stageWords,
      learnedWords: _learnedPool,
      targetCount: stageWords.length,
    );
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MatchingPairsScreen(
          words: mixed,
          audioService: widget.audioService,
          onAwardXp: (_) async {
            await _recordEvent(
              GamificationActivityType.matchingPairs,
              '${widget.topicKey}_s${stageIndex + 1}_match',
            );
          },
        ),
      ),
    );
    widget.onProgressUpdated?.call();
    await _loadStates();
  }

  Future<void> _openScramble(List<VocabItem> stageWords, int stageIndex) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WordScrambleScreen(
          words: stageWords,
          audioService: widget.audioService,
          onAwardXp: (_) async {
            await _recordEvent(
              GamificationActivityType.wordScramble,
              '${widget.topicKey}_s${stageIndex + 1}_scramble',
            );
          },
        ),
      ),
    );
    widget.onProgressUpdated?.call();
    await _loadStates();
  }

  Future<void> _openQuiz(List<VocabItem> stageWords, int stageIndex) async {
    final mixed = StudySessionMixer.buildMixedPool(
      newWords: stageWords,
      learnedWords: _learnedPool,
      targetCount: stageWords.length,
    );
    final knownLower = {for (final w in _learnedPool) w.word.toLowerCase()};
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuickQuizScreen(
          words: mixed,
          extraPool: widget.words,
          knownWordsLower: knownLower,
          enableEndless: true,
          dailyCapReached: _dailyCapReached,
          audioService: widget.audioService,
          onAnswered: (item, isCorrect) async {
            final current = _states[item.id] ??
                SrsState(vocabId: item.id, nextReviewAt: DateTime.now());
            final next = SrsEngine.review(
              current: current,
              rating: isCorrect ? SrsRating.good : SrsRating.forgot,
            );
            await widget.repository.saveState(next);
          },
          onFinish: () {
            _recordEvent(
              GamificationActivityType.lessonComplete,
              '${widget.topicKey}_s${stageIndex + 1}_quiz',
            );
            if (mounted) Navigator.of(context).pop();
          },
        ),
      ),
    );
    widget.onProgressUpdated?.call();
    await _loadStates();
  }

  Future<void> _openSentenceBuilder(List<VocabItem> stageWords, int stageIndex) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SentenceBuilderScreen(
          words: stageWords,
          audioService: widget.audioService,
          onAwardXp: (_) async {
            await _recordEvent(
              GamificationActivityType.sentenceBuilder,
              '${widget.topicKey}_s${stageIndex + 1}_sentence',
            );
          },
        ),
      ),
    );
    widget.onProgressUpdated?.call();
    await _loadStates();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stages = _stages;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.topicTitleVi),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              label: Text(
                widget.cefrBadge,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(LingoSpacing.lg),
              children: [
                Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: const CircleAvatar(
                      backgroundColor: Color(0x22F59E0B),
                      child: Icon(
                        Icons.bolt_rounded,
                        color: LingoColors.streakAmber,
                      ),
                    ),
                    title: const Text(
                      'Đã biết chủ đề này? Thi vượt 100%',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: const Text(
                      '9 câu hỗn hợp · 0 sai · Mở khóa ngay & +25 XP',
                    ),
                    trailing: FilledButton.tonal(
                      key: const ValueKey('topic_test_out_btn'),
                      onPressed: _openTestOut,
                      child: const Text('Thi vượt'),
                    ),
                  ),
                ),
                const SizedBox(height: LingoSpacing.lg),
                for (var idx = 0; idx < stages.length; idx++) ...[
                  Builder(builder: (context) {
                    final stageWords = stages[idx];
                    final learnedCount = stageWords
                        .where((w) =>
                            (_states[w.id]?.status ?? VocabStatus.new_) !=
                            VocabStatus.new_)
                        .length;
                    final progress = stageWords.isEmpty
                        ? 0.0
                        : learnedCount / stageWords.length;

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(LingoSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Chặng ${idx + 1} (${stageWords.length} từ)',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '$learnedCount/${stageWords.length} đã học',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            LingoAnimatedProgressBar(
                              progress: progress,
                              fillColor: LingoColors.successDark,
                              trackColor: theme.colorScheme.surfaceContainerHigh,
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _StepChip(
                                  icon: Icons.style_outlined,
                                  label: '1. Flashcard',
                                  onTap: () => _openFlashcards(stageWords, idx),
                                ),
                                _StepChip(
                                  icon: Icons.grid_view_rounded,
                                  label: '2. Ghép cặp (70/30)',
                                  onTap: () => _openMatching(stageWords, idx),
                                ),
                                _StepChip(
                                  icon: Icons.spellcheck_rounded,
                                  label: '3. Xếp chữ',
                                  onTap: () => _openScramble(stageWords, idx),
                                ),
                                _StepChip(
                                  icon: Icons.quiz_outlined,
                                  label: '3b. Quiz vô hạn',
                                  onTap: () => _openQuiz(stageWords, idx),
                                ),
                                _StepChip(
                                  icon: Icons.short_text_rounded,
                                  label: '4. Ghép câu',
                                  onTap: () =>
                                      _openSentenceBuilder(stageWords, idx),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  if (idx + 1 < stages.length)
                    const SizedBox(height: LingoSpacing.lg),
                ],
              ],
            ),
    );
  }
}

class _StepChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _StepChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return LingoPressable(
      onTap: onTap,
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
        ),
        icon: Icon(icon, size: 18),
        label: Text(label),
      ),
    );
  }
}
