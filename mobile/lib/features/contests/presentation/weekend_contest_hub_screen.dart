import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../data/remote/backend_api_client.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../gamification/domain/lifetime_rank.dart';
import '../../vocabulary/data/vocab_repository.dart';
import '../../vocabulary/domain/vocab_srs.dart';
import '../domain/weekend_contest.dart';
import 'sudden_death_screen.dart';
import 'weekend_sprint_screen.dart';

/// Weekend Contest Hub ("Đấu Trường Cuối Tuần"):
/// - Strictly open Saturday–Sunday (UTC+7); locked Mon–Fri with live countdown.
/// - Fair CEFR tiers: A1 vs A1, A2 vs A2.
/// - Two modes: Weekend Sprint (20 Qs / 120s, max 3 attempts) & Sudden Death.
class WeekendContestHubScreen extends StatefulWidget {
  final VocabRepository vocabRepository;
  final VocabAudioService? audioService;
  final BackendApiClient? apiClient;
  final String learnerName;
  final LingoCharacter character;
  final int masteredWords;
  final int streakDays;
  final LifetimeRankTier lifetimeRank;
  final String? profileThemeCode;
  final String? friendCode;

  const WeekendContestHubScreen({
    super.key,
    required this.vocabRepository,
    this.audioService,
    this.apiClient,
    required this.learnerName,
    required this.character,
    required this.masteredWords,
    required this.streakDays,
    required this.lifetimeRank,
    this.profileThemeCode,
    this.friendCode,
  });

  @override
  State<WeekendContestHubScreen> createState() =>
      _WeekendContestHubScreenState();
}

class _WeekendContestHubScreenState extends State<WeekendContestHubScreen> {
  String _tier = 'A1';
  WeekendContestWindow _window = WeekendContestWindow.compute();
  Timer? _tick;
  int _sprintAttemptsUsed = 0;
  int _sprintAttemptsMax = 3;
  List<ContestRankEntry> _sprintLb = const [];
  List<ContestRankEntry> _sdLb = const [];
  List<VocabItem> _allWords = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _window = WeekendContestWindow.compute());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    await widget.vocabRepository.ensureSeeded();
    final words = await widget.vocabRepository.loadPack();
    if (mounted) setState(() => _allWords = words);

    final client = widget.apiClient;
    if (client == null) return;
    try {
      final data = await client.getContestStatus(cefrTier: _tier);
      if (!mounted) return;
      setState(() {
        _sprintAttemptsUsed =
            (data['sprint_attempts_used'] as num?)?.toInt() ?? 0;
        _sprintAttemptsMax =
            (data['sprint_attempts_max'] as num?)?.toInt() ?? 3;
        _sprintLb = ((data['sprint_leaderboard'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ContestRankEntry.fromJson)
            .toList();
        _sdLb = ((data['sudden_death_leaderboard'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ContestRankEntry.fromJson)
            .toList();
      });
    } catch (_) {
      // Offline graceful fallback: local weekend window still enforces schedule.
    }
  }

  List<VocabItem> _wordsForTier() {
    final tierWords = _allWords
        .where((w) => w.cefrLevel.toUpperCase() == _tier)
        .toList();
    return tierWords.length >= 10 ? tierWords : _allWords;
  }

  Future<void> _startSprint() async {
    if (!_window.isOpen || _sprintAttemptsUsed >= _sprintAttemptsMax) return;
    final attemptId =
        'sprint_${_window.weekendId}_${DateTime.now().millisecondsSinceEpoch}';
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WeekendSprintScreen(
          cefrTier: _tier,
          words: _wordsForTier(),
          audioService: widget.audioService,
          learnerName: widget.learnerName,
          character: widget.character,
          masteredWords: widget.masteredWords,
          streakDays: widget.streakDays,
          lifetimeRank: widget.lifetimeRank,
          profileThemeCode: widget.profileThemeCode,
          friendCode: widget.friendCode,
          onSubmit: (score, total, durationMs) async {
            final client = widget.apiClient;
            if (client == null) return null;
            try {
              final res = await client.submitContestAttempt(
                cefrTier: _tier,
                mode: 'sprint',
                score: score,
                totalQuestions: total,
                durationMs: durationMs,
                displayName: widget.learnerName,
                attemptId: attemptId,
              );
              return (res['rank'] as num?)?.toInt();
            } catch (_) {
              return null;
            }
          },
        ),
      ),
    );
    if (changed == true) _loadData();
  }

  Future<void> _startSuddenDeath() async {
    if (!_window.isOpen) return;
    final attemptId =
        'sd_${_window.weekendId}_${DateTime.now().millisecondsSinceEpoch}';
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SuddenDeathScreen(
          cefrTier: _tier,
          words: _wordsForTier(),
          audioService: widget.audioService,
          learnerName: widget.learnerName,
          character: widget.character,
          masteredWords: widget.masteredWords,
          streakDays: widget.streakDays,
          lifetimeRank: widget.lifetimeRank,
          profileThemeCode: widget.profileThemeCode,
          friendCode: widget.friendCode,
          onMissedWord: (missed) async {
            final cur = await widget.vocabRepository.stateFor(missed.id);
            await widget.vocabRepository.saveState(
              SrsEngine.review(current: cur, rating: SrsRating.forgot),
            );
          },
          onSubmit: (streakScore, durationMs) async {
            final client = widget.apiClient;
            if (client == null) return null;
            try {
              final res = await client.submitContestAttempt(
                cefrTier: _tier,
                mode: 'sudden_death',
                score: streakScore,
                totalQuestions: streakScore + 1,
                durationMs: durationMs,
                displayName: widget.learnerName,
                attemptId: attemptId,
              );
              return (res['rank'] as num?)?.toInt();
            } catch (_) {
              return null;
            }
          },
        ),
      ),
    );
    if (changed == true) _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isOpen = _window.isOpen;

    return Scaffold(
      appBar: AppBar(title: const Text('Đấu Trường Cuối Tuần')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // Tier selector (A1 vs A2)
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'A1', label: Text('Bảng A1 (Nền tảng)')),
              ButtonSegment(value: 'A2', label: Text('Bảng A2 (Giao tiếp)')),
            ],
            selected: {_tier},
            onSelectionChanged: (set) {
              setState(() => _tier = set.first);
              _loadData();
            },
          ),
          const SizedBox(height: 14),

          // Status banner: Locked Mon-Fri with countdown OR Open Sat-Sun
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                colors: isOpen
                    ? const [LingoColors.indigoDeep, LingoColors.indigoBright]
                    : [
                        colors.surfaceContainerHighest,
                        colors.surfaceContainer,
                      ],
              ),
              border: Border.all(
                color: isOpen
                    ? LingoColors.streakAmber.withValues(alpha: 0.6)
                    : colors.outlineVariant,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isOpen ? Icons.emoji_events_rounded : Icons.lock_clock_rounded,
                      color: isOpen ? LingoColors.streakAmber : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isOpen
                            ? 'Đấu trường ${_window.weekendId} ĐANG MỞ!'
                            : 'Đấu trường mở vào Thứ 7 – Chủ Nhật (UTC+7)',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isOpen ? Colors.white : colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  isOpen
                      ? 'Đóng cổng sau: ${WeekendContestWindow.formatCountdown(_window.timeUntilClose)}'
                      : 'Mở cổng sau: ${WeekendContestWindow.formatCountdown(_window.timeUntilOpen)}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isOpen ? LingoColors.streakAmber : LingoColors.indigoBright,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isOpen
                      ? 'Tranh tài công bằng cùng học viên bảng $_tier. Giành Top cao để nhận Thẻ Chiến Thắng!'
                      : 'Trong tuần hãy ôn kỹ kho từ vựng & Từ hay sai để cuối tuần bứt phá nhé!',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isOpen ? Colors.white70 : colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Mode 1: Weekend Sprint
          _ContestModeCard(
            icon: Icons.bolt_rounded,
            accentColor: LingoColors.indigoBright,
            title: 'Đấu Trường Tốc Độ (Weekend Sprint)',
            subtitle:
                '20 câu tổng hợp (Nghe + Nghĩa + Ghép câu) trong 120 giây. '
                'Xếp hạng theo Độ chính xác → Tốc độ. '
                'Lượt đã dùng: $_sprintAttemptsUsed/$_sprintAttemptsMax.',
            buttonLabel: !isOpen
                ? 'Khóa (Mở Thứ 7 – CN)'
                : (_sprintAttemptsUsed >= _sprintAttemptsMax
                    ? 'Đã hết 3 lượt tuần này'
                    : 'Vào thi Tốc Độ ($_tier)'),
            enabled: isOpen && _sprintAttemptsUsed < _sprintAttemptsMax,
            onPressed: _startSprint,
          ),
          const SizedBox(height: 12),

          // Mode 2: Sudden Death
          _ContestModeCard(
            icon: Icons.local_fire_department_rounded,
            accentColor: LingoColors.streakAmber,
            title: 'Thử Thách Sinh Tồn (Sudden Death)',
            subtitle:
                'Trả lời liên tiếp không giới hạn từ đã học — sai đúng 1 câu là dừng ngay! '
                'Từ sai tự đẩy vào mục Từ hay sai.',
            buttonLabel: isOpen
                ? 'Vào thi Sinh Tồn ($_tier)'
                : 'Khóa (Mở Thứ 7 – CN)',
            enabled: isOpen,
            onPressed: _startSuddenDeath,
          ),

          if (_sprintLb.isNotEmpty || _sdLb.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Bảng xếp hạng Bảng $_tier (${_window.weekendId})',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            for (final entry in _sprintLb.take(5))
              ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 15,
                  child: Text('#${entry.rank}'),
                ),
                title: Text(entry.displayName),
                trailing: Text(
                  '${entry.accuracyPct.round()}% · ${(entry.durationMs / 1000).toStringAsFixed(1)}s',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ContestModeCard extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final bool enabled;
  final VoidCallback onPressed;

  const _ContestModeCard({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: accentColor, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                backgroundColor: enabled ? accentColor : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: enabled ? onPressed : null,
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
