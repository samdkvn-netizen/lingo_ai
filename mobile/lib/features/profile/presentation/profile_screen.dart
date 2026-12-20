import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/app_config.dart';
import '../../../core/character_voice_lines.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../gamification/data/gamification_database.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/data/gamification_sync_service.dart';
import '../../gamification/data/reward_shop_service.dart';
import '../../gamification/domain/achievement_engine.dart';
import '../../gamification/domain/level_engine.dart';
import '../../gamification/domain/lifetime_rank.dart';
import '../../gamification/presentation/reward_shop_inventory_screen.dart';
import '../../gamification/presentation/victory_card_sheet.dart';
import '../../journal/data/local_journal_repository.dart';
import '../../vocabulary/data/vocab_repository.dart';
import '../../vocabulary/domain/vocab_srs.dart';
import '../data/reminder_notification_service.dart';
import '../data/user_profile_repository.dart';
import 'premium_preview_screen.dart';

/// Profile & Privacy tab — Hero Member Card ("Danh thiếp học viên"),
/// 3-stat Lifetime Strip, Free vs Premium Preview, and 3 Grouped Cards
/// (Cá nhân hóa & Kho đồ · Thói quen học tập · Dữ liệu & Tài khoản).
class ProfileScreen extends StatefulWidget {
  final UserProfile profile;
  final SqliteUserProfileRepository profileRepository;
  final VoidCallback onProfileChanged;

  final BackendApiClient? backendApiClient;
  final GamificationEngine? gamificationEngine;
  final GamificationDatabase? gamificationDatabase;
  final VocabRepository? vocabRepository;

  const ProfileScreen({
    super.key,
    required this.profile,
    required this.profileRepository,
    required this.onProfileChanged,
    this.backendApiClient,
    this.gamificationEngine,
    this.gamificationDatabase,
    this.vocabRepository,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _reminderService = ReminderNotificationService();

  late TextEditingController _name;
  late String _cefr;
  late int _dailyGoal;
  late String _characterCode;
  late String _themeMode;
  late String _fontScale;
  late bool _hapticsEnabled;
  late bool _reminderEnabled;
  late String _reminderTime;
  late bool _defaultTtsSlow;
  late int _reportRetentionDays;
  late List<String> _pinnedIds;
  late bool _premiumInterestRecorded;
  late String _rexRoastLevel;
  late bool _miniBossEnabled;

  bool _busy = false;
  bool _syncing = false;
  bool _leaderboardOptIn = true;
  QuotaStatus? _remoteQuota;
  bool _loadingQuota = false;
  String? _quotaErrorVi;

  // Live Gamification & Lifetime stats
  int _gemBalance = 0;
  LevelInfo _levelInfo = LevelEngine.fromTotalXp(0);
  LifetimeRankInfo _lifetimeRank = LifetimeRankEngine.compute(0);
  int _longestStreak = 0;
  int _masteredCount = 0;
  int _pendingSyncCount = 0;
  String? _equippedThemeId;
  String? _equippedFrameId;
  List<UserAchievementRecord> _achievements = const [];

  @override
  void initState() {
    super.initState();
    _syncFromWidgetProfile(widget.profile, initController: true);
    _loadLiveStats();
    if (widget.backendApiClient != null) {
      _loadRemoteQuota();
    }
  }

  void _syncFromWidgetProfile(UserProfile p, {bool initController = false}) {
    if (initController) {
      _name = TextEditingController(text: p.displayName);
    } else if (_name.text != p.displayName) {
      _name.text = p.displayName;
    }
    _cefr = p.cefrLevel;
    _dailyGoal = p.dailyWordGoal;
    _characterCode = p.selectedCharacterCode;
    _themeMode = p.themeMode;
    _fontScale = p.fontScale;
    _hapticsEnabled = p.hapticsEnabled;
    _reminderEnabled = p.reminderEnabled;
    _reminderTime = p.reminderTime;
    _defaultTtsSlow = p.defaultTtsSlow;
    _reportRetentionDays = p.reportRetentionDays;
    _pinnedIds = List<String>.of(p.pinnedAchievements.take(3));
    _premiumInterestRecorded = p.premiumInterestRecorded;
    _rexRoastLevel = p.rexRoastLevel;
    _miniBossEnabled = p.miniBossEnabled;
  }

  Future<void> _loadLiveStats() async {
    final engine = widget.gamificationEngine;
    final db = widget.gamificationDatabase;
    final vocabRepo = widget.vocabRepository;

    int gems = _gemBalance;
    LevelInfo levelInfo = _levelInfo;
    LifetimeRankInfo lifetimeRank = _lifetimeRank;
    int longestStreak = widget.profile.streakCount;
    int pendingSync = 0;
    String? themeId;
    String? frameId;
    List<UserAchievementRecord> achievements = const [];
    int mastered = 0;

    if (engine != null) {
      try {
        gems = await engine.recomputeTotalGemsFromLedger();
        final xp = await engine.recomputeTotalXpFromLedger();
        levelInfo = LevelEngine.fromTotalXp(xp);
        final streak = await engine.getLocalStreakSnapshot();
        final completedDays = await engine.getTotalCompletedStudyDays();
        lifetimeRank = LifetimeRankEngine.compute(completedDays);
        longestStreak = streak.longestStreak > widget.profile.streakCount
            ? streak.longestStreak
            : widget.profile.streakCount;
        achievements = await engine.listUserAchievements();
        pendingSync = (await engine.listPendingSyncEvents()).length;
      } catch (_) {}
    }

    if (db != null) {
      try {
        final shop = RewardShopService(database: db);
        final eq = await shop.getEquippedItems();
        themeId = eq[RewardCategory.profileTheme]?.itemId;
        frameId = eq[RewardCategory.avatarFrame]?.itemId;
      } catch (_) {}
    }

    if (vocabRepo != null) {
      try {
        final pack = await vocabRepo.loadPack();
        for (final w in pack) {
          final st = await vocabRepo.stateFor(w.id);
          if (st.status == VocabStatus.mastered) mastered++;
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _gemBalance = gems;
      _levelInfo = levelInfo;
      _lifetimeRank = lifetimeRank;
      _longestStreak = longestStreak;
      _masteredCount = mastered;
      _pendingSyncCount = pendingSync;
      _equippedThemeId = themeId;
      _equippedFrameId = frameId;
      _achievements = achievements;
    });
  }

  Future<void> _loadRemoteQuota() async {
    final client = widget.backendApiClient;
    if (client == null || !await client.hasAuthenticatedSession()) return;
    setState(() {
      _loadingQuota = true;
      _quotaErrorVi = null;
    });
    try {
      final status = await client.getQuotaStatus();
      if (!mounted) return;
      setState(() {
        _remoteQuota = status;
        _loadingQuota = false;
      });
    } on NetworkException catch (e) {
      if (!mounted) return;
      setState(() {
        _quotaErrorVi = e.messageVi;
        _loadingQuota = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _quotaErrorVi = 'Không thể tải hạn mức gọi AI từ máy chủ. '
            'Bạn vẫn có thể học từ vựng offline bình thường nhé!';
        _loadingQuota = false;
      });
    }
  }

  @override
  void didUpdateWidget(covariant ProfileScreen old) {
    super.didUpdateWidget(old);
    if (old.profile != widget.profile) {
      _syncFromWidgetProfile(widget.profile);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await widget.profileRepository.writeValues({
        'display_name': _name.text.trim(),
        'cefr_level': _cefr,
        'daily_word_goal': _dailyGoal.toString(),
        'selected_character_code': _characterCode,
        'theme_mode': _themeMode,
        'font_scale': _fontScale,
        'haptics_enabled': _hapticsEnabled ? '1' : '0',
        'default_tts_slow': _defaultTtsSlow ? '1' : '0',
        'report_retention_days': _reportRetentionDays.toString(),
      });
      widget.onProfileChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Đã lưu hồ sơ của bạn.')));
    }
  }

  Future<void> _syncNow() async {
    final engine = widget.gamificationEngine;
    final api = widget.backendApiClient;
    if (engine == null || api == null) {
      _showSnack('Chế độ offline — dữ liệu của bạn đã được lưu an toàn trên máy.');
      return;
    }
    setState(() => _syncing = true);
    LingoHaptics.light();
    try {
      final res = await GamificationSyncService(engine: engine, apiClient: api)
          .flushOfflineQueue();
      await _loadLiveStats();
      if (res == null) {
        _showSnack('Chưa có kết nối mạng. Hoạt động offline vẫn được giữ nguyên.');
      } else {
        _showSnack(
          res.syncedCount > 0
              ? 'Đã đồng bộ ${res.syncedCount} hoạt động lên máy chủ!'
              : 'Dữ liệu của bạn đã ở trạng thái mới nhất.',
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _pickPinnedAchievements() async {
    final unlockedIds = _achievements
        .where((a) => a.status == AchievementStatus.unlocked)
        .map((a) => a.achievementId)
        .toSet();
    final unlockedDefs = kAchievementDefinitions
        .where((d) => unlockedIds.contains(d.id))
        .toList();

    if (unlockedDefs.isEmpty) {
      _showSnack('Hãy mở khóa ít nhất 1 danh hiệu ở Tab Tiến độ để ghim lên thẻ hồ sơ!');
      return;
    }

    final selected = Set<String>.of(_pinnedIds);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Chọn tối đa 3 huy hiệu ghim'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final def in unlockedDefs)
                  CheckboxListTile(
                    value: selected.contains(def.id),
                    title: Text(def.titleVi),
                    subtitle: Text(def.descriptionVi),
                    onChanged: (checked) {
                      setDialogState(() {
                        if (checked == true) {
                          if (selected.length < 3) selected.add(def.id);
                        } else {
                          selected.remove(def.id);
                        }
                      });
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Lưu ghim'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final list = selected.take(3).toList();
      setState(() => _pinnedIds = list);
      await widget.profileRepository.writeValues({
        'pinned_achievements': jsonEncode(list),
      });
      widget.onProfileChanged();
    }
  }

  Future<void> _pickReminderTime() async {
    final parts = _reminderTime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.first) ?? 20,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 30) : 30,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() => _reminderTime = formatted);
    await widget.profileRepository.writeValues({'reminder_time': formatted});
    if (_reminderEnabled) {
      await _reminderService.scheduleDailyReminder(
        hour: picked.hour,
        minute: picked.minute,
      );
    }
    widget.onProfileChanged();
  }

  Future<void> _toggleReminder(bool enabled) async {
    LingoHaptics.selection();
    setState(() => _reminderEnabled = enabled);
    await widget.profileRepository.writeValues({
      'reminder_enabled': enabled ? '1' : '0',
      'reminder_time': _reminderTime,
    });
    if (enabled) {
      final parts = _reminderTime.split(':');
      final hour = int.tryParse(parts.first) ?? 20;
      final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 30) : 30;
      await _reminderService.scheduleDailyReminder(hour: hour, minute: minute);
      _showSnack('Đã bật nhắc học hằng ngày lúc $_reminderTime 🔥');
    } else {
      await _reminderService.cancelDailyReminder();
      _showSnack('Đã tắt nhắc học hằng ngày.');
    }
    widget.onProfileChanged();
  }

  Future<void> _updateReportRetention(int days) async {
    LingoHaptics.selection();
    final previous = _reportRetentionDays;
    setState(() => _reportRetentionDays = days);
    await widget.profileRepository.writeValues({
      'report_retention_days': days.toString(),
    });
    if (days < previous) {
      final deleted = await widget.profileRepository.purgeReportsOlderThan(days);
      if (deleted > 0) {
        _showSnack('Đã dọn $deleted báo cáo cũ hơn $days ngày (tổng phút nói AI vẫn giữ nguyên).');
      }
    }
    widget.onProfileChanged();
  }

  Future<void> _openShop({int initialTabIndex = 0}) async {
    if (widget.gamificationEngine == null || widget.gamificationDatabase == null) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RewardShopInventoryScreen(
          database: widget.gamificationDatabase!,
          engine: widget.gamificationEngine!,
          backendApiClient: widget.backendApiClient,
          initialTabIndex: initialTabIndex,
          onChanged: () {
            _loadLiveStats();
            widget.onProfileChanged();
          },
        ),
      ),
    );
    await _loadLiveStats();
  }

  Future<void> _confirmDeleteAccount() async {
    final step1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tài khoản & toàn bộ dữ liệu?'),
        content: const Text(
          'Toàn bộ hồ sơ, tiến độ ôn tập SRS và các báo cáo cục bộ trên '
          'điện thoại này sẽ bị xóa VĨNH VIỄN và không thể khôi phục. '
          'Kho từ vựng công khai sẽ được tải lại lần sau.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Tiếp tục'),
          ),
        ],
      ),
    );
    if (step1 != true || !mounted) return;

    final step2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận lần 2'),
        content: const Text(
          'Đây là hành động cuối cùng. Dữ liệu học tập của bạn sẽ mất '
          'hoàn toàn. Bạn chắc chắn muốn tiếp tục chứ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Giữ dữ liệu của tôi'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('XÓA HẾT'),
          ),
        ],
      ),
    );
    if (step2 == true && mounted) {
      final client = widget.backendApiClient;
      if (client != null) {
        try {
          await client.deleteAccount();
        } on NetworkException catch (e) {
          if (!mounted) return;
          _showSnack('Chưa thể xóa tài khoản trên máy chủ: ${e.messageVi}');
          return;
        } catch (_) {
          if (!mounted) return;
          _showSnack(
            'Không thể kết nối máy chủ để xóa tài khoản. Vui lòng thử lại khi có mạng!',
          );
          return;
        }
      }
      await widget.profileRepository.deleteAllUserData();
      try {
        final j = LocalJournalRepository();
        await j.wipeAll();
        await j.close();
      } catch (_) {}
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Future<void> _restartOnboarding() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Làm lại Onboarding?'),
        content: const Text(
          'Chỉ đặt lại cờ Onboarding để kiểm thử luồng chào mừng. '
          'Từ vựng và tiến độ học vẫn được giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Chạy lại'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.profileRepository.writeValues({'onboarding_completed': '0'});
      widget.onProfileChanged();
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final character = _characterCode == 'fox_strict'
        ? LingoCharacter.rex
        : LingoCharacter.milo;
    final themeStyle = LingoProfileThemeStyle.resolve(_equippedThemeId);
    final frameStyle = LingoAvatarFrameStyle.resolve(_equippedFrameId);
    final totalAiMinutes = (widget.profile.totalAiCallSeconds / 60).floor();
    final pinnedDefs = kAchievementDefinitions
        .where((d) => _pinnedIds.contains(d.id))
        .take(3)
        .toList();

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
        children: [
          // ── 1. Hero Profile Card ("Danh thiếp học viên") ─────────────────
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: themeStyle.gradient,
              borderRadius: BorderRadius.circular(LingoSpacing.radiusHero),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            themeStyle.glowColor.withValues(alpha: 0.42),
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
                        emotion: AvatarEmotion.happy,
                        size: 68,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name.text.trim().isEmpty
                                ? 'Người học LINGO'
                                : _name.text.trim(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 19,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Lv.${_levelInfo.level} • ${_levelInfo.title}',
                            style: const TextStyle(
                              color: Color(0xFFE0E7FF),
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              LingoGlassPill(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                child: Text(
                                  'Mục tiêu: $_cefr → ${_cefr == 'A1' ? 'A2' : 'B1'}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              LingoGlassPill(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '💎 $_gemBalance',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              LifetimeRankBadge(
                                info: _lifetimeRank,
                                onDarkBackground: true,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (widget.gamificationEngine != null &&
                            widget.gamificationDatabase != null) ...[
                          LingoGlassPill(
                            onTap: () => _openShop(initialTabIndex: 1),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: const Text(
                              'Trang bị',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                        LingoGlassPill(
                          onTap: () => showVictoryCardSheet(
                            context,
                            data: VictoryCardData(
                              badgeTitle: 'Hồ sơ thành tích · Lv.${_levelInfo.level}',
                              achievementHeadline:
                                  'Hạng ${_lifetimeRank.current.nameVi} · $_masteredCount từ đã thuộc',
                              learnerName: _name.text.trim().isEmpty
                                  ? 'Người học LINGO'
                                  : _name.text.trim(),
                              character: character,
                              masteredWords: _masteredCount,
                              streakDays: _longestStreak,
                              lifetimeRank: _lifetimeRank.current,
                              profileThemeCode: _equippedThemeId,
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.share_rounded, color: Colors.white, size: 13),
                              SizedBox(width: 4),
                              Text(
                                'Khoe',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // 3 Featured / Pinned Achievements
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: pinnedDefs.isEmpty
                            ? [
                                LingoGlassPill(
                                  onTap: _pickPinnedAchievements,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  child: const Text(
                                    '+ Ghim tối đa 3 huy hiệu nổi bật',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ]
                            : [
                                for (final def in pinnedDefs)
                                  LingoGlassPill(
                                    onTap: _pickPinnedAchievements,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    child: Text(
                                      '🏆 ${def.titleVi}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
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
          const SizedBox(height: 12),

          // ── 2. Compact Lifetime Strip (3 chỉ số tự hào nhất) ─────────────
          Row(
            children: [
              Expanded(
                child: _LifetimeStatTile(
                  icon: Icons.local_fire_department_rounded,
                  iconColor: LingoColors.streakAmber,
                  value: '$_longestStreak ngày',
                  label: 'Chuỗi dài nhất',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _LifetimeStatTile(
                  icon: Icons.verified_rounded,
                  iconColor: LingoColors.successDark,
                  value: '$_masteredCount từ',
                  label: 'Đã thuộc',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _LifetimeStatTile(
                  icon: Icons.mic_rounded,
                  iconColor: LingoColors.freezeIce,
                  value: '$totalAiMinutes phút',
                  label: 'Luyện nói AI',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── 3. Plan Card (Free Closed Beta -> Xem gói Premium) ───────────
          Card(
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: CircleAvatar(
                backgroundColor:
                    LingoColors.streakAmber.withValues(alpha: 0.16),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: LingoColors.streakAmber,
                ),
              ),
              title: Text(
                _remoteQuota?.isPremium == true
                    ? 'Gói hiện tại: Premium'
                    : 'Gói Miễn Phí • Closed Beta',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                widget.backendApiClient == null
                    ? '10 phút / 3 cuộc gọi AI mỗi ngày · Tự reset hằng ngày.'
                    : _loadingQuota
                        ? 'Đang kiểm tra hạn mức gọi AI...'
                        : _quotaErrorVi ??
                            _remoteQuota?.summaryVi ??
                            '10 phút / 3 cuộc gọi AI mỗi ngày.',
              ),
              trailing: FilledButton.tonal(
                key: const ValueKey('profile_view_premium_btn'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PremiumPreviewScreen(
                        profileRepository: widget.profileRepository,
                        backendApiClient: widget.backendApiClient,
                        initialInterestRecorded: _premiumInterestRecorded,
                        onInterestRecorded: () {
                          setState(() => _premiumInterestRecorded = true);
                          widget.onProfileChanged();
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Xem gói Premium'),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Group 1: Cá nhân hóa & Kho đồ ────────────────────────────────
          _GroupSectionHeader(title: 'CÁ NHÂN HÓA & KHO ĐỒ'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const ValueKey('profile_name_field'),
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'Tên hiển thị',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _LabeledChoice(
                    label: 'Bạn đồng hành',
                    options: const ['Milo', 'Rex'],
                    selected: _characterCode == 'bunny_gentle' ? 'Milo' : 'Rex',
                    onSelect: (v) async {
                      LingoHaptics.selection();
                      final next = v == 'Milo' ? 'bunny_gentle' : 'fox_strict';
                      setState(() => _characterCode = next);
                      await widget.profileRepository
                          .writeValues({'selected_character_code': next});
                      widget.onProfileChanged();
                    },
                  ),
                  if (_characterCode == 'fox_strict')
                    _LabeledChoice(
                      label: 'Độ cay của Rex',
                      options: [
                        RexRoastLevel.moderate.labelVi,
                        RexRoastLevel.maxRoast.labelVi,
                      ],
                      selected: RexRoastLevel.fromCode(_rexRoastLevel).labelVi,
                      onSelect: (v) async {
                        LingoHaptics.selection();
                        final code = v == RexRoastLevel.maxRoast.labelVi
                            ? RexRoastLevel.maxRoast.code
                            : RexRoastLevel.moderate.code;
                        setState(() => _rexRoastLevel = code);
                        await widget.profileRepository
                            .writeValues({'rex_roast_level': code});
                        widget.onProfileChanged();
                      },
                    ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Mini Boss góp ý nổi (Beta)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Tự nép vào mép sau 3s và tự ẩn khi đang Gọi AI.',
                    ),
                    value: _miniBossEnabled,
                    onChanged: (enabled) async {
                      LingoHaptics.selection();
                      setState(() => _miniBossEnabled = enabled);
                      await widget.profileRepository.writeValues({
                        'mini_boss_enabled': enabled ? '1' : '0',
                      });
                      widget.onProfileChanged();
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Giao diện',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      key: const ValueKey('profile_theme_mode_selector'),
                      segments: const [
                        ButtonSegment<String>(
                          value: 'system',
                          icon: Icon(Icons.brightness_auto, size: 18),
                          label: Text('Hệ thống'),
                        ),
                        ButtonSegment<String>(
                          value: 'light',
                          icon: Icon(Icons.light_mode, size: 18),
                          label: Text('Sáng'),
                        ),
                        ButtonSegment<String>(
                          value: 'dark',
                          icon: Icon(Icons.dark_mode, size: 18),
                          label: Text('Tối'),
                        ),
                      ],
                      selected: {_themeMode},
                      onSelectionChanged: (selection) async {
                        LingoHaptics.selection();
                        final next = selection.first;
                        setState(() => _themeMode = next);
                        await widget.profileRepository
                            .writeValues({'theme_mode': next});
                        widget.onProfileChanged();
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Cỡ chữ (dễ đọc cho 35–60+)',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      key: const ValueKey('profile_font_scale_selector'),
                      segments: const [
                        ButtonSegment<String>(
                          value: 'normal',
                          label: Text('Chuẩn'),
                        ),
                        ButtonSegment<String>(
                          value: 'large',
                          label: Text('Lớn (+15%)'),
                        ),
                      ],
                      selected: {_fontScale},
                      onSelectionChanged: (selection) async {
                        LingoHaptics.selection();
                        final next = selection.first;
                        setState(() => _fontScale = next);
                        await widget.profileRepository
                            .writeValues({'font_scale': next});
                        widget.onProfileChanged();
                      },
                    ),
                  ),
                  if (widget.gamificationEngine != null &&
                      widget.gamificationDatabase != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: const ValueKey('profile_open_shop_btn'),
                            onPressed: () => _openShop(initialTabIndex: 0),
                            icon: const Icon(Icons.storefront_outlined),
                            label: const Text('Cửa hàng thưởng'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _openShop(initialTabIndex: 1),
                            icon: const Icon(Icons.inventory_2_outlined),
                            label: const Text('Kho đồ'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Group 2: Thói quen học tập ───────────────────────────────────
          _GroupSectionHeader(title: 'THÓI QUEN HỌC TẬP'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LabeledChoice(
                    label: 'Trình độ',
                    options: const ['A1', 'A2'],
                    selected: _cefr,
                    onSelect: (v) async {
                      LingoHaptics.selection();
                      setState(() => _cefr = v);
                      await widget.profileRepository
                          .writeValues({'cefr_level': v});
                      widget.onProfileChanged();
                    },
                  ),
                  _LabeledChoice(
                    label: 'Mục tiêu ngày',
                    options: AppConfig.supportedDailyWordGoals
                        .map((n) => '$n từ')
                        .toList(),
                    selected: '$_dailyGoal từ',
                    onSelect: (v) async {
                      LingoHaptics.selection();
                      final parsed = int.parse(v.split(' ').first);
                      setState(() => _dailyGoal = parsed);
                      await widget.profileRepository
                          .writeValues({'daily_word_goal': parsed.toString()});
                      widget.onProfileChanged();
                    },
                  ),
                  _LabeledChoice(
                    label: 'Tốc độ TTS',
                    options: const ['Thường', 'Chậm'],
                    selected: _defaultTtsSlow ? 'Chậm' : 'Thường',
                    onSelect: (v) async {
                      LingoHaptics.selection();
                      final slow = v == 'Chậm';
                      setState(() => _defaultTtsSlow = slow);
                      await widget.profileRepository
                          .writeValues({'default_tts_slow': slow ? '1' : '0'});
                      widget.onProfileChanged();
                    },
                  ),
                  const Divider(height: 18),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Nhắc học hằng ngày 🔥'),
                    subtitle: Text(
                      _reminderEnabled
                          ? 'Nhắc nhẹ lúc $_reminderTime mỗi ngày (chạm giờ để đổi)'
                          : 'Bật để điện thoại tự nhắc giữ chuỗi — 0đ server',
                    ),
                    value: _reminderEnabled,
                    onChanged: _toggleReminder,
                  ),
                  if (_reminderEnabled)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _pickReminderTime,
                        icon: const Icon(Icons.access_time_rounded, size: 18),
                        label: Text('Đổi giờ nhắc ($_reminderTime)'),
                      ),
                    ),
                  SwitchListTile.adaptive(
                    key: const ValueKey('profile_haptics_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Rung phản hồi (Haptic)'),
                    subtitle: const Text(
                      'Rung nhẹ khi lật Flashcard, ghép câu & giữ micro',
                    ),
                    value: _hapticsEnabled,
                    onChanged: (value) async {
                      setState(() => _hapticsEnabled = value);
                      LingoHaptics.enabled = value;
                      if (value) LingoHaptics.selection();
                      await widget.profileRepository
                          .writeValues({'haptics_enabled': value ? '1' : '0'});
                      widget.onProfileChanged();
                    },
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _save,
                      child: const Text('Lưu thay đổi hồ sơ'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Group 3: Dữ liệu & Tài khoản ─────────────────────────────────
          _GroupSectionHeader(title: 'DỮ LIỆU & TÀI KHOẢN'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _pendingSyncCount == 0
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_upload_outlined,
                      color: _pendingSyncCount == 0
                          ? LingoColors.successDark
                          : LingoColors.streakAmber,
                    ),
                    title: Text(
                      _pendingSyncCount == 0
                          ? 'Đã đồng bộ'
                          : 'Đang chờ đồng bộ $_pendingSyncCount hoạt động offline',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'XP, Chuỗi và Danh hiệu tự đồng bộ khi có mạng',
                    ),
                    trailing: OutlinedButton(
                      onPressed: _syncing ? null : _syncNow,
                      child: Text(_syncing ? '...' : 'Đồng bộ ngay'),
                    ),
                  ),
                  const Divider(height: 16),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ẩn danh trên Bảng xếp hạng'),
                    subtitle: const Text(
                      'Khi bật, hồ sơ của bạn sẽ không hiện trên Bảng xếp hạng',
                    ),
                    value: !_leaderboardOptIn,
                    onChanged: (anonymous) async {
                      LingoHaptics.selection();
                      setState(() => _leaderboardOptIn = !anonymous);
                      try {
                        await widget.backendApiClient
                            ?.updateGamificationPrivacy(
                          leaderboardOptIn: !anonymous,
                        );
                      } catch (_) {}
                    },
                  ),
                  const SizedBox(height: 8),
                  _LabeledChoice(
                    label: 'Lưu báo cáo AI',
                    options: const ['7 ngày', '14 ngày', '30 ngày'],
                    selected: '$_reportRetentionDays ngày',
                    onSelect: (v) =>
                        _updateReportRetention(int.parse(v.split(' ').first)),
                  ),
                  Text(
                    '• Không dùng camera — cuộc gọi AI chỉ dùng nhân vật 2D.\n'
                    '• Companion Mode không lưu bất kỳ dữ liệu hay báo cáo nào.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const Divider(height: 24),
                  if (AppConfig.closedBetaMode) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _restartOnboarding,
                        icon: const Icon(Icons.restart_alt),
                        label: const Text('Chạy lại Onboarding (Closed Beta)'),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const ValueKey('profile_delete_account_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                        side: BorderSide(color: theme.colorScheme.error),
                      ),
                      onPressed: _confirmDeleteAccount,
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: const Text('Xóa tài khoản & toàn bộ dữ liệu'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupSectionHeader extends StatelessWidget {
  final String title;
  const _GroupSectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
      ),
    );
  }
}

class _LifetimeStatTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  const _LifetimeStatTile({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          children: [
            Icon(icon, size: 22, color: iconColor),
            const SizedBox(height: 6),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledChoice extends StatelessWidget {
  final String label;
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;

  const _LabeledChoice({
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 116,
            child: Text(label, style: const TextStyle(fontSize: 15)),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: options
                  .map(
                    (o) => ChoiceChip(
                      label: Text(o),
                      selected: selected == o,
                      onSelected: (_) => onSelect(o),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }
}
