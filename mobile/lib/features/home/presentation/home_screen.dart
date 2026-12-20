import 'package:flutter/material.dart';

import '../../../core/app_config.dart';
import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/character_voice_lines.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/home_widget_bridge.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../../ai_call/data/ai_call_service.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../ai_call/presentation/pre_call_lobby.dart';
import '../../gamification/data/gamification_database.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/data/reward_shop_service.dart';
import '../../gamification/domain/streak_snapshot.dart';
import '../../gamification/presentation/week_streak_strip.dart';
import '../../profile/data/user_profile_repository.dart';
import '../../vocabulary/data/vocab_repository.dart';
import '../../vocabulary/presentation/quick_daily_session_screen.dart';
import '../../vocabulary/presentation/vocabulary_list_screen.dart';

/// Time-of-day Vietnamese greeting helper (easy to unit test).
class HomeGreetingHelper {
  const HomeGreetingHelper._();

  static String greetingForHour(int hour, String displayName) {
    final prefix = switch (hour) {
      >= 5 && < 12 => 'Chào buổi sáng',
      >= 12 && < 18 => 'Chào buổi chiều',
      _ => 'Chào buổi tối',
    };
    final name = displayName.trim();
    return name.isEmpty ? '$prefix!' : '$prefix, $name!';
  }
}

class _HomeStats {
  final int dailyGoal;
  final int practicedCount;
  final int dueCount;

  const _HomeStats({
    required this.dailyGoal,
    required this.practicedCount,
    required this.dueCount,
  });

  double get progress =>
      dailyGoal <= 0 ? 0.0 : (practicedCount / dailyGoal).clamp(0.0, 1.0);
}

/// Modern Minimalist + Playful Home screen (MVP v1.0).
///
/// Features:
/// - Time-of-day Hero Card with real Milo/Rex avatar, CEFR + Streak badges,
///   and a prominent "Gọi AI luyện nói ngay" CTA.
/// - Today's circular study progress ring with quick "Học từ mới" & "Ôn SRS"
///   actions in the upper half of the screen.
class HomeScreen extends StatefulWidget {
  final VocabRepository vocabRepository;
  final VocabAudioService audioService;
  final AiCallService aiCallService;
  final SqliteUserProfileRepository? profileRepository;
  final GamificationEngine? gamificationEngine;
  final GamificationDatabase? gamificationDatabase;
  final BackendApiClient? backendApiClient;
  final UserProfile? profile;
  final VoidCallback? onProfileUpdated;

  /// Optional clock override for deterministic unit/widget tests.
  final DateTime Function()? nowProvider;

  const HomeScreen({
    super.key,
    required this.vocabRepository,
    required this.audioService,
    required this.aiCallService,
    this.profileRepository,
    this.gamificationEngine,
    this.gamificationDatabase,
    this.backendApiClient,
    this.profile,
    this.onProfileUpdated,
    this.nowProvider,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<_HomeStats> _statsFuture;
  QuotaStatus? _quotaStatus;
  StreakSnapshot? _streakSnapshot;
  int _gemBalance = 0;
  int _totalXp = 0;
  String? _equippedThemeId;
  String? _equippedFrameId;

  @override
  void initState() {
    super.initState();
    _statsFuture = _loadStats();
    _loadGamificationVisuals();
    if (widget.backendApiClient != null) {
      _loadQuota();
    }
  }

  Future<void> _loadGamificationVisuals() async {
    final engine = widget.gamificationEngine;
    if (engine == null) return;
    try {
      final streak = await engine.getLocalStreakSnapshot();
      final gems = await engine.recomputeTotalGemsFromLedger();
      final xp = await engine.recomputeTotalXpFromLedger();
      String? themeId;
      String? frameId;
      final db = widget.gamificationDatabase;
      if (db != null) {
        final shop = RewardShopService(database: db);
        final equipped = await shop.getEquippedItems();
        themeId = equipped[RewardCategory.profileTheme]?.itemId;
        frameId = equipped[RewardCategory.avatarFrame]?.itemId;
      }
      if (!mounted) return;
      setState(() {
        _streakSnapshot = streak;
        _gemBalance = gems;
        _totalXp = xp;
        _equippedThemeId = themeId;
        _equippedFrameId = frameId;
      });
      // Sync latest Streak, Today XP & Word of the Day to native Android Home Widget.
      final words = await widget.vocabRepository.recentlyLearnedWords(limit: 1);
      final w = words.isNotEmpty ? words.first : null;
      await HomeWidgetBridge.syncSnapshot(
        streakDays: streak.currentStreak,
        todayXp: streak.todayXp,
        characterCode:
            widget.profile?.selectedCharacterCode ?? 'bunny_gentle',
        wordEn: w?.word ?? 'morning',
        wordVi: w?.meaningVi ?? 'buổi sáng',
      );
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile?.dailyWordGoal != widget.profile?.dailyWordGoal ||
        oldWidget.profile?.xpTotal != widget.profile?.xpTotal) {
      setState(() {
        _statsFuture = _loadStats();
      });
    }
  }

  Future<_HomeStats> _loadStats() async {
    final goal = await widget.vocabRepository.getDailyWordGoal();
    final due = await widget.vocabRepository.dueForReview();
    final recent = await widget.vocabRepository.recentlyLearnedWords(
      limit: goal > 0 ? goal : AppConfig.defaultDailyWordGoal,
    );
    return _HomeStats(
      dailyGoal: goal,
      practicedCount: recent.length,
      dueCount: due.length,
    );
  }

  Future<void> _loadQuota() async {
    final api = widget.backendApiClient;
    if (api == null || !await api.hasAuthenticatedSession()) return;
    try {
      final status = await api.getQuotaStatus();
      if (!mounted) return;
      setState(() => _quotaStatus = status);
    } catch (_) {
      // Non-fatal on Home: offline fallback copy stays visible.
    }
  }

  void _refreshStats() {
    if (!mounted) return;
    setState(() {
      _statsFuture = _loadStats();
    });
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile ?? const UserProfile();
    final character = profile.selectedCharacterCode == 'fox_strict'
        ? LingoCharacter.rex
        : LingoCharacter.milo;
    final now = (widget.nowProvider ?? DateTime.now)();
    final greeting =
        HomeGreetingHelper.greetingForHour(now.hour, profile.displayName);

    final scheme = Theme.of(context).colorScheme;
    final heroTheme = LingoProfileThemeStyle.resolve(_equippedThemeId);
    final frameStyle = LingoAvatarFrameStyle.resolve(_equippedFrameId);
    final displayStreak = _streakSnapshot?.currentStreak ?? profile.streakCount;
    final completedToday = _streakSnapshot?.completedToday ?? false;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
      children: [
        // ── Hero Card (Profile Theme + Soft Radial Glow + Avatar Frame) ─────
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(LingoSpacing.radiusHero),
            gradient: heroTheme.gradient,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.16),
              width: 1.2,
            ),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          greeting,
                          key: const ValueKey('home_greeting_text'),
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            LingoGlassPill(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Text(
                                profile.cefrLevel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            LingoGlassPill(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: LingoStreakFlameBadge(
                                streakDays: displayStreak,
                                completedToday: completedToday,
                                compact: true,
                              ),
                            ),
                            LingoGlassPill(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Text(
                                '${_totalXp > 0 ? _totalXp : profile.xpTotal} XP',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            LingoGlassPill(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.diamond_rounded,
                                    size: 14,
                                    color: LingoColors.gemCyan,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$_gemBalance',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          heroTheme.glowColor.withValues(alpha: 0.42),
                          Colors.transparent,
                        ],
                      ),
                      border: frameStyle != null
                          ? Border.all(
                              color: frameStyle.borderColor,
                              width: frameStyle.borderWidth,
                            )
                          : null,
                    ),
                    child: Avatar2DWidget(
                      character: character,
                      emotion: AvatarEmotion.idle,
                      size: 92,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              LingoPressable(
                onTap: () async {
                  await showPreCallLobbySheet(
                    context: context,
                    vocabRepository: widget.vocabRepository,
                    audioService: widget.audioService,
                    aiCallService: widget.aiCallService,
                    profileRepository: widget.profileRepository,
                    gamificationEngine: widget.gamificationEngine,
                    backendApiClient: widget.backendApiClient,
                    initialCharacter: character,
                    onCallCompleted: () {
                      _refreshStats();
                      _loadGamificationVisuals();
                      if (widget.backendApiClient != null) _loadQuota();
                    },
                  );
                },
                child: FilledButton.icon(
                  key: const ValueKey('home_call_ai_cta'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: LingoColors.indigoDeep,
                    minimumSize: const Size(
                      double.infinity,
                      LingoSpacing.primaryCtaHeight,
                    ),
                  ),
                  onPressed: () async {
                    await showPreCallLobbySheet(
                      context: context,
                      vocabRepository: widget.vocabRepository,
                      audioService: widget.audioService,
                      aiCallService: widget.aiCallService,
                      profileRepository: widget.profileRepository,
                      gamificationEngine: widget.gamificationEngine,
                      backendApiClient: widget.backendApiClient,
                      initialCharacter: character,
                      onCallCompleted: () {
                        _refreshStats();
                        _loadGamificationVisuals();
                        if (widget.backendApiClient != null) _loadQuota();
                      },
                    );
                  },
                  icon: const Icon(Icons.video_call_rounded, size: 24),
                  label: const Text('Gọi AI luyện nói ngay'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _quotaStatus != null
                    ? _quotaStatus!.summaryVi
                    : 'Gói Free: 10 phút / 3 lượt gọi mỗi ngày · ${character.displayName} sẵn sàng!',
                style: const TextStyle(
                  color: Color(0xFFE0E7FF),
                  fontSize: 13.5,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        if (_streakSnapshot != null) ...[
          const SizedBox(height: 16),
          WeekStreakStrip(snapshot: _streakSnapshot!),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: Icon(
                character == LingoCharacter.rex
                    ? Icons.local_fire_department_rounded
                    : Icons.spa_outlined,
                color: character == LingoCharacter.rex
                    ? LingoColors.streakAmber
                    : LingoColors.successDark,
              ),
              title: Text(
                '${character.displayName} nhắn bạn:',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              subtitle: Text(
                CharacterVoiceLines.streakReminder(
                  character: character,
                  streakDays: displayStreak,
                  completedToday: completedToday,
                  rexLevel: RexRoastLevel.fromCode(profile.rexRoastLevel),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),

        // ── Today's Progress Ring + Quick Actions ───────────────────────────
        FutureBuilder<_HomeStats>(
          future: _statsFuture,
          builder: (context, snap) {
            final stats = snap.data ??
                _HomeStats(
                  dailyGoal: profile.dailyWordGoal,
                  practicedCount: 0,
                  dueCount: 0,
                );
            final displayCount =
                stats.practicedCount.clamp(0, stats.dailyGoal);
            final percent = (stats.progress * 100).round();

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          key: const ValueKey('home_progress_ring'),
                          width: 82,
                          height: 82,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 82,
                                height: 82,
                                child: CircularProgressIndicator(
                                  value: stats.progress,
                                  strokeWidth: 8,
                                  strokeCap: StrokeCap.round,
                                  backgroundColor:
                                      scheme.surfaceContainerHigh,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    scheme.primary,
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$displayCount/${stats.dailyGoal}',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '$percent%',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tiến độ học hôm nay',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Mục tiêu ${stats.dailyGoal} từ/ngày · '
                                '${stats.dueCount} từ đến hạn ôn SRS',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const ValueKey('home_quick_daily_cta'),
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.secondary,
                        foregroundColor: scheme.onSecondary,
                        minimumSize: const Size(double.infinity, 52),
                      ),
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => QuickDailySessionScreen(
                              vocabRepository: widget.vocabRepository,
                              audioService: widget.audioService,
                              aiCallService: widget.aiCallService,
                              profileRepository: widget.profileRepository,
                              defaultCharacter: character,
                              onSessionCompleted: (_) async {
                                widget.onProfileUpdated?.call();
                              },
                            ),
                          ),
                        );
                        _refreshStats();
                      },
                      icon: const Icon(Icons.bolt_rounded, size: 22),
                      label: const Text('Học nhanh 3 phút (+15 XP)'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => VocabularyListScreen(
                                    repository: widget.vocabRepository,
                                    audioService: widget.audioService,
                                    profileRepository: widget.profileRepository,
                                    gamificationEngine:
                                        widget.gamificationEngine,
                                    aiCallService: widget.aiCallService,
                                    defaultCharacter: character,
                                    onProfileUpdated: widget.onProfileUpdated,
                                  ),
                                ),
                              );
                              _refreshStats();
                            },
                            icon: const Icon(Icons.style_rounded, size: 20),
                            label: const Text('Học từ mới'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => VocabularyListScreen(
                                    repository: widget.vocabRepository,
                                    audioService: widget.audioService,
                                    profileRepository: widget.profileRepository,
                                    gamificationEngine:
                                        widget.gamificationEngine,
                                    aiCallService: widget.aiCallService,
                                    defaultCharacter: character,
                                    onProfileUpdated: widget.onProfileUpdated,
                                    initialDueOnly: true,
                                  ),
                                ),
                              );
                              _refreshStats();
                            },
                            icon: const Icon(Icons.replay_rounded, size: 20),
                            label: Text('Ôn SRS (${stats.dueCount})'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
