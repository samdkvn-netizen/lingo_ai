import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/domain/gamification_config.dart';
import '../data/local_journal_repository.dart';
import '../domain/offline_sentence_corrector.dart';

/// "Nhật ký 1 câu tiếng Anh mỗi ngày" (1-Sentence Daily Journal):
/// - Stored 100% locally in SQLite (wiped on 2-step Account Delete).
/// - Uses Gemini 2.5 Flash via stateless `/v1/journal/correct` when online,
///   with automatic zero-cost A1-A2 offline fallback.
/// - Awards +10 XP once per day (respecting 120 XP/day cap & Streak 🔥).
class DailyJournalScreen extends StatefulWidget {
  final LingoCharacter character;
  final VocabAudioService? audioService;
  final BackendApiClient? backendApiClient;
  final GamificationEngine? gamificationEngine;
  final LocalJournalRepository? repository;
  final VoidCallback? onCompleted;

  const DailyJournalScreen({
    super.key,
    this.character = LingoCharacter.milo,
    this.audioService,
    this.backendApiClient,
    this.gamificationEngine,
    this.repository,
    this.onCompleted,
  });

  @override
  State<DailyJournalScreen> createState() => _DailyJournalScreenState();
}

class _DailyJournalScreenState extends State<DailyJournalScreen> {
  late final LocalJournalRepository _repo;
  late final bool _ownsRepo;
  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  final TextEditingController _input = TextEditingController();

  bool _submitting = false;
  JournalCorrectionResult? _latest;
  String? _latestOriginal;
  List<DailyJournalEntry> _history = const [];

  @override
  void initState() {
    super.initState();
    _ownsRepo = widget.repository == null;
    _repo = widget.repository ?? LocalJournalRepository();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _loadHistory();
  }

  @override
  void dispose() {
    _input.dispose();
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    if (_ownsRepo) {
      _repo.close();
    }
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final rows = await _repo.listRecent(limit: 30);
    if (mounted) setState(() => _history = rows);
  }

  String _todayIsoUtc7() {
    final local = DateTime.now().toUtc().add(const Duration(hours: 7));
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  Future<void> _submit() async {
    final text = _input.text.trim();
    if (text.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    LingoHaptics.medium();

    JournalCorrectionResult result;
    final api = widget.backendApiClient;
    if (api != null) {
      try {
        final data = await api.correctJournalSentence(
          sentence: text,
          characterCode: widget.character.code,
        );
        result = JournalCorrectionResult(
          correctedEn: (data['corrected_en'] as String? ?? text).trim(),
          explanationVi: (data['explanation_vi'] as String? ?? '').trim(),
          characterCommentVi:
              (data['character_comment_vi'] as String? ?? '').trim(),
          source: (data['source'] as String? ?? 'gemini').trim(),
        );
      } catch (_) {
        result = OfflineSentenceCorrector.correct(
          text,
          isRex: widget.character == LingoCharacter.rex,
        );
      }
    } else {
      result = OfflineSentenceCorrector.correct(
        text,
        isRex: widget.character == LingoCharacter.rex,
      );
    }

    final today = _todayIsoUtc7();
    await _repo.saveEntry(DailyJournalEntry(
      entryDate: today,
      originalEn: text,
      correctedEn: result.correctedEn,
      explanationVi: result.explanationVi,
      characterCode: widget.character.code,
      createdAt: DateTime.now(),
    ));

    // Award daily XP (idempotent once per day via deterministic eventId).
    final engine = widget.gamificationEngine;
    if (engine != null) {
      await engine.processEvent(LearningEvent(
        eventId: 'journal_daily_$today',
        activityType: GamificationActivityType.sentenceBuilder,
        sourceId: 'journal_$today',
      ));
      widget.onCompleted?.call();
    }

    _input.clear();
    await _loadHistory();
    if (!mounted) return;
    setState(() {
      _latestOriginal = text;
      _latest = result;
      _submitting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Nhật ký 1 câu mỗi ngày')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Avatar2DWidget(
                        character: widget.character,
                        emotion: AvatarEmotion.happy,
                        size: 46,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Hôm nay của bạn thế nào? Viết đúng 1 câu tiếng Anh ngắn thôi nhé!',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _input,
                    maxLines: 2,
                    maxLength: 200,
                    decoration: InputDecoration(
                      hintText: 'Ví dụ: Today I very tired but happy',
                      filled: true,
                      fillColor: colors.surfaceContainerHighest
                          .withValues(alpha: 0.4),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _submitting ? null : _submit,
                    icon: const Icon(Icons.auto_fix_high_rounded),
                    label: Text(
                      _submitting
                          ? 'Đang sửa câu…'
                          : 'Nhờ ${widget.character.displayName} sửa câu',
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_latest != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: LingoColors.successDark.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: LingoColors.successDark.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Câu tự nhiên hơn:',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: LingoColors.successDark,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _latest!.correctedEn,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Nghe câu chuẩn',
                        onPressed: () =>
                            _audio.speakSentence(_latest!.correctedEn),
                        icon: const Icon(Icons.volume_up_rounded),
                      ),
                    ],
                  ),
                  if (_latestOriginal != null)
                    Text(
                      'Bạn viết: "$_latestOriginal"',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(_latest!.explanationVi, style: theme.textTheme.bodyMedium),
                  if (_latest!.characterCommentVi.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${widget.character.displayName}: "${_latest!.characterCommentVi}"',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'Lịch sử 30 ngày gần nhất (${_history.length} câu · Lưu riêng trên máy)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (_history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'Chưa có dòng nhật ký nào. Viết câu đầu tiên để nhìn lại sự tiến bộ sau 1 tháng nhé!',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final e in _history)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    e.correctedEn,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text('${e.entryDate} · ${e.explanationVi}'),
                  trailing: IconButton(
                    tooltip: 'Nghe lại',
                    icon: const Icon(Icons.volume_up_rounded, size: 20),
                    onPressed: () => _audio.speakSentence(e.correctedEn),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
