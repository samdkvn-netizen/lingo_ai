import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/character_voice_lines.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../profile/data/user_profile_repository.dart';
import '../../vocabulary/data/vocab_repository.dart';
import '../../vocabulary/domain/vocab_srs.dart';
import '../data/ai_call_service.dart';
import 'ai_call_screen.dart';
import 'avatar_2d_widget.dart';

/// Quick 3-second context options for Pre-call Lobby.
enum PreCallTopic {
  voiceDrill('Dò bài từ & câu đã học', 'Milo/Rex dò 5–8 từ vừa học & ghép câu (tự cập nhật SRS)', Icons.record_voice_over_outlined),
  freeTalk('Nói tự do', 'Trò chuyện thoải mái chủ đề bạn thích', Icons.chat_bubble_outline),
  coffee('Gọi cà phê', 'Đặt đồ uống & thanh toán cơ bản', Icons.local_cafe_outlined),
  selfIntro('Giới thiệu bản thân', 'Tên, công việc, sở thích hàng ngày', Icons.badge_outlined);

  final String titleVi;
  final String subtitleVi;
  final IconData icon;
  const PreCallTopic(this.titleVi, this.subtitleVi, this.icon);
}

/// Shows the 3-second Pre-call Lobby as a modal BottomSheet (used from Home CTA).
Future<void> showPreCallLobbySheet({
  required BuildContext context,
  required VocabRepository vocabRepository,
  required VocabAudioService audioService,
  required AiCallService aiCallService,
  SqliteUserProfileRepository? profileRepository,
  GamificationEngine? gamificationEngine,
  BackendApiClient? backendApiClient,
  LingoCharacter initialCharacter = LingoCharacter.milo,
  VoidCallback? onCallCompleted,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: PreCallLobbyView(
          vocabRepository: vocabRepository,
          audioService: audioService,
          aiCallService: aiCallService,
          profileRepository: profileRepository,
          gamificationEngine: gamificationEngine,
          backendApiClient: backendApiClient,
          initialCharacter: initialCharacter,
          isBottomSheet: true,
          onCallCompleted: onCallCompleted,
        ),
      ),
    ),
  );
}

/// 3-second Pre-call Lobby used both as Tab 3 ("Gọi AI") and inside the Home
/// BottomSheet. Lets learners pick Milo/Rex, Learning/Companion mode, and
/// 1 of 4 quick contexts before starting a 1-way 2D voice call.
class PreCallLobbyView extends StatefulWidget {
  final VocabRepository vocabRepository;
  final VocabAudioService audioService;
  final AiCallService aiCallService;
  final SqliteUserProfileRepository? profileRepository;
  final GamificationEngine? gamificationEngine;
  final BackendApiClient? backendApiClient;
  final LingoCharacter initialCharacter;
  final bool isBottomSheet;
  final VoidCallback? onCallCompleted;

  const PreCallLobbyView({
    super.key,
    required this.vocabRepository,
    required this.audioService,
    required this.aiCallService,
    this.profileRepository,
    this.gamificationEngine,
    this.backendApiClient,
    this.initialCharacter = LingoCharacter.milo,
    this.isBottomSheet = false,
    this.onCallCompleted,
  });

  @override
  State<PreCallLobbyView> createState() => _PreCallLobbyViewState();
}

class _PreCallLobbyViewState extends State<PreCallLobbyView> {
  late LingoCharacter _character;
  AiCallMode _mode = AiCallMode.learning;
  PreCallTopic _topic = PreCallTopic.voiceDrill;
  RexRoastLevel _rexLevel = RexRoastLevel.moderate;
  QuotaStatus? _quota;
  List<VocabItem> _drillWords = const [];

  @override
  void initState() {
    super.initState();
    _character = widget.initialCharacter;
    _loadContextData();
  }

  Future<void> _loadContextData() async {
    try {
      final pack = await widget.vocabRepository.loadPack();
      final recent = await widget.vocabRepository.recentlyLearnedWords(limit: 8);
      final drill = <VocabItem>[];
      final seen = <String>{};
      for (final w in pack) {
        final s = await widget.vocabRepository.stateFor(w.id);
        if (s.status != VocabStatus.new_ &&
            (s.easeFactor < 2.3 || s.status == VocabStatus.reviewDue)) {
          if (seen.add(w.id)) drill.add(w);
        }
      }
      for (final w in recent) {
        if (drill.length >= 8) break;
        if (seen.add(w.id)) drill.add(w);
      }
      QuotaStatus? q;
      if (widget.backendApiClient != null) {
        try {
          q = await widget.backendApiClient!.getQuotaStatus();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _drillWords = drill.take(8).toList();
        _quota = q;
      });
    } catch (_) {}
  }

  Future<void> _startCall() async {
    LingoHaptics.medium();
    final nav = Navigator.of(context);
    if (widget.isBottomSheet) {
      nav.pop();
    }
    await nav.push(
      MaterialPageRoute(
        builder: (_) => AiCallScreen(
          character: _character,
          vocabRepository: widget.vocabRepository,
          audioService: widget.audioService,
          aiCallService: widget.aiCallService,
          profileRepository: widget.profileRepository,
          gamificationEngine: widget.gamificationEngine,
          initialMode: _mode,
          scenarioTitleVi: _topic.titleVi,
          initialWords: _topic == PreCallTopic.voiceDrill && _drillWords.isNotEmpty
              ? _drillWords
              : null,
        ),
      ),
    );
    widget.onCallCompleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quotaText = _quota != null
        ? _quota!.summaryVi
        : 'Gói Free: 10 phút / 3 cuộc gọi mỗi ngày · Không mở camera';

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Quota summary banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(Icons.videocam_off_outlined,
                  size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  quotaText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 1. Character picker (Milo / Rex)
        Text(
          '1. Chọn bạn đồng hành',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _CharacterPickCard(
                character: LingoCharacter.milo,
                title: 'Milo',
                subtitle: 'Hiền lành, ấm áp',
                selected: _character == LingoCharacter.milo,
                onTap: () {
                  LingoHaptics.selection();
                  setState(() => _character = LingoCharacter.milo);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CharacterPickCard(
                character: LingoCharacter.rex,
                title: 'Rex',
                subtitle: 'Ngầu, cà khịa có gu',
                selected: _character == LingoCharacter.rex,
                onTap: () {
                  LingoHaptics.selection();
                  setState(() => _character = LingoCharacter.rex);
                },
              ),
            ),
          ],
        ),
        if (_character == LingoCharacter.rex) ...[
          const SizedBox(height: 10),
          SegmentedButton<RexRoastLevel>(
            segments: [
              ButtonSegment(
                value: RexRoastLevel.moderate,
                label: Text(RexRoastLevel.moderate.labelVi),
              ),
              ButtonSegment(
                value: RexRoastLevel.maxRoast,
                label: Text(RexRoastLevel.maxRoast.labelVi),
              ),
            ],
            selected: {_rexLevel},
            onSelectionChanged: (s) async {
              LingoHaptics.selection();
              setState(() => _rexLevel = s.first);
              await widget.profileRepository?.writeValues({
                'rex_roast_level': s.first.code,
              });
            },
          ),
        ],
        const SizedBox(height: 14),

        // 2. Mode selector
        Text(
          '2. Chế độ cuộc gọi',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        SegmentedButton<AiCallMode>(
          segments: const [
            ButtonSegment(
              value: AiCallMode.learning,
              icon: Icon(Icons.school_outlined, size: 18),
              label: Text('Học tập'),
            ),
            ButtonSegment(
              value: AiCallMode.companion,
              icon: Icon(Icons.favorite_outline, size: 18),
              label: Text('Trò chuyện'),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (s) {
            LingoHaptics.selection();
            setState(() => _mode = s.first);
          },
        ),
        const SizedBox(height: 6),
        Text(
          _mode == AiCallMode.learning
              ? 'Sửa lỗi nhẹ + Báo cáo lưu cục bộ 14 ngày + Lưu từ vào SRS.'
              : 'Tâm sự thoải mái, tắt cuộc gọi là xóa sạch không lưu báo cáo.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 14),

        // 3. Quick Context picker
        Text(
          '3. Bối cảnh nhanh',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final topic in PreCallTopic.values)
              ChoiceChip(
                avatar: Icon(topic.icon, size: 17),
                label: Text(
                  topic == PreCallTopic.voiceDrill && _drillWords.isNotEmpty
                      ? '${topic.titleVi} (${_drillWords.length})'
                      : topic.titleVi,
                ),
                selected: _topic == topic,
                onSelected: (_) {
                  LingoHaptics.selection();
                  setState(() => _topic = topic);
                },
              ),
          ],
        ),
        const SizedBox(height: 18),

        LingoPressable(
          onTap: _startCall,
          child: FilledButton.icon(
            key: const ValueKey('pre_call_start_button'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, LingoSpacing.primaryCtaHeight),
            ),
            onPressed: _startCall,
            icon: const Icon(Icons.call_rounded),
            label: Text('Bắt đầu gọi với ${_character.displayName}'),
          ),
        ),
      ],
    );

    if (widget.isBottomSheet) return content;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
      children: [content],
    );
  }
}

class _CharacterPickCard extends StatelessWidget {
  final LingoCharacter character;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _CharacterPickCard({
    required this.character,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LingoPressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.4)
              : theme.cardTheme.color,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Avatar2DWidget(character: character, size: 74),
            const SizedBox(height: 8),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
