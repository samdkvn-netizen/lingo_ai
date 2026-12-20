import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/app_config.dart';
import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../ai_call/data/ai_call_service.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/domain/gamification_config.dart';
import '../../profile/data/user_profile_repository.dart';
import '../data/vocab_repository.dart';
import '../domain/vocab_srs.dart';
import 'flashcard_screen.dart';
import 'rapid_review_60s_screen.dart';
import 'vocabulary_detail_screen.dart';

/// Human-friendly Vietnamese labels for A1–A2 vocabulary topics.
const Map<String, String> kTopicLabelsVi = {
  'greetings': 'Chào hỏi',
  'family': 'Gia đình',
  'numbers_time': 'Thời gian',
  'daily_life': 'Sinh hoạt',
  'food_drink': 'Ăn uống',
  'home_living': 'Nhà cửa',
  'shopping': 'Mua sắm',
  'travel_transport': 'Di chuyển',
  'work_office': 'Công việc',
  'health_body': 'Sức khỏe',
  'weather_nature': 'Thời tiết',
  'hobbies_leisure': 'Sở thích',
  'emotions_people': 'Cảm xúc',
  'technology_media': 'Công nghệ',
  'social_communication': 'Giao tiếp',
};

String topicLabelVi(String topic) => kTopicLabelsVi[topic] ?? topic;

enum _NotebookFilter { all, learning, mastered }

/// Upgraded Pha 2 Review & Smart 15-Topic Accordion Vocabulary Screen:
/// 1. 3-color Memory Map bar (Mastered · Learning · Due/Weak across 300 words).
/// 2. Two clear zones:
///    - Zone A: 1-tap SRS Scheduled Review.
///    - Zone B: Free Unlimited Practice Room (By Topic · Weak · Audio-Only · 60s).
/// 3. Collapsible 15-Topic Accordion Notebook with per-topic mastery % bars.
class VocabularyListScreen extends StatefulWidget {
  final VocabRepository repository;
  final VocabAudioService? audioService;
  final SqliteUserProfileRepository? profileRepository;
  final GamificationEngine? gamificationEngine;
  final AiCallService? aiCallService;
  final LingoCharacter defaultCharacter;
  final VoidCallback? onProfileUpdated;
  final bool initialDueOnly;

  const VocabularyListScreen({
    super.key,
    required this.repository,
    this.audioService,
    this.profileRepository,
    this.gamificationEngine,
    this.aiCallService,
    this.defaultCharacter = LingoCharacter.milo,
    this.onProfileUpdated,
    this.initialDueOnly = false,
  });

  @override
  State<VocabularyListScreen> createState() => _VocabularyListScreenState();
}

class _VocabularyListScreenState extends State<VocabularyListScreen> {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  List<VocabItem>? _allWords;
  List<VocabItem> _dueWords = const [];
  List<VocabItem> _weakWords = const [];
  Map<String, SrsState> _states = const {};

  String _query = '';
  Timer? _searchDebounce;
  _NotebookFilter _filter = _NotebookFilter.all;
  String? _expandedTopic;
  String? _expandedWordId;
  int _dailyGoal = AppConfig.defaultDailyWordGoal;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    if (widget.initialDueOnly) {
      _filter = _NotebookFilter.learning;
    }
    _loadData();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  Future<void> _loadData() async {
    await widget.repository.ensureSeeded();
    final results = await Future.wait([
      widget.repository.loadPack(),
      widget.repository.dueForReview(),
      widget.repository.getDailyWordGoal(),
    ]);
    final all = results[0] as List<VocabItem>;
    final due = results[1] as List<VocabItem>;
    final goal = results[2] as int;

    final stateMap = <String, SrsState>{};
    final weak = <VocabItem>[];
    for (final w in all) {
      final s = await widget.repository.stateFor(w.id);
      stateMap[w.id] = s;
      if (s.status == VocabStatus.learning &&
          (s.easeFactor <= 2.35 || s.repetitions == 0)) {
        weak.add(w);
      }
    }

    if (!mounted) return;
    setState(() {
      _allWords = all;
      _dueWords = due;
      _weakWords = weak;
      _states = stateMap;
      _dailyGoal = goal;
    });
  }

  List<VocabItem> get _todayReviewQueue {
    final seen = <String>{};
    final merged = <VocabItem>[];
    for (final w in [..._dueWords, ..._weakWords]) {
      if (seen.add(w.id)) merged.add(w);
    }
    return merged;
  }

  List<VocabItem> get _filteredWords {
    final all = _allWords ?? const <VocabItem>[];
    final q = _query.trim().toLowerCase();
    return all.where((w) {
      final state = _states[w.id];
      final status = state?.status ?? VocabStatus.new_;
      if (_filter == _NotebookFilter.learning &&
          status != VocabStatus.learning &&
          status != VocabStatus.reviewDue) {
        return false;
      }
      if (_filter == _NotebookFilter.mastered &&
          status != VocabStatus.mastered) {
        return false;
      }
      if (q.isNotEmpty &&
          !w.word.toLowerCase().contains(q) &&
          !w.meaningVi.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }

  Map<String, List<VocabItem>> _groupByTopic(List<VocabItem> words) {
    final map = <String, List<VocabItem>>{};
    for (final w in words) {
      map.putIfAbsent(w.topic, () => <VocabItem>[]).add(w);
    }
    return map;
  }

  Future<void> _applyReview(VocabItem item, FlashcardResult r) async {
    final current = await widget.repository.stateFor(item.id);
    final rating = switch (r) {
      FlashcardResult.forgot => SrsRating.forgot,
      FlashcardResult.hard => SrsRating.hard,
      FlashcardResult.good => SrsRating.good,
    };
    await widget.repository
        .saveState(SrsEngine.review(current: current, rating: rating));
    final engine = widget.gamificationEngine;
    if (engine != null) {
      await engine.processEvent(LearningEvent(
        eventId: engine.generateEventId(
          GamificationActivityType.srsReview,
          sourceId: item.id,
        ),
        activityType: GamificationActivityType.srsReview,
        sourceId: item.id,
      ));
      widget.onProfileUpdated?.call();
    }
  }

  Future<void> _openFlashcards(
    List<VocabItem> words, {
    bool audioOnlyFront = false,
  }) async {
    if (words.isEmpty) return;
    final limit = math.max(_dailyGoal, 10);
    final sessionWords = words.take(limit).toList();
    final cards = <MapEntry<VocabItem, SrsState>>[];
    for (final w in sessionWords) {
      final state = _states[w.id] ?? await widget.repository.stateFor(w.id);
      cards.add(MapEntry(w, state));
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => FlashcardScreen(
        cards: cards,
        audioService: _audio,
        audioOnlyFront: audioOnlyFront,
        resultToRating: (r) => switch (r) {
          FlashcardResult.forgot => SrsRating.forgot,
          FlashcardResult.hard => SrsRating.hard,
          FlashcardResult.good => SrsRating.good,
        },
        onReviewed: (item, r) => _applyReview(item, r),
        onFinish: () => Navigator.of(context).pop(),
      ),
    ));
    await _loadData();
  }

  Future<void> _openRapid60s() async {
    final all = _allWords ?? const <VocabItem>[];
    final pool = _todayReviewQueue.length >= 6 ? _todayReviewQueue : all;
    if (pool.isEmpty) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RapidReview60sScreen(
        words: pool,
        audioService: _audio,
        onAnswered: (item, isCorrect) {
          _applyReview(
            item,
            isCorrect ? FlashcardResult.good : FlashcardResult.forgot,
          );
        },
      ),
    ));
    await _loadData();
  }

  Future<void> _pickTopicForFreePractice(List<VocabItem> allWords) async {
    final grouped = _groupByTopic(allWords);
    final topics = grouped.keys.toList();
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Chọn chủ đề luyện tự do (vô hạn)',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 10),
            for (final topic in topics)
              ListTile(
                title: Text(topicLabelVi(topic)),
                trailing: Text('${grouped[topic]!.length} từ'),
                onTap: () => Navigator.of(ctx).pop(topic),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && grouped[chosen] != null) {
      final list = List<VocabItem>.of(grouped[chosen]!)..shuffle();
      await _openFlashcards(list);
    }
  }

  Future<void> _playAudio(Future<AudioPlaybackResult> Function() action) async {
    LingoHaptics.selection();
    final result = await action();
    if (!result.ok && mounted && result.errorMessageVi != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(result.errorMessageVi!)));
    }
  }

  int _memoryBars(SrsState? state) {
    if (state == null || state.status == VocabStatus.new_) return 0;
    if (state.status == VocabStatus.mastered) return 3;
    if (state.repetitions >= 2 || state.intervalDays >= 3) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final allWords = _allWords;
    if (allWords == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final todayQueue = _todayReviewQueue;
    final filtered = _filteredWords;
    final grouped = _groupByTopic(filtered);
    final topicKeys = grouped.keys.toList();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    // 3-color Memory Map metrics across all 300 words
    final masteredCount = allWords
        .where((w) => _states[w.id]?.status == VocabStatus.mastered)
        .length;
    final dueOrWeakCount = todayQueue.length;
    final learningCount = allWords
        .where((w) {
          final st = _states[w.id]?.status;
          return st == VocabStatus.learning || st == VocabStatus.reviewDue;
        })
        .length;

    return Scaffold(
      appBar: AppBar(title: const Text('Ôn tập & Bản đồ từ vựng')),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // KHỐI 1 — THANH BẢN ĐỒ TRÍ NHỚ 3 MÀU
                  _MemoryMapBar(
                    total: allWords.length,
                    mastered: masteredCount,
                    learning: learningCount,
                    dueOrWeak: dueOrWeakCount,
                  ),
                  const SizedBox(height: 14),

                  // KHỐI 2A — ÔN THEO LỊCH SRS (1 CHẠM)
                  _TodayReviewHeroCard(
                    dueCount: todayQueue.length,
                    isDark: isDark,
                    onStartReview: () => _openFlashcards(
                      todayQueue.isNotEmpty ? todayQueue : allWords,
                    ),
                    onFreePractice: () {
                      final shuffled = List<VocabItem>.of(allWords)..shuffle();
                      _openFlashcards(shuffled);
                    },
                  ),
                  const SizedBox(height: 14),

                  // KHỐI 2B — PHÒNG LUYỆN TỰ DO (ÔN VÔ HẠN)
                  Text(
                    'Phòng Luyện Tự Do (Ôn vô hạn)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.35,
                    children: [
                      _QuickModeChip(
                        icon: Icons.category_rounded,
                        label: 'Theo 15 chủ đề',
                        badge: 'Tự chọn',
                        accentColor: LingoColors.indigoBright,
                        onTap: () => _pickTopicForFreePractice(allWords),
                      ),
                      _QuickModeChip(
                        icon: Icons.error_outline_rounded,
                        label: 'Từ hay sai',
                        badge: '${_weakWords.length} từ',
                        accentColor: LingoColors.streakAmber,
                        onTap: () {
                          if (_weakWords.isEmpty) {
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Tuyệt vời! Bạn chưa có từ hay sai nào.',
                                  ),
                                ),
                              );
                            return;
                          }
                          _openFlashcards(_weakWords);
                        },
                      ),
                      _QuickModeChip(
                        icon: Icons.headphones_rounded,
                        label: 'Luyện tai',
                        badge: 'Audio',
                        accentColor: LingoColors.freezeIce,
                        onTap: () => _openFlashcards(
                          todayQueue.isNotEmpty ? todayQueue : allWords,
                          audioOnlyFront: true,
                        ),
                      ),
                      _QuickModeChip(
                        icon: Icons.timer_rounded,
                        label: 'Ôn 60 giây',
                        badge: 'Tốc độ',
                        accentColor: LingoColors.successDark,
                        onTap: _openRapid60s,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // KHỐI 3 — SỔ TỪ 15 CHỦ ĐỀ (ACCORDION THU GỌN)
                  Text(
                    'Sổ từ theo 15 Chủ đề (${filtered.length}/${allWords.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'Tìm nhanh từ tiếng Anh hoặc nghĩa tiếng Việt…',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: colors.surfaceContainerHighest
                          .withValues(alpha: isDark ? 0.35 : 0.45),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    onChanged: (v) {
                      _searchDebounce?.cancel();
                      _searchDebounce = Timer(
                        const Duration(milliseconds: 200),
                        () {
                          if (!mounted) return;
                          setState(() => _query = v);
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Tất cả'),
                        selected: _filter == _NotebookFilter.all,
                        onSelected: (_) =>
                            setState(() => _filter = _NotebookFilter.all),
                      ),
                      ChoiceChip(
                        label: const Text('Đang học'),
                        selected: _filter == _NotebookFilter.learning,
                        onSelected: (_) =>
                            setState(() => _filter = _NotebookFilter.learning),
                      ),
                      ChoiceChip(
                        label: const Text('Đã thuộc'),
                        selected: _filter == _NotebookFilter.mastered,
                        onSelected: (_) =>
                            setState(() => _filter = _NotebookFilter.mastered),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (filtered.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Không có từ nào phù hợp bộ lọc hiện tại.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            )
          else if (_query.trim().isNotEmpty)
            // Direct search results for instant lookup
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              sliver: SliverList.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) => _buildVocabRow(filtered[index]),
              ),
            )
          else
            // 15-Topic Collapsible Accordion
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              sliver: SliverList.separated(
                itemCount: topicKeys.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final topic = topicKeys[index];
                  final topicWords = grouped[topic]!;
                  final topicMastered = topicWords
                      .where(
                        (w) => _states[w.id]?.status == VocabStatus.mastered,
                      )
                      .length;
                  final pct = topicWords.isEmpty
                      ? 0.0
                      : topicMastered / topicWords.length;
                  final isTopicExpanded = _expandedTopic == topic;

                  return Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isTopicExpanded
                            ? LingoColors.indigoBright.withValues(alpha: 0.45)
                            : colors.outlineVariant,
                      ),
                    ),
                    child: Column(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            LingoHaptics.selection();
                            setState(() {
                              _expandedTopic = isTopicExpanded ? null : topic;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              topicLabelVi(topic),
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '$topicMastered/${topicWords.length} thuộc',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        child: LinearProgressIndicator(
                                          value: pct,
                                          minHeight: 6,
                                          backgroundColor:
                                              colors.surfaceContainerHighest,
                                          color: pct >= 1.0
                                              ? LingoColors.successDark
                                              : LingoColors.indigoBright,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () => _openFlashcards(topicWords),
                                  child: const Text('Ôn'),
                                ),
                                Icon(
                                  isTopicExpanded
                                      ? Icons.keyboard_arrow_up_rounded
                                      : Icons.keyboard_arrow_down_rounded,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (isTopicExpanded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                            child: Column(
                              children: [
                                for (final w in topicWords) ...[
                                  const SizedBox(height: 6),
                                  _buildVocabRow(w),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVocabRow(VocabItem w) {
    final state = _states[w.id];
    final isExpanded = _expandedWordId == w.id;
    return _SmartVocabRow(
      item: w,
      memoryBars: _memoryBars(state),
      isExpanded: isExpanded,
      onToggleExpand: () {
        LingoHaptics.selection();
        setState(() {
          _expandedWordId = isExpanded ? null : w.id;
        });
      },
      onPlayNormal: () => _playAudio(
        () => _audio.speakWord(w.word, audioUrl: w.audioUrl),
      ),
      onPlaySlow: () => _playAudio(
        () => _audio.speakSlow(w.word, audioUrl: w.audioUrl),
      ),
      onOpenDetail: () async {
        final s = state ?? await widget.repository.stateFor(w.id);
        if (!mounted) return;
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => VocabularyDetailScreen(
            item: w,
            state: s,
            audioService: _audio,
          ),
        ));
      },
    );
  }
}

class _MemoryMapBar extends StatelessWidget {
  final int total;
  final int mastered;
  final int learning;
  final int dueOrWeak;

  const _MemoryMapBar({
    required this.total,
    required this.mastered,
    required this.learning,
    required this.dueOrWeak,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final safeTotal = total <= 0 ? 1 : total;
    final masteredFlex = (mastered * 1000 ~/ safeTotal).clamp(0, 1000);
    final learningFlex =
        ((learning - dueOrWeak).clamp(0, safeTotal) * 1000 ~/ safeTotal)
            .clamp(0, 1000);
    final dueFlex = (dueOrWeak * 1000 ~/ safeTotal).clamp(0, 1000);
    final remainFlex =
        (1000 - masteredFlex - learningFlex - dueFlex).clamp(0, 1000);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Bản đồ trí nhớ ($total từ)',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '${((mastered / safeTotal) * 100).round()}% thành thạo',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: LingoColors.successDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  if (masteredFlex > 0)
                    Expanded(
                      flex: masteredFlex,
                      child: Container(color: LingoColors.successDark),
                    ),
                  if (learningFlex > 0)
                    Expanded(
                      flex: learningFlex,
                      child: Container(color: LingoColors.indigoBright),
                    ),
                  if (dueFlex > 0)
                    Expanded(
                      flex: dueFlex,
                      child: Container(color: LingoColors.streakAmber),
                    ),
                  if (remainFlex > 0)
                    Expanded(
                      flex: remainFlex,
                      child: Container(color: colors.surfaceContainerHighest),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _MapLegend(
                color: LingoColors.successDark,
                label: 'Thành thạo: $mastered',
              ),
              _MapLegend(
                color: LingoColors.indigoBright,
                label: 'Đang học: $learning',
              ),
              _MapLegend(
                color: LingoColors.streakAmber,
                label: 'Cần ôn: $dueOrWeak',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MapLegend extends StatelessWidget {
  final Color color;
  final String label;

  const _MapLegend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _TodayReviewHeroCard extends StatelessWidget {
  final int dueCount;
  final bool isDark;
  final VoidCallback onStartReview;
  final VoidCallback onFreePractice;

  const _TodayReviewHeroCard({
    required this.dueCount,
    required this.isDark,
    required this.onStartReview,
    required this.onFreePractice,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isClear = dueCount == 0;
    final estMinutes = math.max(1, (dueCount / 4).ceil());

    if (isClear) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: LingoColors.successDark.withValues(alpha: isDark ? 0.16 : 0.10),
          border: Border.all(
            color: LingoColors.successDark.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.verified_rounded,
                  color: LingoColors.successDark,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Trí nhớ hôm nay đã đầy',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: LingoColors.successDark,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Bạn đã xong toàn bộ lịch SRS hôm nay. Có thể luyện thêm vô hạn ở bên dưới.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 46),
                side: const BorderSide(color: LingoColors.successDark),
                foregroundColor: LingoColors.successDark,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: onFreePractice,
              icon: const Icon(Icons.all_inclusive_rounded),
              label: const Text('Ôn thêm tự do'),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [LingoColors.indigoDeep, LingoColors.indigoBright],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ÔN THEO LỊCH SRS · 1 CHẠM',
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.white70,
              letterSpacing: 1.0,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$dueCount từ cần ôn • ~$estMinutes phút',
            style: theme.textTheme.titleLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: LingoColors.indigoDeep,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: onStartReview,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text(
                'Bắt đầu ôn ngay',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickModeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String badge;
  final Color accentColor;
  final VoidCallback onTap;

  const _QuickModeChip({
    required this.icon,
    required this.label,
    required this.badge,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LingoPressable(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: '$label, $badge',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Icon(icon, size: 22, color: accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      badge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accentColor,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmartVocabRow extends StatelessWidget {
  final VocabItem item;
  final int memoryBars;
  final bool isExpanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onPlayNormal;
  final VoidCallback onPlaySlow;
  final VoidCallback onOpenDetail;

  const _SmartVocabRow({
    required this.item,
    required this.memoryBars,
    required this.isExpanded,
    required this.onToggleExpand,
    required this.onPlayNormal,
    required this.onPlaySlow,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final barColor = memoryBars >= 3
        ? LingoColors.successDark
        : memoryBars == 2
            ? LingoColors.indigoBright
            : LingoColors.streakAmber;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isExpanded
              ? LingoColors.indigoBright.withValues(alpha: 0.45)
              : colors.outlineVariant,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onToggleExpand,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                item.word,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(3, (i) {
                                final filled = i < memoryBars;
                                return Container(
                                  width: 10,
                                  height: 4,
                                  margin: const EdgeInsets.only(right: 3),
                                  decoration: BoxDecoration(
                                    color: filled
                                        ? barColor
                                        : colors.outlineVariant,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.meaningVi,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          maxLines: isExpanded ? 3 : 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Nghe phát âm ${item.word}',
                    icon: const Icon(Icons.volume_up_rounded),
                    color: LingoColors.indigoBright,
                    onPressed: onPlayNormal,
                  ),
                ],
              ),
              if (isExpanded) ...[
                const Divider(height: 14),
                Text(
                  item.phoneticIpa,
                  style: LingoTypography.ipaStyle(
                    context,
                    fontSize: 13.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.exampleSentence,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  item.exampleTranslationVi,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                      ),
                      onPressed: onPlaySlow,
                      icon: const Icon(Icons.slow_motion_video, size: 17),
                      label: const Text('Nghe chậm'),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 38),
                      ),
                      onPressed: onOpenDetail,
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('Chi tiết'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
