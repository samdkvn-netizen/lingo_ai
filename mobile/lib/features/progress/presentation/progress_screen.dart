import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../contests/domain/weekend_contest.dart';
import '../../contests/presentation/weekend_contest_hub_screen.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/domain/achievement_engine.dart';
import '../../gamification/domain/lifetime_rank.dart';
import '../../gamification/domain/streak_snapshot.dart';
import '../../gamification/presentation/leaderboard_section.dart';
import '../../gamification/presentation/victory_card_sheet.dart';
import '../../gamification/presentation/week_streak_strip.dart';
import '../../profile/data/user_profile_repository.dart';
import '../../vocabulary/data/vocab_repository.dart';
import '../../vocabulary/domain/vocab_srs.dart';

/// Progress tab — real stats from `SqliteVocabRepository`, 7-day Streak strip,
/// 22 Achievement milestones, Daily/Weekly Leaderboard, and locally stored
/// `Post-call Report`s (Learning Mode only, auto-expire after 14 days).
class ProgressScreen extends StatefulWidget {
  final VocabRepository vocabRepository;
  final SqliteUserProfileRepository profileRepository;
  final GamificationEngine? gamificationEngine;
  final BackendApiClient? backendApiClient;
  final VoidCallback? onReportsChanged;

  const ProgressScreen({
    super.key,
    required this.vocabRepository,
    required this.profileRepository,
    this.gamificationEngine,
    this.backendApiClient,
    this.onReportsChanged,
  });

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _VocabStats {
  final int learned;
  final int learning;
  final int dueToday;
  final int mastered;
  const _VocabStats({
    required this.learned,
    required this.learning,
    required this.dueToday,
    required this.mastered,
  });
}

class _ProgressScreenState extends State<ProgressScreen> {
  _VocabStats? _stats;
  UserProfile? _profile;
  List<LocalPostCallReport>? _reports;
  StreakSnapshot? _streakSnapshot;
  LifetimeRankInfo? _lifetimeRank;
  List<UserAchievementRecord> _achievements = const [];
  bool _confirmingDeleteAll = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final pack = await widget.vocabRepository.loadPack();
      final due = await widget.vocabRepository.dueForReview();
      int learning = 0;
      int mastered = 0;
      for (final item in pack) {
        final st = await widget.vocabRepository.stateFor(item.id);
        switch (st.status) {
          case VocabStatus.learning || VocabStatus.reviewDue:
            learning++;
            break;
          case VocabStatus.mastered:
            mastered++;
            break;
          case VocabStatus.new_:
            break;
        }
      }
      final stats = _VocabStats(
        learned: pack.length - (await _newCount(pack)),
        learning: learning,
        dueToday: due.length,
        mastered: mastered,
      );
      final profile = await widget.profileRepository.loadProfile();
      final reports = await widget.profileRepository.listReports();
      StreakSnapshot? streak;
      LifetimeRankInfo? lifetimeRank;
      List<UserAchievementRecord> achievements = const [];
      final engine = widget.gamificationEngine;
      if (engine != null) {
        streak = await engine.getLocalStreakSnapshot();
        final completedDays = await engine.getTotalCompletedStudyDays();
        lifetimeRank = LifetimeRankEngine.compute(completedDays);
        achievements = await engine.listUserAchievements();
      }
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _profile = profile;
        _reports = reports;
        _streakSnapshot = streak;
        _lifetimeRank = lifetimeRank;
        _achievements = achievements;
      });
    } catch (_) {
      // Keep previous state on failure; tabs must never crash.
    }
  }

  Future<int> _newCount(List<VocabItem> pack) async {
    int n = 0;
    for (final item in pack) {
      if ((await widget.vocabRepository.stateFor(item.id)).status ==
          VocabStatus.new_) {
        n++;
      }
    }
    return n;
  }

  Future<void> _deleteReport(int id) async {
    await widget.profileRepository.deleteReport(id);
    widget.onReportsChanged?.call();
    await _refresh();
  }

  Future<void> _deleteAllReports() async {
    setState(() => _confirmingDeleteAll = false);
    await widget.profileRepository.deleteAllReports();
    widget.onReportsChanged?.call();
    await _refresh();
  }

  Future<void> _confirmDeleteAllDialog() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tất cả báo cáo cục bộ?'),
        content: const Text(
          'Toàn bộ Post-call Report lưu trên máy sẽ bị xóa vĩnh viễn. '
          'Tiến độ học tập của bạn không bị ảnh hưởng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa tất cả'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _deleteAllReports();
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final profile = _profile;
    final reports = _reports;

    return Scaffold(
      appBar: AppBar(title: const Text('Tiến độ của bạn')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
          children: [
            if (stats != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Thống kê từ vựng',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _StatChip(
                              icon: Icons.menu_book,
                              label: 'Đã học',
                              value: '${stats.learned}'),
                          _StatChip(
                              icon: Icons.timelapse,
                              label: 'Đang học',
                              value: '${stats.learning}'),
                          _StatChip(
                              icon: Icons.notifications_active,
                              label: 'Cần ôn SRS hôm nay',
                              value: '${stats.dueToday}'),
                          _StatChip(
                              icon: Icons.emoji_events,
                              label: 'Đã nhớ (mastered)',
                              value: '${stats.mastered}'),
                          _StatChip(
                              icon: Icons.local_fire_department,
                              label: 'Streak',
                              value: '${profile?.streakCount ?? 0} ngày'),
                          _StatChip(
                              icon: Icons.star,
                              label: 'XP',
                              value: '${profile?.xpTotal ?? 0}'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (_streakSnapshot != null) ...[
              const SizedBox(height: 16),
              WeekStreakStrip(snapshot: _streakSnapshot!),
            ],
            if (_lifetimeRank != null) ...[
              const SizedBox(height: 16),
              _LifetimeRankCard(info: _lifetimeRank!),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => showVictoryCardSheet(
                    context,
                    data: VictoryCardData(
                      badgeTitle: 'Hạng Thâm Niên · ${_lifetimeRank!.current.nameVi}',
                      achievementHeadline:
                          'Đạt Hạng ${_lifetimeRank!.current.nameVi} (${_lifetimeRank!.totalCompletedDays} ngày học)',
                      learnerName: (profile?.displayName ?? '').trim().isEmpty
                          ? 'Người học LINGO'
                          : profile!.displayName,
                      character: (profile?.selectedCharacterCode == 'fox_strict')
                          ? LingoCharacter.rex
                          : LingoCharacter.milo,
                      masteredWords: stats?.mastered ?? 0,
                      streakDays: profile?.streakCount ?? 0,
                      lifetimeRank: _lifetimeRank!.current,
                    ),
                  ),
                  icon: const Icon(Icons.share_rounded, size: 17),
                  label: const Text('Chia sẻ Thẻ Hạng Thâm Niên'),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: const CircleAvatar(
                  backgroundColor: Color(0x26F59E0B),
                  child: Icon(
                    Icons.emoji_events_rounded,
                    color: LingoColors.streakAmber,
                  ),
                ),
                title: const Text(
                  'Đấu Trường Cuối Tuần (A1 / A2)',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  WeekendContestWindow.compute().isOpen
                      ? 'Đang mở! Tốc Độ 20 câu & Sinh Tồn 0 lỗi.'
                      : 'Mở Thứ 7 – Chủ Nhật (UTC+7) · Xem đếm ngược',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  final rank = _lifetimeRank?.current ??
                      LifetimeRankEngine.compute(0).current;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => WeekendContestHubScreen(
                        vocabRepository: widget.vocabRepository,
                        apiClient: widget.backendApiClient,
                        learnerName:
                            (profile?.displayName ?? '').trim().isEmpty
                                ? 'Người học LINGO'
                                : profile!.displayName,
                        character: (profile?.selectedCharacterCode == 'fox_strict')
                            ? LingoCharacter.rex
                            : LingoCharacter.milo,
                        masteredWords: stats?.mastered ?? 0,
                        streakDays: profile?.streakCount ?? 0,
                        lifetimeRank: rank,
                      ),
                    ),
                  );
                },
              ),
            ),
            if (widget.gamificationEngine != null) ...[
              const SizedBox(height: 16),
              _Achievements22Card(records: _achievements),
              const SizedBox(height: 16),
              LeaderboardSection(
                engine: widget.gamificationEngine!,
                backendApiClient: widget.backendApiClient,
              ),
            ],
            const SizedBox(height: 16),
            Text('Báo cáo sau cuộc gọi (Learning Mode · tự xóa sau 14 ngày)',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (reports == null)
              const Center(child: CircularProgressIndicator())
            else if (reports.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Chưa có báo cáo nào. Gọi AI ở Learning Mode để nhận '
                  'báo cáo lưu cục bộ (Companion Mode không lưu gì).',
                  style: TextStyle(fontSize: 16),
                ),
              )
            else ...[
              ...reports.map(_buildReportCard),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed:
                    _confirmingDeleteAll ? null : _confirmDeleteAllDialog,
                icon: const Icon(Icons.delete_sweep),
                label: const Text('Xóa tất cả báo cáo cục bộ'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReportCard(LocalPostCallReport r) {
    final hints = (r.suggestionsJson['correction_hints_vi'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        const [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${r.createdAt.day}/${r.createdAt.month}/${r.createdAt.year} · '
                    '${r.durationSeconds}s · ${r.characterCode == "bunny_gentle" ? "Milo" : "Rex"}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Xóa báo cáo này',
                  onPressed: () => _deleteReport(r.id!),
                ),
              ],
            ),
            Text('Còn ${r.daysUntilExpiry} ngày trước khi tự xóa',
                style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            const Text('Gợi ý sửa lỗi:',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            if (hints.isEmpty)
              const Text('— (không có gợi ý nào được ghi lại)',
                  style: TextStyle(fontSize: 15))
            else
              ...hints.map((h) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• $h', style: const TextStyle(fontSize: 15)),
                  )),
            if (r.savedWordsJson.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Từ đã lưu: ${r.savedWordsJson.join(', ')}',
                  style: const TextStyle(fontSize: 15)),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _StatChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 26),
          const SizedBox(height: 6),
          Text(value,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          Text(label,
              style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _LifetimeRankCard extends StatelessWidget {
  final LifetimeRankInfo info;
  const _LifetimeRankCard({required this.info});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Hạng Thâm Niên (Không tụt hạng)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                LifetimeRankBadge(info: info),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              info.next == null
                  ? 'Đã đạt bậc cao nhất Huyền Thoại (${info.totalCompletedDays} ngày học thật)!'
                  : 'Đã tích lũy ${info.totalCompletedDays} ngày học thật · Còn ${info.daysToNext} ngày lên Hạng ${info.next!.nameVi}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            LingoAnimatedProgressBar(
              progress: info.progressToNext,
              fillColor: info.current.color,
              trackColor: theme.colorScheme.surfaceContainerHigh,
            ),
          ],
        ),
      ),
    );
  }
}

class _Achievements22Card extends StatelessWidget {
  final List<UserAchievementRecord> records;
  const _Achievements22Card({required this.records});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byId = {for (final r in records) r.achievementId: r};
    final unlockedCount = kAchievementDefinitions
        .where((d) => byId[d.id]?.status == AchievementStatus.unlocked)
        .length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Danh hiệu (${kAchievementDefinitions.length} mốc)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Chip(
                  label: Text(
                    '$unlockedCount/${kAchievementDefinitions.length} đã mở',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final def in kAchievementDefinitions) ...[
              Builder(builder: (context) {
                final rec = byId[def.id];
                final prog = (rec?.progress ?? 0).clamp(0, def.target);
                final unlocked = rec?.status == AchievementStatus.unlocked;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            unlocked
                                ? Icons.emoji_events_rounded
                                : Icons.lock_outline_rounded,
                            size: 18,
                            color: unlocked
                                ? LingoColors.streakAmber
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              def.titleVi,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(
                            '$prog/${def.target} • +${def.gemReward}💎',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      LingoAnimatedProgressBar(
                        progress: def.target <= 0 ? 0 : prog / def.target,
                        fillColor: unlocked
                            ? LingoColors.successDark
                            : theme.colorScheme.primary,
                        trackColor: theme.colorScheme.surfaceContainerHigh,
                        height: 6,
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
