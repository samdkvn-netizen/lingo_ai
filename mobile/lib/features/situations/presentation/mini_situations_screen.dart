import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../ai_call/data/ai_call_service.dart';
import '../../ai_call/presentation/ai_call_screen.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../profile/data/user_profile_repository.dart';
import '../../vocabulary/data/vocab_repository.dart';
import '../data/mini_situations.dart';

/// List screen for the 6 offline A1–A2 `Mini Situations` dialogues.
class MiniSituationsScreen extends StatelessWidget {
  final List<MiniSituation> situations;
  final VocabAudioService? audioService;
  final VocabRepository? vocabRepository;
  final AiCallService? aiCallService;
  final SqliteUserProfileRepository? profileRepository;
  final LingoCharacter defaultCharacter;

  const MiniSituationsScreen({
    super.key,
    this.situations = kMiniSituations,
    this.audioService,
    this.vocabRepository,
    this.aiCallService,
    this.profileRepository,
    this.defaultCharacter = LingoCharacter.milo,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Hội thoại tình huống (A1–A2)')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: situations.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final sit = situations[index];
          return Card(
            child: ListTile(
              key: ValueKey('situation_card_${sit.id}'),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: scheme.primaryContainer,
                child: Icon(sit.icon, color: scheme.onPrimaryContainer),
              ),
              title: Text(
                sit.titleVi,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${sit.subtitleVi} · ${sit.lines.length} câu mẫu',
                ),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SituationDetailScreen(
                    situation: sit,
                    audioService: audioService,
                    vocabRepository: vocabRepository,
                    aiCallService: aiCallService,
                    profileRepository: profileRepository,
                    defaultCharacter: defaultCharacter,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Bilingual chat-bubble view for a single `MiniSituation` with tap-to-speak,
/// "Nghe cả đoạn", and "Đóng vai ngay với Milo/Rex" CTA.
class SituationDetailScreen extends StatefulWidget {
  final MiniSituation situation;
  final VocabAudioService? audioService;
  final VocabRepository? vocabRepository;
  final AiCallService? aiCallService;
  final SqliteUserProfileRepository? profileRepository;
  final LingoCharacter defaultCharacter;

  const SituationDetailScreen({
    super.key,
    required this.situation,
    this.audioService,
    this.vocabRepository,
    this.aiCallService,
    this.profileRepository,
    this.defaultCharacter = LingoCharacter.milo,
  });

  @override
  State<SituationDetailScreen> createState() => _SituationDetailScreenState();
}

class _SituationDetailScreenState extends State<SituationDetailScreen> {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  int? _activeLineIndex;
  bool _playingAll = false;
  int _playGeneration = 0;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
  }

  @override
  void dispose() {
    _playGeneration++;
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  Future<void> _speakLine(int index) async {
    _playGeneration++;
    setState(() {
      _playingAll = false;
      _activeLineIndex = index;
    });
    final line = widget.situation.lines[index];
    await _audio.speakSentence(line.en);
  }

  Future<void> _togglePlayAll() async {
    if (_playingAll) {
      _playGeneration++;
      await _audio.stop();
      if (!mounted) return;
      setState(() {
        _playingAll = false;
        _activeLineIndex = null;
      });
      return;
    }

    final gen = ++_playGeneration;
    setState(() => _playingAll = true);
    final lines = widget.situation.lines;
    for (var i = 0; i < lines.length; i++) {
      if (!mounted || gen != _playGeneration) return;
      setState(() => _activeLineIndex = i);
      await _audio.speakSentence(lines[i].en);
      if (i + 1 < lines.length) {
        final words = lines[i].en.split(RegExp(r'\s+')).length;
        final pauseMs = (words * 340).clamp(1200, 3200);
        await Future<void>.delayed(Duration(milliseconds: pauseMs));
      }
    }
    if (!mounted || gen != _playGeneration) return;
    setState(() {
      _playingAll = false;
      _activeLineIndex = null;
    });
  }

  Future<void> _startRoleplay() async {
    _playGeneration++;
    await _audio.stop();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AiCallScreen(
          character: widget.defaultCharacter,
          vocabRepository: widget.vocabRepository,
          audioService: widget.audioService,
          aiCallService: widget.aiCallService,
          profileRepository: widget.profileRepository,
          initialMode: AiCallMode.learning,
          scenarioTitleVi: widget.situation.titleVi,
          initialWords: widget.situation.toSeedWords(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sit = widget.situation;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(sit.titleVi),
        actions: [
          TextButton.icon(
            onPressed: _togglePlayAll,
            icon: Icon(_playingAll ? Icons.stop_rounded : Icons.play_arrow_rounded),
            label: Text(_playingAll ? 'Dừng' : 'Nghe cả đoạn'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                itemCount: sit.lines.length,
                itemBuilder: (context, index) {
                  final line = sit.lines[index];
                  final isActive = _activeLineIndex == index;
                  final align = line.isLearner
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start;
                  final bg = line.isLearner
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerLow;
                  final fg = line.isLearner
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: align,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            line.speaker,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Material(
                          color: bg,
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            key: ValueKey('situation_line_$index'),
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _speakLine(index),
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 340),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: isActive
                                      ? scheme.primary
                                      : scheme.outlineVariant,
                                  width: isActive ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          line.en,
                                          style: TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: fg,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        Icons.volume_up_rounded,
                                        size: 20,
                                        color: fg.withValues(alpha: 0.8),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    line.vi,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: fg.withValues(alpha: 0.82),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (line.tipVi != null) ...[
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              line.tipVi!,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontStyle: FontStyle.italic,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton.icon(
                key: const ValueKey('situation_roleplay_cta'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 54),
                ),
                onPressed: _startRoleplay,
                icon: const Icon(Icons.video_call_rounded),
                label: Text(
                  'Đóng vai ngay với ${widget.defaultCharacter.displayName}',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
