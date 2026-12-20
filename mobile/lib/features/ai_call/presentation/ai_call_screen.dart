import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../../../data/remote/supabase_auth_service.dart';
import '../../feedback/data/feedback_queue_repository.dart';
import '../../gamification/data/gamification_engine.dart';
import '../../gamification/domain/gamification_config.dart';
import '../../onboarding/presentation/beta_auth_step.dart';
import '../../profile/data/user_profile_repository.dart';
import '../../vocabulary/data/vocab_repository.dart';
import '../../vocabulary/domain/vocab_srs.dart';
import '../data/ai_call_service.dart';
import '../data/ptt_audio_controller.dart';
import '../data/remote_ai_call_service.dart';
import 'avatar_2d_widget.dart';
import 'studio_avatar_stage.dart';

/// Interactive 1-way 2D AI Call screen (PRD M5) — zero-cost Mock Mode + offline
/// `flutter_tts` voice + smooth `idle ↔ speaking` lip-sync + `Learning Mode` /
/// `Companion Mode`.
///
/// Camera is NEVER used. Conversation transcripts are NEVER stored.
class AiCallScreen extends StatefulWidget {
  final LingoCharacter character;
  final VocabRepository? vocabRepository;
  final VocabAudioService? audioService;
  final AiCallService? aiCallService;

  /// Local storage for Learning Mode post-call reports. When `null`, a
  /// default SQLite repository is created. Companion Mode NEVER writes.
  final SqliteUserProfileRepository? profileRepository;
  final GamificationEngine? gamificationEngine;
  final AiCallMode initialMode;
  final SubtitleMode initialSubtitleMode;

  /// Optional scenario title (from `Mini Situations`) shown as context banner.
  final String? scenarioTitleVi;

  /// Optional seed words (from `Quick Daily Session` or `Mini Situations`)
  /// woven directly into the `Learning Mode` call.
  final List<VocabItem>? initialWords;

  const AiCallScreen({
    super.key,
    required this.character,
    this.vocabRepository,
    this.audioService,
    this.aiCallService,
    this.profileRepository,
    this.gamificationEngine,
    this.initialMode = AiCallMode.learning,
    this.initialSubtitleMode = SubtitleMode.bilingual,
    this.scenarioTitleVi,
    this.initialWords,
  });

  @override
  State<AiCallScreen> createState() => _AiCallScreenState();
}

class _AiCallScreenState extends State<AiCallScreen> {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  late final AiCallService _callService;
  late final SqliteUserProfileRepository _profileRepo;
  late final bool _ownsProfileRepo;

  DateTime? _callStartedAt;
  final List<String> _correctionHintsVi = [];

  late AiCallMode _mode;
  late SubtitleMode _subtitleMode;
  CallSpeechSpeed _speed = CallSpeechSpeed.normal100;

  String? _sessionId;
  AiCallTurn? _currentTurn;
  final List<VocabItem> _savedWords = [];

  AvatarEmotion _emotion = AvatarEmotion.idle;
  bool _mouthOpen = false;
  bool _isSpeaking = false;
  bool _isBusy = false;
  String? _errorMessageVi;
  bool _needsAuthSignIn = false;
  bool _showRexVoiceTip = false;
  bool _rexVoiceTipDismissed = false;
  int _lastAwardedXp = 0;

  Timer? _lipSyncTimer;
  Timer? _lipSyncStopTimer;
  Timer? _subtitleTimer;
  double _subtitleProgress = 1.0;
  late final PttController _pttController;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _callService = widget.aiCallService ?? MockAiCallService();
    _ownsProfileRepo = widget.profileRepository == null;
    _profileRepo = widget.profileRepository ?? SqliteUserProfileRepository();
    _mode = widget.initialMode;
    _subtitleMode = widget.initialSubtitleMode;
    _pttController = PttController(
      onAutoStop: (bytes) async {
        await _handlePushToTalk(audioBytes: bytes);
        if (mounted) _pttController.setIdle();
      },
    )..addListener(() {
        if (mounted) setState(() {});
      });
    _startSession(_mode);
  }

  @override
  void dispose() {
    _pttController.dispose();
    _stopLipSync();
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    if (_ownsProfileRepo) {
      _profileRepo.closeInternal();
    }
    super.dispose();
  }

  void _stopLipSync() {
    _lipSyncTimer?.cancel();
    _lipSyncTimer = null;
    _lipSyncStopTimer?.cancel();
    _lipSyncStopTimer = null;
    _subtitleTimer?.cancel();
    _subtitleTimer = null;
  }

  String _revealWords(String text, double progress) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || progress >= 0.99) return trimmed;
    final words = trimmed.split(RegExp(r'\s+'));
    final count = (words.length * progress).ceil().clamp(1, words.length);
    return words.take(count).join(' ');
  }

  Future<void> _startSession(AiCallMode mode) async {
    _stopLipSync();
    await _audio.stop();
    if (!mounted) return;
    setState(() {
      _mode = mode;
      _isBusy = true;
      _errorMessageVi = null;
      _mouthOpen = false;
      _isSpeaking = false;
      _emotion = AvatarEmotion.thinking;
    });

    List<VocabItem> recentWords = const [];
    if (mode == AiCallMode.learning) {
      if (widget.initialWords != null && widget.initialWords!.isNotEmpty) {
        recentWords = widget.initialWords!.take(8).toList();
      } else if (widget.vocabRepository != null) {
        try {
          // Combine SRS due/weak words + recently learned words (5-8 academic
          // items only; never personal data) for direct bilingual voice drills.
          final due = await widget.vocabRepository!.dueForReview();
          final recent =
              await widget.vocabRepository!.recentlyLearnedWords(limit: 8);
          final seen = <String>{};
          final combined = <VocabItem>[];
          for (final w in [...due, ...recent]) {
            if (seen.add(w.id)) {
              combined.add(w);
              if (combined.length >= 8) break;
            }
          }
          recentWords = combined;
        } catch (_) {
          recentWords = const [];
        }
      }
    }
    _callStartedAt = DateTime.now();
    if (mode == AiCallMode.learning) {
      _correctionHintsVi.clear();
    }

    try {
      final service = _callService;
      if (service is RemoteAiCallService &&
          !await service.apiClient.hasAuthenticatedSession()) {
        _handleCallError(
          'Bạn cần đăng nhập tài khoản để dùng Gọi AI trực tuyến. '
          'Bấm "Đăng nhập ngay" bên dưới hoặc tiếp tục học từ vựng offline nhé!',
          needsAuth: true,
        );
        return;
      }
      final session = await service.startSession(
        character: widget.character,
        mode: mode,
        recentWords: recentWords,
      );
      if (!mounted) return;
      _needsAuthSignIn = false;
      _sessionId = session.sessionId;
      await _presentTurn(session.openingTurn);
    } on QuotaExceededException catch (e) {
      _handleCallError(e.messageVi);
    } on NetworkException catch (e) {
      _handleCallError(
        e.statusCode == 401
            ? 'Phiên đăng nhập đã hết hạn hoặc bạn chưa đăng nhập. '
                'Hãy đăng nhập để tiếp tục Gọi AI trực tuyến nhé!'
            : e.messageVi,
        needsAuth: e.statusCode == 401,
      );
    } catch (_) {
      _handleCallError(
        'Không thể bắt đầu cuộc gọi AI lúc này. '
        'Bạn vẫn có thể học từ vựng và ôn Flashcard offline nhé!',
      );
    }
  }

  void _handleCallError(String messageVi, {bool needsAuth = false}) {
    if (!mounted) return;
    _stopLipSync();
    setState(() {
      _isBusy = false;
      _isSpeaking = false;
      _mouthOpen = false;
      _emotion = AvatarEmotion.confused;
      _errorMessageVi = messageVi;
      _needsAuthSignIn = needsAuth;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(messageVi)));
  }

  Future<void> _openSupabaseSignIn() async {
    final authService = SupabaseAuthService();
    final remoteClient = _callService is RemoteAiCallService
        ? _callService.apiClient
        : null;
    final signedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Đăng nhập tài khoản')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: BetaAuthStep(
                authService: authService,
                backendApiClient: remoteClient,
                onAuthenticated: (_) => Navigator.of(ctx).pop(true),
              ),
            ),
          ),
        ),
      ),
    );
    authService.dispose();
    if (signedIn == true && mounted) {
      setState(() {
        _needsAuthSignIn = false;
        _errorMessageVi = null;
      });
      await _startSession(_mode);
    }
  }

  Future<void> _reportAiResponse() async {
    LingoHaptics.selection();
    final reasons = <String>[
      'Nội dung không phù hợp / nhạy cảm',
      'Sai kiến thức hoặc dịch sai',
      'Lỗi giọng đọc / phát âm',
    ];
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Báo cáo phản hồi AI'),
        children: [
          for (final r in reasons)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(r),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(r),
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy', style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;

    // Google Play AI safety report: sends ONLY report reason + safe UI metadata,
    // NEVER sends full call transcript.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final message = '[AI_REPORT:${widget.character.code}] $selected';
    var queued = false;
    final service = _callService;
    if (service is RemoteAiCallService &&
        await service.apiClient.hasAuthenticatedSession()) {
      try {
        await service.apiClient.submitFeedback(
          category: 'bug',
          message: message,
          screenName: 'AiCall',
          appVersion: '0.1.0',
          themeMode: isDark ? 'dark' : 'light',
        );
      } catch (_) {
        queued = true;
      }
    } else {
      queued = true;
    }
    if (queued) {
      final fq = FeedbackQueueRepository();
      try {
        await fq.enqueue(QueuedFeedbackItem(
          category: 'bug',
          message: message,
          screenName: 'AiCall',
          appVersion: '0.1.0',
          themeMode: isDark ? 'dark' : 'light',
          createdAt: DateTime.now(),
        ));
      } finally {
        await fq.close();
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đã ghi nhận báo cáo phản hồi AI. Cảm ơn bạn!'),
        ),
      );
  }

  Future<void> _presentTurn(AiCallTurn turn) async {
    if (!mounted) return;
    setState(() {
      _currentTurn = turn;
      _emotion = turn.emotion;
      _isBusy = false;
    });
    if (_mode == AiCallMode.learning && turn.suggestedVocab != null) {
      await _autoSaveSuggestedWord(turn.suggestedVocab!);
    }
    await _speakCurrentReply();
  }

  Future<void> _autoSaveSuggestedWord(VocabItem item) async {
    if (_mode != AiCallMode.learning) return;
    if (widget.vocabRepository != null) {
      // Preserve existing SRS progress if the word is already in the library.
      final existing = await widget.vocabRepository!.stateFor(item.id);
      if (existing.status == VocabStatus.new_) {
        await widget.vocabRepository!.saveSuggestedWord(item);
      }
    }
    if (!mounted) return;
    setState(() {
      if (!_savedWords.any((w) => w.uniqueKey == item.uniqueKey)) {
        _savedWords.add(item);
      }
    });
  }

  Future<void> _speakCurrentReply() async {
    final turn = _currentTurn;
    if (turn == null || !mounted) return;

    _stopLipSync();
    final isConfused = turn.emotion == AvatarEmotion.confused;

    setState(() {
      _isSpeaking = true;
      _mouthOpen = !isConfused;
    });

    // Smooth ~200ms idle <-> speaking lip-sync while TTS is playing.
    if (!isConfused) {
      _lipSyncTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        setState(() => _mouthOpen = !_mouthOpen);
      });
    }

    final wordCount = (turn.replyEn.trim().split(RegExp(r'\s+')).length +
            turn.replyVi.trim().split(RegExp(r'\s+')).length)
        .clamp(4, 48);
    final estimatedMs =
        ((wordCount * 240) / _speed.multiplier).round().clamp(1200, 9500);
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    setState(() => _subtitleProgress = reduceMotion ? 1.0 : 0.08);
    if (!reduceMotion) {
      final startedMs = DateTime.now().millisecondsSinceEpoch;
      _subtitleTimer = Timer.periodic(const Duration(milliseconds: 90), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        final elapsed = DateTime.now().millisecondsSinceEpoch - startedMs;
        final next = (elapsed / estimatedMs).clamp(0.08, 1.0);
        setState(() => _subtitleProgress = next);
        if (next >= 1.0) t.cancel();
      });
    }
    _lipSyncStopTimer = Timer(Duration(milliseconds: estimatedMs), () {
      _stopLipSync();
      if (!mounted) return;
      setState(() {
        _mouthOpen = false;
        _isSpeaking = false;
        _subtitleProgress = 1.0;
      });
    });

    // Bilingual Female (Milo, pitch 1.12, rate 0.44) vs Male (Rex, pitch 0.74,
    // rate 0.48) playback: speaks Vietnamese (`vi-VN`) followed by native English (`en-US`).
    final result = await _audio.speakBilingual(
      textVi: _subtitleMode == SubtitleMode.english ? null : turn.replyVi,
      textEn: turn.replyEn,
      isMaleVoice: widget.character == LingoCharacter.rex,
      speedMultiplier: _speed.multiplier,
    );
    if (mounted &&
        widget.character == LingoCharacter.rex &&
        !_rexVoiceTipDismissed &&
        _audio is FlutterTtsVocabAudioService &&
        _audio.lastRexUsedFallbackVoice) {
      setState(() => _showRexVoiceTip = true);
    }
    if (!result.ok && mounted) {
      _stopLipSync();
      setState(() {
        _mouthOpen = false;
        _isSpeaking = false;
      });
      if (result.errorMessageVi != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(result.errorMessageVi!)));
      }
    }
  }

  Future<void> _toggleMicButton() async {
    if (_isBusy || _sessionId == null) return;
    await HapticFeedback.mediumImpact();
    if (!_pttController.isRecording) {
      _stopLipSync();
      await _audio.stop();
      final started = await _pttController.startRecording();
      if (!started && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Cần quyền Micro (RECORD_AUDIO) để thu âm tiếng Anh. '
                'Hãy cấp quyền trong Cài đặt rồi thử lại nhé.',
              ),
            ),
          );
      }
    } else {
      final bytes = await _pttController.stopAndCollect();
      await _handlePushToTalk(audioBytes: bytes);
      if (mounted) _pttController.setIdle();
    }
  }

  Future<void> _handlePushToTalk({Uint8List? audioBytes}) async {
    final sessionId = _sessionId;
    if (sessionId == null || _isBusy) return;

    _stopLipSync();
    await _audio.stop();
    if (!mounted) return;

    setState(() {
      _isBusy = true;
      _errorMessageVi = null;
      _isSpeaking = false;
      _mouthOpen = false;
      _emotion = AvatarEmotion.listening;
    });

    try {
      // Turn dispatch: real multipart WAV audio to FastAPI `/v1/call/turn`
      // when connected to remote backend, or bilingual Mock drill offline.
      final service = _callService;
      final AiCallTurn nextTurn;
      if (service is RemoteAiCallService &&
          audioBytes != null &&
          audioBytes.isNotEmpty) {
        nextTurn = await service.sendAudioTurn(
          sessionId: sessionId,
          audioBytes: audioBytes,
          filename: 'turn.wav',
        );
      } else {
        nextTurn = await service.sendTurn(sessionId: sessionId);
      }
      if (!mounted) return;
      final hint = nextTurn.correctionHintVi;
      if (hint != null && _mode == AiCallMode.learning) {
        _correctionHintsVi.add(hint);
      }
      await _presentTurn(nextTurn);
    } on QuotaExceededException catch (e) {
      _handleCallError(e.messageVi);
    } on NetworkException catch (e) {
      _handleCallError(
        e.statusCode == 401
            ? 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại để tiếp tục Gọi AI!'
            : e.messageVi,
        needsAuth: e.statusCode == 401,
      );
    } catch (_) {
      _handleCallError(
        'Kết nối tới máy chủ AI bị gián đoạn. '
        'Bạn có thể thử lại hoặc quay về học từ vựng offline nhé!',
      );
    }
  }

  Future<void> _endCall() async {
    _stopLipSync();
    await _audio.stop();
    if (!mounted) return;

    final sessionId = _sessionId;
    _sessionId = null;
    PostCallReport? report;
    if (sessionId != null) {
      try {
        report = await _callService.endSession(
          sessionId: sessionId,
          savedWords: List.unmodifiable(_savedWords),
        );
      } catch (_) {
        // Network error when committing call end must never block exiting.
      }
    }

    // Persist numeric lifetime speaking duration (no transcripts/PII).
    final startedAt = _callStartedAt ?? DateTime.now();
    final elapsedSec = report != null && report.durationSeconds > 0
        ? report.durationSeconds
        : DateTime.now().difference(startedAt).inSeconds.clamp(0, 3600);
    if (elapsedSec > 0) {
      try {
        final curProfile = await _profileRepo.loadProfile();
        await _profileRepo.writeValues({
          'total_ai_call_seconds':
              (curProfile.totalAiCallSeconds + elapsedSec).toString(),
        });
      } catch (_) {}
    }

    // Award +15 XP (`ai_call_complete`, max 2/day) when valid (>=30s & >=2 turns)
    // for BOTH Learning & Companion Mode (Companion still stores 0 reports).
    _lastAwardedXp = 0;
    final turnsCompleted = report?.turnsCompleted ?? 0;
    if (widget.gamificationEngine != null &&
        elapsedSec >= GamificationConfig.aiCallMinDurationSeconds &&
        turnsCompleted >= GamificationConfig.aiCallMinUserTurns) {
      try {
        final res = await widget.gamificationEngine!.processEvent(
          LearningEvent(
            eventId: widget.gamificationEngine!.generateEventId(
              GamificationActivityType.aiCallComplete,
              sourceId: _sessionId ?? 'call',
            ),
            activityType: GamificationActivityType.aiCallComplete,
            sourceId: _sessionId,
            metadata: {
              'duration_seconds': elapsedSec,
              'user_turns': turnsCompleted,
            },
          ),
        );
        _lastAwardedXp = res.xpAwarded;
      } catch (_) {}
    }

    // Persist the post-call report ONLY for Learning Mode. Companion Mode
    // stores absolutely nothing (Vocabulary-Only Memory).
    if (report != null && _mode == AiCallMode.learning) {
      try {
        final started = _callStartedAt ?? DateTime.now();
        final createdAt = DateTime.now();
        await _profileRepo.saveReport(LocalPostCallReport(
          characterCode:
              widget.character == LingoCharacter.milo ? 'bunny_gentle' : 'fox_strict',
          durationSeconds: report.durationSeconds < 1
              ? createdAt.difference(started).inSeconds.clamp(1, 1 << 31)
              : report.durationSeconds,
          suggestionsJson: {
            'strength_vi': report.strengthVi,
            'tip_vi': report.tipVi,
            'turns_completed': report.turnsCompleted,
            'practiced_words': report.practicedWords,
            'correction_hints_vi': List<String>.unmodifiable(_correctionHintsVi),
          },
          savedWordsJson:
              report.savedWords.map((w) => w.word).toList(growable: false),
          createdAt: createdAt,
          expiresAt: createdAt
              .add(Duration(days: _profileRepo.retentionDays)),
        ));
        await _profileRepo.markAiCallCompleted();
      } catch (_) {
        // Local persistence must never block ending the call.
      }
    }
    _correctionHintsVi.clear();
    _callStartedAt = null;
    if (!mounted) return;

    if (report != null) {
      await _showPostCallReport(report);
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _showPostCallReport(PostCallReport report) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Báo cáo sau cuộc gọi · ${report.character.displayName}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  'Thời lượng: ${report.durationSeconds} giây  ·  '
                  'Số lượt nói: ${report.turnsCompleted}',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                if (_lastAwardedXp > 0) ...[
                  const SizedBox(height: 10),
                  Chip(
                    avatar: const Icon(
                      Icons.local_fire_department_rounded,
                      color: LingoColors.streakAmber,
                    ),
                    label: Text(
                      '+$_lastAwardedXp XP · Đã ghi nhận vào Chuỗi ngày học 🔥',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Từ đã luyện: ${report.practicedWords.join(', ')}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600),
                ),
                if (report.savedWords.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: LingoColors.successDark,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Từ mới (${report.savedWords.map((w) => w.word).join(', ')}) — Đã tự động lưu vào Học tập',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const Divider(height: 24),
                Text(report.strengthVi, style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 8),
                Text(
                  report.tipVi,
                  style: TextStyle(
                    fontSize: 15,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Hoàn tất'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final turn = _currentTurn;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mutedColor = colors.onSurfaceVariant;
    final teacherTitle = widget.character == LingoCharacter.rex
        ? 'Thầy Rex'
        : 'Cô Milo';
    final statusLabel = _pttController.isRecording
        ? 'Đang nghe… (${_pttController.elapsedSeconds}s/${PttController.maxSeconds}s)'
        : _isSpeaking
            ? '$teacherTitle đang nói…'
            : _isBusy
                ? 'Đang suy nghĩ…'
                : 'Sẵn sàng 1-1';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.scenarioTitleVi != null
                  ? '$teacherTitle · ${widget.scenarioTitleVi}'
                  : teacherTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              '$statusLabel  •  10p / 3 lượt',
              style: theme.textTheme.labelSmall?.copyWith(
                color: (_pttController.isRecording || _isSpeaking)
                    ? LingoColors.indigoBright
                    : mutedColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              final next = _mode == AiCallMode.learning
                  ? AiCallMode.companion
                  : AiCallMode.learning;
              _startSession(next);
            },
            child: Text(
              _mode == AiCallMode.learning ? 'Học tập' : 'Trò chuyện',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.flag_outlined, size: 20),
            onPressed: _reportAiResponse,
            tooltip: 'Báo cáo phản hồi AI',
          ),
          IconButton(
            icon: const Icon(Icons.call_end_rounded, color: Colors.red),
            onPressed: _endCall,
            tooltip: 'Kết thúc cuộc gọi',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_showRexVoiceTip && !_rexVoiceTipDismissed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: LingoColors.streakAmber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: LingoColors.streakAmber.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.record_voice_over_rounded,
                        size: 16,
                        color: LingoColors.streakAmber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Máy chưa có giọng nam vi-VN — đang hạ pitch 0.65 cho Rex.',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            PlatformMicRecorder.openAndroidTtsSettings(),
                        child: const Text('Cài TTS'),
                      ),
                      IconButton(
                        tooltip: 'Đóng',
                        iconSize: 16,
                        onPressed: () => setState(() {
                          _rexVoiceTipDismissed = true;
                          _showRexVoiceTip = false;
                        }),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
              ),

            // ── ZONE 2 (CENTER): Full-focus 1-on-1 Teacher Stage ──────────
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StudioAvatarStage(
                        character: widget.character,
                        emotion: _emotion,
                        mouthOpen: _mouthOpen,
                        isListening: _pttController.isRecording ||
                            _emotion == AvatarEmotion.listening,
                        isSpeaking: _isSpeaking,
                        avatarSize: 224,
                        amplitude: _pttController.amplitude,
                      ),
                      if (_errorMessageVi != null) ...[
                        const SizedBox(height: 14),
                        Card(
                          color: colors.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                Text(
                                  _errorMessageVi!,
                                  style: TextStyle(
                                    color: colors.onErrorContainer,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                if (_needsAuthSignIn) ...[
                                  const SizedBox(height: 10),
                                  FilledButton.icon(
                                    onPressed: _openSupabaseSignIn,
                                    icon: const Icon(Icons.login_rounded),
                                    label: const Text('Đăng nhập ngay'),
                                  ),
                                ] else if (_sessionId == null) ...[
                                  const SizedBox(height: 8),
                                  OutlinedButton(
                                    onPressed: () => _startSession(_mode),
                                    child: const Text('Thử lại'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            // ── ZONE 3 (BOTTOM): Live Progressive Bilingual Subtitles ─────
            if (turn != null && _subtitleMode != SubtitleMode.off)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Container(
                  key: const ValueKey('ai_call_live_subtitles'),
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: theme.brightness == Brightness.dark ? 0.52 : 0.72,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _revealWords(turn.replyEn, _subtitleProgress),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.3,
                              ),
                            ),
                            if (turn.replyVi.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                _revealWords(turn.replyVi, _subtitleProgress),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: mutedColor,
                                  fontSize: 13.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Nghe lại',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.volume_up_rounded, size: 20),
                            onPressed: () {
                              LingoHaptics.selection();
                              setState(() => _speed = CallSpeechSpeed.normal100);
                              _speakCurrentReply();
                            },
                          ),
                          IconButton(
                            tooltip: 'Nghe chậm',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.slow_motion_video, size: 19),
                            onPressed: () {
                              LingoHaptics.selection();
                              setState(() => _speed = CallSpeechSpeed.slow075);
                              _speakCurrentReply();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // LEFT: Cancel recording (or End call when idle)
                  if (_pttController.isRecording)
                    SizedBox(
                      width: 96,
                      child: OutlinedButton.icon(
                        key: const ValueKey('ai_call_ptt_cancel_button'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () async {
                          LingoHaptics.light();
                          await _pttController.cancelRecording();
                        },
                        icon: const Icon(Icons.close_rounded, size: 20),
                        label: const Text('Hủy'),
                      ),
                    )
                  else
                    SizedBox(
                      width: 96,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          foregroundColor: Colors.red.shade600,
                          side: BorderSide(color: Colors.red.shade300),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: _endCall,
                        icon: const Icon(Icons.call_end_rounded, size: 20),
                        label: const Text('Tắt'),
                      ),
                    ),

                  // CENTER: Large Circular Micro Button with live amplitude halo
                  RepaintBoundary(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 110),
                          width: _pttController.isRecording
                              ? 86 + (_pttController.amplitude * 22)
                              : 84,
                          height: _pttController.isRecording
                              ? 86 + (_pttController.amplitude * 22)
                              : 84,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: (_pttController.isRecording
                                    ? LingoColors.freezeIce
                                    : LingoColors.indigoBright)
                                .withValues(
                              alpha: _pttController.isRecording
                                  ? (0.18 + _pttController.amplitude * 0.25)
                                  : 0.12,
                            ),
                          ),
                          child: SizedBox(
                            width: 74,
                            height: 74,
                            child: Semantics(
                              button: true,
                              label: _pttController.isRecording
                                  ? 'Dừng thu và gửi câu tiếng Anh'
                                  : 'Bấm để nói tiếng Anh',
                              child: ElevatedButton(
                                key: const ValueKey('ai_call_ptt_button'),
                                style: ElevatedButton.styleFrom(
                                  shape: const CircleBorder(),
                                  padding: EdgeInsets.zero,
                                  backgroundColor: _pttController.isRecording
                                      ? Colors.orange.shade700
                                      : LingoColors.indigoBright,
                                  foregroundColor: Colors.white,
                                  elevation: _pttController.isRecording ? 8 : 4,
                                ),
                                onPressed: (_isBusy || _sessionId == null)
                                    ? null
                                    : _toggleMicButton,
                                child: Icon(
                                  _pttController.isRecording
                                      ? Icons.send_rounded
                                      : Icons.mic_rounded,
                                  size: 34,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _pttController.isRecording
                              ? 'Chạm để gửi (${_pttController.remainingSeconds}s)'
                              : _isBusy
                                  ? 'Đang xử lý…'
                                  : 'Chạm nói tiếng Anh',
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: _pttController.isRecording
                                    ? Colors.orange.shade700
                                    : mutedColor,
                              ),
                        ),
                      ],
                    ),
                  ),

                  // RIGHT: Symmetric spacer to keep central Micro dead-center
                  const SizedBox(width: 96),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
