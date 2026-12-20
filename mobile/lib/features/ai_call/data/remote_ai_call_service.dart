import '../../../data/remote/backend_api_client.dart';
import '../../vocabulary/domain/vocab_srs.dart';
import '../presentation/avatar_2d_widget.dart';
import 'ai_call_service.dart';

class _RemoteSessionState {
  final LingoCharacter character;
  final AiCallMode mode;
  final DateTime startedAt;
  final List<String> targetWords;
  int turnsCompleted = 0;

  /// Ephemeral academic error tags for `Learning Mode` ONLY.
  /// Always remains empty in `Companion Mode`.
  final Set<String> errorTags = <String>{};

  _RemoteSessionState({
    required this.character,
    required this.mode,
    required this.startedAt,
    required this.targetWords,
  });
}

/// FastAPI-backed implementation of [AiCallService].
///
/// Connects `mobile/` to `backend/`:
/// - `startSession` checks `GET /v1/quota/status` before starting.
/// - `sendTurn` calls `POST /v1/call/turn` (JSON; `sendAudioTurn` supports
///   multipart audio when microphone capture is wired).
/// - `endSession` calls `POST /v1/call/end` with aggregate metrics ONLY
///   (NEVER sends transcripts; `call_companion` always sends `error_tags: []`).
///
/// Strictly enforces `Vocabulary-Only Memory`: user utterances and AI replies
/// are never stored in memory beyond the single turn response.
class RemoteAiCallService implements AiCallService {
  final BackendApiClient apiClient;
  final String correctionLevel;
  final double ttsSpeed;

  int _counter = 0;
  final Map<String, _RemoteSessionState> _sessions = {};

  RemoteAiCallService({
    required this.apiClient,
    this.correctionLevel = 'normal',
    this.ttsSpeed = 1.0,
  });

  @override
  Future<AiCallSession> startSession({
    required LingoCharacter character,
    required AiCallMode mode,
    List<VocabItem> recentWords = const [],
  }) async {
    // 1. Pre-flight quota check against FastAPI backend.
    final quota = await apiClient.getQuotaStatus();
    if (quota.isExhausted) {
      throw QuotaExceededException(
        messageVi: quota.exhaustedMessageVi,
        reason: (quota.remainingCalls != null && quota.remainingCalls! <= 0)
            ? 'DAILY_CALL_LIMIT'
            : 'DAILY_SECONDS_LIMIT',
      );
    }

    _counter++;
    final sessionId = 'remote_session_$_counter';
    final now = DateTime.now();

    final pickedWords = recentWords
        .map((w) => w.word.trim())
        .where((w) => w.isNotEmpty)
        .take(5)
        .toList();
    if (pickedWords.isEmpty) {
      pickedWords.addAll(const ['morning', 'coffee']);
    }

    final state = _RemoteSessionState(
      character: character,
      mode: mode,
      startedAt: now,
      targetWords: pickedWords,
    );
    _sessions[sessionId] = state;

    return AiCallSession(
      sessionId: sessionId,
      character: character,
      mode: mode,
      startedAt: now,
      targetWords: List.unmodifiable(pickedWords),
      openingTurn: _buildOpeningTurn(state),
    );
  }

  AiCallTurn _buildOpeningTurn(_RemoteSessionState state) {
    final isMilo = state.character == LingoCharacter.milo;
    final w1 = state.targetWords.first;

    if (state.mode == AiCallMode.companion) {
      return isMilo
          ? const AiCallTurn(
              replyEn:
                  'Hey friend! I am Milo. No homework today, just relax and chat with me!',
              replyVi:
                  'Chào bạn thân! Mình là Milo. Hôm nay không bài tập gì đâu, cứ thư giãn trò chuyện với mình nhé!',
              emotion: AvatarEmotion.happy,
            )
          : const AiCallTurn(
              replyEn:
                  'Yo! Rex here. Take a seat and tell me what made you smile today!',
              replyVi:
                  'Chào nhé! Rex đây. Ngồi xuống kể mình nghe hôm nay có gì vui nào!',
              emotion: AvatarEmotion.playfulTease,
            );
    }

    return isMilo
        ? AiCallTurn(
            replyEn:
                'Hello! I am Milo. Let us practice "$w1" today. Can you make a short sentence with "$w1"?',
            replyVi:
                'Xin chào! Mình là Milo. Hôm nay cùng luyện từ "$w1" nhé. Bạn thử đặt một câu ngắn với "$w1" xem nào?',
            emotion: AvatarEmotion.idle,
          )
        : AiCallTurn(
            replyEn:
                'Hey, Rex here! Ready to test your memory? Give me a short sentence using "$w1"!',
            replyVi:
                'Này, Rex đây! Sẵn sàng thử trí nhớ chưa? Đặt thử một câu ngắn có từ "$w1" cho mình nghe xem!',
            emotion: AvatarEmotion.idle,
          );
  }

  @override
  Future<AiCallTurn> sendTurn({
    required String sessionId,
    String? userUtterance,
  }) async {
    final state = _sessions[sessionId];
    if (state == null) {
      throw StateError('Unknown remote AI call session: $sessionId');
    }

    final text = (userUtterance != null && userUtterance.trim().isNotEmpty)
        ? userUtterance.trim()
        : _fallbackSimulatedUtterance(state);

    final payload = <String, dynamic>{
      'mode': state.mode == AiCallMode.learning ? 'learning' : 'companion',
      'character': state.character.code,
      'correction_level': correctionLevel,
      'recent_vocab': state.targetWords,
      'tts_speed': ttsSpeed,
      'text': text,
    };

    final data = await apiClient.postCallTurn(payload);
    state.turnsCompleted++;
    return _mapTurnResponse(state, data);
  }

  /// Multipart audio turn hook for future real microphone capture (`POST /v1/call/turn`).
  Future<AiCallTurn> sendAudioTurn({
    required String sessionId,
    required List<int> audioBytes,
    String filename = 'turn.wav',
  }) async {
    final state = _sessions[sessionId];
    if (state == null) {
      throw StateError('Unknown remote AI call session: $sessionId');
    }

    final fields = <String, String>{
      'mode': state.mode == AiCallMode.learning ? 'learning' : 'companion',
      'character': state.character.code,
      'correction_level': correctionLevel,
      'recent_vocab': state.targetWords.join(','),
      'tts_speed': ttsSpeed.toString(),
    };

    final data = await apiClient.postCallTurnMultipart(
      fields: fields,
      audioBytes: audioBytes,
      filename: filename,
    );
    state.turnsCompleted++;
    return _mapTurnResponse(state, data);
  }

  String _fallbackSimulatedUtterance(_RemoteSessionState state) {
    final word = state.targetWords[state.turnsCompleted % state.targetWords.length];
    if (state.mode == AiCallMode.companion) {
      return 'Hi, I am having a good day today.';
    }
    return 'I want to practice $word today.';
  }

  AiCallTurn _mapTurnResponse(
    _RemoteSessionState state,
    Map<String, dynamic> data,
  ) {
    final isCompanion = state.mode == AiCallMode.companion;
    final replyEn = (data['reply_en'] as String? ?? '').trim();
    final replyVi = (data['reply_vi'] as String? ?? '').trim();
    final emotion = _parseEmotion(data['emotion'] as String?);

    final rawTtsHint = data['tts_hint'];
    final ttsHint = rawTtsHint is Map<String, dynamic> ? rawTtsHint : null;

    if (isCompanion) {
      // Companion Mode: zero corrections, zero suggested vocab, zero error tags.
      return AiCallTurn(
        replyEn: replyEn,
        replyVi: replyVi,
        emotion: emotion,
        ttsHint: ttsHint,
      );
    }

    final mispronounced = _parseMispronouncedWords(data['mispronounced_words']);
    final errorTags = _parseStringList(data['error_tags']);
    state.errorTags.addAll(errorTags);

    final suggestedVocab = _parseFirstSuggestedVocab(data['suggested_vocab']);
    final correctionHintVi = mispronounced.isNotEmpty
        ? 'Lưu ý phát âm: ${mispronounced.join(', ')}'
        : null;

    return AiCallTurn(
      replyEn: replyEn,
      replyVi: replyVi,
      emotion: emotion,
      suggestedVocab: suggestedVocab,
      correctionHintVi: correctionHintVi,
      mispronouncedWords: mispronounced,
      errorTags: errorTags,
      ttsHint: ttsHint,
    );
  }

  static AvatarEmotion _parseEmotion(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      'happy' => AvatarEmotion.happy,
      'playful_tease' || 'playfultease' => AvatarEmotion.playfulTease,
      'confused' => AvatarEmotion.confused,
      'listening' => AvatarEmotion.listening,
      'thinking' => AvatarEmotion.thinking,
      _ => AvatarEmotion.idle,
    };
  }

  static List<String> _parseStringList(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  static List<String> _parseMispronouncedWords(Object? raw) {
    if (raw is! List) return const [];
    final result = <String>[];
    for (final item in raw) {
      if (item is String && item.trim().isNotEmpty) {
        result.add(item.trim());
      } else if (item is Map) {
        final word = (item['word'] ?? '').toString().trim();
        final tip = (item['tip'] ?? item['hint'] ?? '').toString().trim();
        if (word.isNotEmpty) {
          result.add(tip.isNotEmpty ? '$word ($tip)' : word);
        }
      }
    }
    return List.unmodifiable(result);
  }

  static VocabItem? _parseFirstSuggestedVocab(Object? raw) {
    if (raw is! List || raw.isEmpty) return null;
    final first = raw.first;
    if (first is! Map) return null;

    final word = (first['word'] ?? '').toString().trim();
    if (word.isEmpty) return null;

    final meaningVi = (first['meaning_vi'] ?? '').toString().trim();
    final phoneticIpa = (first['phonetic_ipa'] ?? '').toString().trim();
    final partOfSpeech =
        (first['part_of_speech'] ?? 'phrase').toString().trim();
    final cefrLevel = (first['cefr_level'] ?? 'A2').toString().trim();
    final exampleSentence =
        (first['example_sentence'] ?? 'Let us practice "$word" together.')
            .toString()
            .trim();
    final exampleTranslationVi = (first['example_translation_vi'] ??
            'Hãy cùng luyện tập từ "$word" nhé.')
        .toString()
        .trim();
    final topic = (first['topic'] ?? 'daily_life').toString().trim();
    final slug = word
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');

    return VocabItem(
      id: 'ai_${slug.isEmpty ? 'word' : slug}',
      languageCode: 'en',
      cefrLevel: cefrLevel.isEmpty ? 'A2' : cefrLevel,
      word: word,
      phoneticIpa: phoneticIpa,
      partOfSpeech: partOfSpeech.isEmpty ? 'phrase' : partOfSpeech,
      meaningVi: meaningVi.isEmpty ? word : meaningVi,
      exampleSentence: exampleSentence,
      exampleTranslationVi: exampleTranslationVi,
      topic: topic.isEmpty ? 'daily_life' : topic,
      dayIndex: 31,
      isVerified: false,
    );
  }

  @override
  Future<PostCallReport?> endSession({
    required String sessionId,
    List<VocabItem> savedWords = const [],
  }) async {
    final state = _sessions.remove(sessionId);
    if (state == null) return null;

    final isCompanion = state.mode == AiCallMode.companion;
    final elapsed = DateTime.now().difference(state.startedAt).inSeconds;
    final durationSeconds = elapsed < 1 ? 1 : elapsed;

    // Privacy invariant: NEVER send transcript or raw text.
    // Companion Mode ALWAYS sends empty `error_tags: []`.
    final payload = <String, dynamic>{
      'session_type': isCompanion ? 'call_companion' : 'call_learning',
      'duration_seconds': durationSeconds,
      'words_used_count': state.targetWords.length,
      'error_tags': isCompanion ? <String>[] : state.errorTags.toList(),
    };

    await apiClient.postCallEnd(payload);

    if (isCompanion) {
      return null;
    }

    final isMilo = state.character == LingoCharacter.milo;
    return PostCallReport(
      character: state.character,
      durationSeconds: durationSeconds,
      turnsCompleted: state.turnsCompleted,
      practicedWords: List.unmodifiable(state.targetWords),
      savedWords: List.unmodifiable(savedWords),
      strengthVi: isMilo
          ? 'Bạn đã tự tin luyện nói với Milo và giữ nhịp câu ngắn rõ ràng.'
          : 'Bạn đã vượt qua thử thách vui của Rex mà không ngại nói tiếng Anh!',
      tipVi: savedWords.isEmpty
          ? 'Mẹo: Ôn lại các từ vừa dùng bằng Flashcard để nhớ lâu hơn.'
          : 'Mẹo: ${savedWords.length} từ bạn vừa bấm [SAVE] đã vào lịch ôn SRS hôm nay.',
    );
  }
}
