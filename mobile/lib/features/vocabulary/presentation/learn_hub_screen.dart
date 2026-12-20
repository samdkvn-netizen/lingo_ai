import 'package:flutter/material.dart';

import '../../../core/app_config.dart';
import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../ai_call/data/ai_call_service.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/domain/gamification_config.dart';
import '../../gamification/domain/level_engine.dart';
import '../../gamification/domain/streak_snapshot.dart';
import '../../grammar_basics/data/grammar_decks.dart';
import '../../grammar_basics/presentation/grammar_deck_practice_screen.dart';
import '../../grammar_basics/presentation/to_be_practice_screen.dart';
import '../../journal/presentation/daily_journal_screen.dart';
import '../../phrasebook/presentation/survival_phrasebook_screen.dart';
import '../../profile/data/user_profile_repository.dart';
import '../../situations/presentation/mini_situations_screen.dart';
import '../data/vocab_repository.dart';
import '../domain/vocab_srs.dart';
import 'audio_commute_screen.dart';
import 'flashcard_screen.dart';
import 'quick_daily_session_screen.dart';
import 'topic_hub_screen.dart';
import 'vocabulary_list_screen.dart';

/// 3-Tier Learning Hub (Milestone 2C):
/// - Top compact 1-line status bar (`Lv · XP/120 | 🔥 Streak | 💎 Gems`)
/// - Tier 1: Quick 5-min Daily Session Hero + SRS due badge + Weak Words CTA
/// - Tier 2: 15-Topic Roadmap (filterable by `Tất cả | A1 | A2`, 2 stages × 10 words)
/// - Tier 3: 3 Expansion cards (Grammar, Mini Situations, 300-Word Library)
class LearnHubScreen extends StatefulWidget {
  final VocabRepository repository;
  final VocabAudioService? audioService;
  final SqliteUserProfileRepository? profileRepository;
  final GamificationEngine? gamificationEngine;
  final AiCallService? aiCallService;
  final LingoCharacter defaultCharacter;
  final VoidCallback? onProfileUpdated;

  const LearnHubScreen({
    super.key,
    required this.repository,
    this.audioService,
    this.profileRepository,
    this.gamificationEngine,
    this.aiCallService,
    this.defaultCharacter = LingoCharacter.milo,
    this.onProfileUpdated,
  });

  @override
  State<LearnHubScreen> createState() => _LearnHubScreenState();
}

class _LearnHubScreenState extends State<LearnHubScreen> {
  bool _loading = true;
  String _cefrFilter = 'ALL'; // ALL | A1 | A2

  List<VocabItem> _allWords = const [];
  Map<String, SrsState> _states = const {};
  List<VocabItem> _dueWords = const [];
  List<VocabItem> _weakWords = const [];
  int _dailyGoal = AppConfig.defaultDailyWordGoal;
  int _studiedTodayWords = 0;

  LevelInfo _levelInfo = LevelEngine.fromTotalXp(0);
  int _todayXp = 0;
  int _totalGems = 0;
  StreakSnapshot? _streak;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final words = await widget.repository.loadPack();
    final due = await widget.repository.dueForReview();
    final goal = await widget.repository.getDailyWordGoal();

    final states = <String, SrsState>{};
    final weak = <VocabItem>[];
    var studiedCount = 0;
    for (final w in words) {
      final s = await widget.repository.stateFor(w.id);
      states[w.id] = s;
      if (s.status != VocabStatus.new_) {
        studiedCount++;
        if (s.easeFactor < 2.3 || s.status == VocabStatus.reviewDue) {
          weak.add(w);
        }
      }
    }

    LevelInfo levelInfo = LevelEngine.fromTotalXp(0);
    int todayXp = 0;
    int totalGems = 0;
    StreakSnapshot? streak;
    final engine = widget.gamificationEngine;
    if (engine != null) {
      final totalXp = await engine.recomputeTotalXpFromLedger();
      levelInfo = LevelEngine.fromTotalXp(totalXp);
      totalGems = await engine.recomputeTotalGemsFromLedger();
      streak = await engine.getLocalStreakSnapshot();
      todayXp = streak.todayXp;
    }

    if (!mounted) return;
    setState(() {
      _allWords = words;
      _states = states;
      _dueWords = due;
      _weakWords = weak;
      _dailyGoal = goal;
      _studiedTodayWords = studiedCount.clamp(0, goal);
      _levelInfo = levelInfo;
      _todayXp = todayXp;
      _totalGems = totalGems;
      _streak = streak;
      _loading = false;
    });
  }

  static IconData _topicIcon(String topic) => switch (topic) {
        'greetings' => Icons.waving_hand_outlined,
        'family' => Icons.family_restroom_outlined,
        'numbers_time' => Icons.schedule_outlined,
        'daily_life' => Icons.wb_sunny_outlined,
        'food_drink' => Icons.restaurant_outlined,
        'home_living' => Icons.home_outlined,
        'shopping' => Icons.shopping_bag_outlined,
        'travel_transport' => Icons.directions_bus_outlined,
        'work_office' => Icons.work_outline,
        'health_body' => Icons.favorite_border,
        'weather_nature' => Icons.cloud_outlined,
        'hobbies_leisure' => Icons.sports_esports_outlined,
        'emotions_people' => Icons.mood_outlined,
        'technology_media' => Icons.devices_outlined,
        'social_communication' => Icons.forum_outlined,
        _ => Icons.menu_book_outlined,
      };

  List<_TopicGroup> _buildTopicGroups() {
    final byTopic = <String, List<VocabItem>>{};
    for (final w in _allWords) {
      if (_cefrFilter != 'ALL' && w.cefrLevel.toUpperCase() != _cefrFilter) {
        continue;
      }
      byTopic.putIfAbsent(w.topic, () => []).add(w);
    }

    final groups = <_TopicGroup>[];
    for (final entry in byTopic.entries) {
      final list = entry.value;
      final levels = list.map((e) => e.cefrLevel.toUpperCase()).toSet();
      final badge = levels.length > 1 ? 'A1–A2' : (levels.isNotEmpty ? levels.first : 'A1');
      final learned = list
          .where((w) => (_states[w.id]?.status ?? VocabStatus.new_) != VocabStatus.new_)
          .length;
      groups.add(
        _TopicGroup(
          topicKey: entry.key,
          titleVi: topicLabelVi(entry.key),
          cefrBadge: badge,
          words: list,
          learnedCount: learned,
        ),
      );
    }
    return groups;
  }

  Future<void> _openQuickDailySession() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuickDailySessionScreen(
          vocabRepository: widget.repository,
          audioService: widget.audioService,
          profileRepository: widget.profileRepository,
          aiCallService: widget.aiCallService,
          defaultCharacter: widget.defaultCharacter,
        ),
      ),
    );
    widget.onProfileUpdated?.call();
    await _refresh();
  }

  Future<void> _openWeakWordsReview() async {
    if (_weakWords.isEmpty) return;
    final batch = _weakWords.take(10).toList();
    final cards = [
      for (final w in batch)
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
            await widget.repository.saveState(
              SrsEngine.review(current: current, rating: rating),
            );
            await widget.gamificationEngine?.processEvent(
              LearningEvent(
                eventId: widget.gamificationEngine!.generateEventId(
                  GamificationActivityType.srsReview,
                  sourceId: item.id,
                ),
                activityType: GamificationActivityType.srsReview,
                sourceId: item.id,
              ),
            );
          },
          onFinish: () => Navigator.of(context).pop(),
        ),
      ),
    );
    widget.onProfileUpdated?.call();
    await _refresh();
  }

  void _openGrammarPicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            Text(
              'Luyện ngữ pháp cơ bản',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: const Text('Động từ To Be (28 bài)'),
              subtitle: const Text('am / is / are cho người mới A1'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                Navigator.of(ctx).pop();
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ToBePracticeScreen(
                      audioService: widget.audioService,
                    ),
                  ),
                );
                widget.onProfileUpdated?.call();
                await _refresh();
              },
            ),
            for (final deck in kExtraGrammarDecks)
              ListTile(
                leading: const Icon(Icons.auto_stories_outlined),
                title: Text(deck.title),
                subtitle: Text('${deck.lessons.length} câu thực hành'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => GrammarDeckPracticeScreen(
                        deck: deck,
                        audioService: widget.audioService,
                      ),
                    ),
                  );
                  widget.onProfileUpdated?.call();
                  await _refresh();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = _buildTopicGroups();
    final streakDays = _streak?.currentStreak ?? 0;
    final completedToday = _streak?.completedToday ?? false;
    final goalProgress = _dailyGoal <= 0 ? 0.0 : _studiedTodayWords / _dailyGoal;

    return Scaffold(
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
                  children: [
                    // ── Compact 1-Line Gamification Status Bar ──────────────
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: theme.cardTheme.color,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Lv.${_levelInfo.level}',
                              style: TextStyle(
                                color: theme.colorScheme.onPrimaryContainer,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$_todayXp/${GamificationConfig.dailyTotalXpCap} XP',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            Icons.local_fire_department_rounded,
                            size: 18,
                            color: completedToday
                                ? LingoColors.streakAmber
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '$streakDays ngày',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Icon(
                            Icons.diamond_rounded,
                            size: 17,
                            color: LingoColors.gemCyan,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '$_totalGems',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── Tier 1: Học hôm nay • 1 chạm Hero Card ─────────────
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LingoColors.defaultHeroGradient,
                        borderRadius: BorderRadius.circular(LingoSpacing.radiusHero),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'HỌC HÔM NAY • 1 CHẠM',
                                style: TextStyle(
                                  color: Color(0xFFC7D2FE),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                              LingoGlassPill(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '${_dueWords.length} từ SRS',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Phiên học nhanh 5 phút',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Mục tiêu ngày: $_studiedTodayWords/$_dailyGoal từ',
                                style: const TextStyle(
                                  color: Color(0xFFE0E7FF),
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${(goalProgress * 100).round()}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LingoAnimatedProgressBar(
                            progress: goalProgress,
                            fillColor: LingoColors.successDark,
                            trackColor: Colors.white.withValues(alpha: 0.22),
                            height: 8,
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              LingoPressable(
                                onTap: _openQuickDailySession,
                                child: FilledButton.icon(
                                  onPressed: _openQuickDailySession,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: LingoColors.indigoDeep,
                                    minimumSize: const Size(0, 48),
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Tiếp tục học ngay'),
                                ),
                              ),
                              if (_weakWords.isNotEmpty)
                                LingoPressable(
                                  onTap: _openWeakWordsReview,
                                  child: OutlinedButton.icon(
                                    onPressed: _openWeakWordsReview,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: BorderSide(
                                        color: Colors.white.withValues(alpha: 0.45),
                                      ),
                                      minimumSize: const Size(0, 48),
                                    ),
                                    icon: const Icon(Icons.error_outline_rounded, size: 18),
                                    label: Text('${_weakWords.length} từ hay sai'),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    // ── Tier 2: Lộ trình chủ đề (300 từ) ────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'LỘ TRÌNH CHỦ ĐỀ (${_allWords.length} TỪ)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'ALL', label: Text('Tất cả')),
                            ButtonSegment(value: 'A1', label: Text('A1')),
                            ButtonSegment(value: 'A2', label: Text('A2')),
                          ],
                          selected: {_cefrFilter},
                          showSelectedIcon: false,
                          style: const ButtonStyle(
                            visualDensity: VisualDensity.compact,
                          ),
                          onSelectionChanged: (s) {
                            LingoHaptics.selection();
                            setState(() => _cefrFilter = s.first);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (final group in groups) ...[
                      LingoPressable(
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TopicHubScreen(
                                topicKey: group.topicKey,
                                topicTitleVi: group.titleVi,
                                cefrBadge: group.cefrBadge,
                                words: group.words,
                                repository: widget.repository,
                                audioService: widget.audioService,
                                gamificationEngine: widget.gamificationEngine,
                                onProgressUpdated: widget.onProfileUpdated,
                              ),
                            ),
                          );
                          await _refresh();
                        },
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    _topicIcon(group.topicKey),
                                    color: theme.colorScheme.onPrimaryContainer,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              group.titleVi,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: theme.colorScheme
                                                  .surfaceContainerHigh,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              group.cefrBadge,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: LingoAnimatedProgressBar(
                                              progress: group.progress,
                                              fillColor: group.progress >= 1.0
                                                  ? LingoColors.successDark
                                                  : theme.colorScheme.primary,
                                              trackColor: theme.colorScheme
                                                  .surfaceContainerHigh,
                                              height: 6,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            '${(group.progress * 100).round()}%',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    const SizedBox(height: 14),
                    // ── Tier 3: Luyện tập mở rộng (3 thẻ gọn) ───────────────
                    Text(
                      'LUYỆN TẬP MỞ RỘNG',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ExpansionCard(
                      icon: Icons.school_outlined,
                      title: 'Ngữ pháp (28 bài To Be & mở rộng)',
                      subtitle: 'Củng cố cấu trúc câu cơ bản A1–A2',
                      onTap: _openGrammarPicker,
                    ),
                    const SizedBox(height: 10),
                    _ExpansionCard(
                      icon: Icons.forum_outlined,
                      title: 'Tình huống thực tế (Mini Situations)',
                      subtitle: 'Giao tiếp ngắn gọn theo ngữ cảnh đời sống',
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => MiniSituationsScreen(
                              vocabRepository: widget.repository,
                              audioService: widget.audioService,
                              profileRepository: widget.profileRepository,
                              aiCallService: widget.aiCallService,
                              defaultCharacter: widget.defaultCharacter,
                            ),
                          ),
                        );
                        await _refresh();
                      },
                    ),
                    const SizedBox(height: 10),
                    _ExpansionCard(
                      icon: Icons.menu_book_outlined,
                      title: 'Kho ${_allWords.length} từ vựng (Tra cứu & Ôn tập)',
                      subtitle: 'Bản đồ trí nhớ 3 màu, 15 chủ đề & nghe phát âm IPA',
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => VocabularyListScreen(
                              repository: widget.repository,
                              audioService: widget.audioService,
                              profileRepository: widget.profileRepository,
                              gamificationEngine: widget.gamificationEngine,
                              aiCallService: widget.aiCallService,
                              defaultCharacter: widget.defaultCharacter,
                              onProfileUpdated: widget.onProfileUpdated,
                            ),
                          ),
                        );
                        await _refresh();
                      },
                    ),
                    const SizedBox(height: 10),
                    _ExpansionCard(
                      icon: Icons.headphones_rounded,
                      title: 'Nghe thụ động khi rảnh tay (Audio Commute)',
                      subtitle: 'Tự đọc Anh → Việt → Ví dụ → nghỉ 2s nhẩm theo (0đ offline)',
                      onTap: () async {
                        final list = _dueWords.isNotEmpty ? _dueWords : _allWords;
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AudioCommuteScreen(
                              words: list,
                              audioService: widget.audioService,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    _ExpansionCard(
                      icon: Icons.record_voice_over_rounded,
                      title: 'Sổ tay 60 câu sinh tồn (Bấm-là-nói)',
                      subtitle: 'Gọi món, Hỏi đường, Sân bay, Công sở & Khẩn cấp',
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SurvivalPhrasebookScreen(
                              audioService: widget.audioService,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    _ExpansionCard(
                      icon: Icons.edit_note_rounded,
                      title: 'Nhật ký 1 câu tiếng Anh mỗi ngày',
                      subtitle:
                          'Viết 1 câu ngắn, ${widget.defaultCharacter.displayName} sửa tự nhiên ngay & lưu riêng trên máy',
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => DailyJournalScreen(
                              character: widget.defaultCharacter,
                              audioService: widget.audioService,
                              gamificationEngine: widget.gamificationEngine,
                              onCompleted: widget.onProfileUpdated,
                            ),
                          ),
                        );
                        await _refresh();
                      },
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _TopicGroup {
  final String topicKey;
  final String titleVi;
  final String cefrBadge;
  final List<VocabItem> words;
  final int learnedCount;

  const _TopicGroup({
    required this.topicKey,
    required this.titleVi,
    required this.cefrBadge,
    required this.words,
    required this.learnedCount,
  });

  double get progress => words.isEmpty ? 0.0 : learnedCount / words.length;
}

class _ExpansionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ExpansionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LingoPressable(
      onTap: onTap,
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: CircleAvatar(
            backgroundColor: theme.colorScheme.primaryContainer,
            foregroundColor: theme.colorScheme.onPrimaryContainer,
            child: Icon(icon),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      ),
    );
  }
}
