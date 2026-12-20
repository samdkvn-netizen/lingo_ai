import '../../vocabulary/domain/vocab_srs.dart';
import '../presentation/avatar_2d_widget.dart';

/// Conversation mode for 1-way 2D AI Call (MVP v1.0).
enum AiCallMode {
  /// Guided A1–A2 speaking practice weaving recently learned vocabulary,
  /// gentle feedback, `[SAVE]/[SKIP]` cards, and a Post-call Report.
  learning,

  /// Relaxed, fun chat — NO automatic corrections and NO Post-call Report.
  companion,
}

/// 4 subtitle display modes for adult learners.
enum SubtitleMode { bilingual, english, vietnamese, off }

/// Speech playback speed options during AI Call.
enum CallSpeechSpeed { slow075, normal100, fast125 }

extension CallSpeechSpeedX on CallSpeechSpeed {
  double get multiplier => switch (this) {
        CallSpeechSpeed.slow075 => 0.75,
        CallSpeechSpeed.normal100 => 1.0,
        CallSpeechSpeed.fast125 => 1.25,
      };

  String get label => switch (this) {
        CallSpeechSpeed.slow075 => '0.75x',
        CallSpeechSpeed.normal100 => '1.0x',
        CallSpeechSpeed.fast125 => '1.25x',
      };

  CallSpeechSpeed get next => switch (this) {
        CallSpeechSpeed.slow075 => CallSpeechSpeed.normal100,
        CallSpeechSpeed.normal100 => CallSpeechSpeed.fast125,
        CallSpeechSpeed.fast125 => CallSpeechSpeed.slow075,
      };
}

extension SubtitleModeX on SubtitleMode {
  String get label => switch (this) {
        SubtitleMode.bilingual => 'Song ngữ',
        SubtitleMode.english => 'EN',
        SubtitleMode.vietnamese => 'VI',
        SubtitleMode.off => 'Tắt',
      };

  SubtitleMode get next => switch (this) {
        SubtitleMode.bilingual => SubtitleMode.english,
        SubtitleMode.english => SubtitleMode.vietnamese,
        SubtitleMode.vietnamese => SubtitleMode.off,
        SubtitleMode.off => SubtitleMode.bilingual,
      };
}

/// Single AI response turn — ephemeral (never persisted as transcript).
class AiCallTurn {
  final String replyEn;
  final String replyVi;
  final AvatarEmotion emotion;
  final VocabItem? suggestedVocab;
  final String? correctionHintVi;
  final List<String> mispronouncedWords;
  final List<String> errorTags;
  final Map<String, dynamic>? ttsHint;

  const AiCallTurn({
    required this.replyEn,
    required this.replyVi,
    required this.emotion,
    this.suggestedVocab,
    this.correctionHintVi,
    this.mispronouncedWords = const [],
    this.errorTags = const [],
    this.ttsHint,
  });
}

/// Active AI Call session descriptor.
class AiCallSession {
  final String sessionId;
  final LingoCharacter character;
  final AiCallMode mode;
  final DateTime startedAt;
  final List<String> targetWords;
  final AiCallTurn openingTurn;

  const AiCallSession({
    required this.sessionId,
    required this.character,
    required this.mode,
    required this.startedAt,
    required this.targetWords,
    required this.openingTurn,
  });
}

/// Local summary generated ONLY at the end of a `Learning Mode` call.
/// Contains NO raw conversation transcript (`Vocabulary-Only Memory`).
class PostCallReport {
  final LingoCharacter character;
  final int durationSeconds;
  final int turnsCompleted;
  final List<String> practicedWords;
  final List<VocabItem> savedWords;
  final String strengthVi;
  final String tipVi;

  const PostCallReport({
    required this.character,
    required this.durationSeconds,
    required this.turnsCompleted,
    required this.practicedWords,
    required this.savedWords,
    required this.strengthVi,
    required this.tipVi,
  });
}

/// Abstract AI Call dialogue service.
///
/// Decoupled from UI so a real FastAPI `/v1/call/turn` implementation can be
/// plugged in later without changing `AiCallScreen`.
abstract class AiCallService {
  Future<AiCallSession> startSession({
    required LingoCharacter character,
    required AiCallMode mode,
    List<VocabItem> recentWords = const [],
  });

  Future<AiCallTurn> sendTurn({
    required String sessionId,
    String? userUtterance,
  });

  Future<PostCallReport?> endSession({
    required String sessionId,
    List<VocabItem> savedWords = const [],
  });
}

class _SessionState {
  final LingoCharacter character;
  final AiCallMode mode;
  final DateTime startedAt;
  final List<String> targetWords;
  final List<VocabItem> drillItems;
  final Set<String> askedWords = <String>{};
  String? lastAskedWord;
  int turnIndex = 0;

  _SessionState({
    required this.character,
    required this.mode,
    required this.startedAt,
    required this.targetWords,
    this.drillItems = const [],
  });

  /// Picks the next word in the session without repeating the just-asked word
  /// or any word already drilled in the current cycle.
  String pickNextWord() {
    if (askedWords.length >= targetWords.length) {
      askedWords.clear();
    }
    for (final w in targetWords) {
      if (!askedWords.contains(w) && w != lastAskedWord) {
        askedWords.add(w);
        lastAskedWord = w;
        return w;
      }
    }
    final fallback = targetWords[turnIndex % targetWords.length];
    askedWords.add(fallback);
    lastAskedWord = fallback;
    return fallback;
  }

  String meaningFor(String word) {
    for (final item in drillItems) {
      if (item.word.trim().toLowerCase() == word.trim().toLowerCase() &&
          item.meaningVi.trim().isNotEmpty) {
        return item.meaningVi.trim();
      }
    }
    return word;
  }
}

/// Zero-cost offline Mock implementation for interactive Beta testing.
///
/// Strictly enforces `Vocabulary-Only Memory`: NEVER stores user utterances or
/// AI transcripts. Ephemeral session counters are cleared on `endSession`.
class MockAiCallService implements AiCallService {
  int _counter = 0;
  final Map<String, _SessionState> _sessions = {};

  static const VocabItem _suggestedTakeABreak = VocabItem(
    id: 'ai_take_a_break',
    languageCode: 'en',
    cefrLevel: 'A2',
    word: 'take a break',
    phoneticIpa: '/teɪk ə breɪk/',
    partOfSpeech: 'phrase',
    meaningVi: 'nghỉ giải lao một chút',
    exampleSentence: 'Let us take a break for five minutes.',
    exampleTranslationVi: 'Hãy nghỉ giải lao năm phút nhé.',
    topic: 'daily_life',
    dayIndex: 31,
    isVerified: false,
  );

  static const VocabItem _suggestedCatchUp = VocabItem(
    id: 'ai_catch_up',
    languageCode: 'en',
    cefrLevel: 'A2',
    word: 'catch up',
    phoneticIpa: '/kætʃ ʌp/',
    partOfSpeech: 'phrase',
    meaningVi: 'trò chuyện cập nhật tình hình',
    exampleSentence: 'It is nice to catch up with you today.',
    exampleTranslationVi: 'Thật vui khi được trò chuyện cùng bạn hôm nay.',
    topic: 'social_communication',
    dayIndex: 31,
    isVerified: false,
  );

  @override
  Future<AiCallSession> startSession({
    required LingoCharacter character,
    required AiCallMode mode,
    List<VocabItem> recentWords = const [],
  }) async {
    _counter++;
    final sessionId = 'mock_session_$_counter';
    final now = DateTime.now();

    final validItems = recentWords
        .where((w) => w.word.trim().isNotEmpty)
        .take(8)
        .toList();
    final pickedWords = validItems.map((w) => w.word.trim()).toList();
    if (pickedWords.isEmpty) {
      pickedWords.addAll(const ['hello', 'coffee', 'morning', 'water']);
    } else if (pickedWords.length == 1) {
      pickedWords.add('coffee');
    }

    final state = _SessionState(
      character: character,
      mode: mode,
      startedAt: now,
      targetWords: pickedWords,
      drillItems: validItems,
    );
    _sessions[sessionId] = state;

    final opening = _buildOpeningTurn(state);
    return AiCallSession(
      sessionId: sessionId,
      character: character,
      mode: mode,
      startedAt: now,
      targetWords: List.unmodifiable(pickedWords),
      openingTurn: opening,
    );
  }

  AiCallTurn _buildOpeningTurn(_SessionState state) {
    final isMilo = state.character == LingoCharacter.milo;
    final w1 = state.targetWords[0];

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

    // Learning Mode — bilingual 75% Vietnamese + 25% English drill using SQLite words.
    state.askedWords.add(w1);
    state.lastAskedWord = w1;
    final meaningHint = state.meaningFor(w1);
    return isMilo
        ? AiCallTurn(
            replyEn: '$w1. Can you say "$w1" in a short sentence?',
            replyVi:
                'Chào bạn, mình là Milo nè! Hôm trước mình vừa học từ "$meaningHint", '
                'tiếng Anh đọc là "$w1". Bạn thử nói từ này thật thoải mái nhé!',
            emotion: AvatarEmotion.idle,
          )
        : AiCallTurn(
            replyEn: '$w1. Say "$w1" clearly now.',
            replyVi:
                'Rex đây. Hôm trước học rồi, "$meaningHint" tiếng Anh là gì? '
                'Gợi ý nhỏ là "$w1" — đọc thử xem có bị ngọng không nào.',
            emotion: AvatarEmotion.playfulTease,
          );
  }

  @override
  Future<AiCallTurn> sendTurn({
    required String sessionId,
    String? userUtterance,
  }) async {
    final state = _sessions[sessionId];
    if (state == null) {
      throw StateError('Unknown AI call session: $sessionId');
    }
    state.turnIndex++;
    final isMilo = state.character == LingoCharacter.milo;
    final prevWord = state.lastAskedWord ?? state.targetWords.first;
    final nextWord = state.pickNextWord();
    final nextMeaning = state.meaningFor(nextWord);

    if (state.mode == AiCallMode.companion) {
      // Companion Mode: relaxed chat, zero corrections, no report.
      return switch ((state.turnIndex - 1) % 3) {
        0 => isMilo
            ? const AiCallTurn(
                replyEn:
                    'That sounds lovely! I really enjoy hearing about your day.',
                replyVi:
                    'Nghe dễ thương quá! Mình rất thích nghe kể về ngày của bạn.',
                emotion: AvatarEmotion.happy,
              )
            : const AiCallTurn(
                replyEn:
                    'Haha, not bad at all! You have way more energy than me today.',
                replyVi:
                    'Haha, cũng ra gì đấy! Hôm nay bạn còn nhiều năng lượng hơn cả mình.',
                emotion: AvatarEmotion.playfulTease,
              ),
        1 => isMilo
            ? const AiCallTurn(
                replyEn:
                    'Wait, say that again? My rabbit ears missed the last part!',
                replyVi:
                    'Khoan đã, bạn nói lại chút được không? Tai thỏ của mình nghe hụt đoạn cuối!',
                emotion: AvatarEmotion.confused,
              )
            : const AiCallTurn(
                replyEn:
                    'Hold on, was that a secret code? Say it one more time for me!',
                replyVi:
                    'Khoan, vừa nãy là mật mã à? Nói lại một lần nữa cho mình nghe rõ nào!',
                emotion: AvatarEmotion.confused,
              ),
        _ => isMilo
            ? const AiCallTurn(
                replyEn:
                    'Spending a few minutes together always makes my day brighter.',
                replyVi:
                    'Trò chuyện vài phút cùng bạn luôn làm ngày của mình vui hơn hẳn.',
                emotion: AvatarEmotion.happy,
              )
            : const AiCallTurn(
                replyEn:
                    'Alright, you win this round! Come chat with me anytime you want.',
                replyVi:
                    'Được rồi, vòng này bạn thắng! Rảnh lúc nào cứ gọi mình tám chuyện tiếp nhé.',
                emotion: AvatarEmotion.playfulTease,
              ),
      };
    }

    // Learning Mode: 6-variant anti-repeat bilingual drill rotation.
    return switch ((state.turnIndex - 1) % 6) {
      0 => isMilo
          ? AiCallTurn(
              replyEn: 'Nice! Now try "$nextWord".',
              replyVi:
                  'Bạn nói "$prevWord" rõ lắm rồi đó! Giờ mình sang từ tiếp theo nha: '
                  '"$nextMeaning" trong tiếng Anh là "$nextWord". Bạn thử nói chậm cùng mình nhé.',
              emotion: AvatarEmotion.happy,
              suggestedVocab: _suggestedTakeABreak,
              correctionHintVi:
                  'Milo khen nhẹ: Giữ âm cuối của "$prevWord" rõ thêm nửa nhịp là chuẩn bản xứ luôn.',
            )
          : AiCallTurn(
              replyEn: 'Not bad. Next word: "$nextWord".',
              replyVi:
                  'Cuối cùng cũng đọc ra được từ "$prevWord", đừng vội mừng, mới khởi động thôi. '
                  'Giờ tới "$nextMeaning" — tiếng Anh là "$nextWord", đọc tử tế xem nào.',
              emotion: AvatarEmotion.playfulTease,
              suggestedVocab: _suggestedTakeABreak,
              correctionHintVi:
                  'Rex nhắc sắc: Đừng nuốt âm cuối của "$prevWord", nhấn dứt khoát hơn chút.',
            ),
      1 => isMilo
          ? const AiCallTurn(
              replyEn: 'Could you say it slowly one more time?',
              replyVi:
                  'Không sao hết nhé, đoạn vừa rồi hơi nhỏ một chút. Bạn bấm micro nói chậm lại thêm một nhịp với mình nha!',
              emotion: AvatarEmotion.confused,
            )
          : const AiCallTurn(
              replyEn: 'Say that again, slower this time.',
              replyVi:
                  'Phát âm ấn tượng đấy… ấn tượng vì mình đoán mãi chưa ra bạn vừa nói chữ gì. Nghe lại mẫu rồi đọc chậm, rõ từng âm xem nào.',
              emotion: AvatarEmotion.confused,
            ),
      2 => isMilo
          ? AiCallTurn(
              replyEn: 'Much clearer! Let us use "$nextWord" in a short phrase.',
              replyVi:
                  'Rõ hơn nhiều rồi đó! Bạn tiến bộ nhanh thật. Thử ghép từ "$nextWord" ("$nextMeaning") vào một câu ngắn cùng mình nhé!',
              emotion: AvatarEmotion.happy,
              suggestedVocab: _suggestedCatchUp,
            )
          : AiCallTurn(
              replyEn: 'Clean! Now put "$nextWord" in a short sentence.',
              replyVi:
                  'Đấy, chịu tập trung là đọc chuẩn ngay. Giờ thử đặt một câu ngắn có "$nextWord" ("$nextMeaning") xem có qua nổi ải của mình không.',
              emotion: AvatarEmotion.playfulTease,
              suggestedVocab: _suggestedCatchUp,
            ),
      3 => isMilo
          ? AiCallTurn(
              replyEn: 'Lovely rhythm! How do you say "$nextWord"?',
              replyVi:
                  'Nhịp nói của bạn nghe tự nhiên hơn hẳn rồi! Đố nhẹ bạn từ "$nextMeaning" nhé — tiếng Anh là "$nextWord", đọc chậm cùng mình nha.',
              emotion: AvatarEmotion.happy,
            )
          : AiCallTurn(
              replyEn: 'Decent. Now prove you remember "$nextWord".',
              replyVi:
                  'Tạm được, ít nhất không đọc lệch tông như lúc nãy. Kiểm tra tiếp "$nextMeaning" — tiếng Anh là "$nextWord", đừng ngập ngừng nhé.',
              emotion: AvatarEmotion.playfulTease,
            ),
      4 => isMilo
          ? AiCallTurn(
              replyEn: 'Great effort! Try saying "I like $nextWord" clearly.',
              replyVi:
                  'Bạn giữ sự kiên trì rất đáng khen luôn! Mình thử nối câu ngắn với "$nextWord" ("$nextMeaning") xem sao nhé.',
              emotion: AvatarEmotion.happy,
            )
          : AiCallTurn(
              replyEn: 'Still awake? Say "$nextWord" loud and clear.',
              replyVi:
                  'Vẫn còn tỉnh táo chứ? Sang từ mới "$nextWord" ("$nextMeaning") — phát âm to, rõ ràng ra nào.',
              emotion: AvatarEmotion.playfulTease,
            ),
      _ => isMilo
          ? AiCallTurn(
              replyEn: 'Wonderful! One more round with "$nextWord".',
              replyVi:
                  'Tuyệt vời quá! Mình luyện thêm một lượt với từ "$nextWord" ("$nextMeaning") để nhớ thật sâu nhé.',
              emotion: AvatarEmotion.happy,
            )
          : AiCallTurn(
              replyEn: 'Almost impressive. Finish strong with "$nextWord".',
              replyVi:
                  'Cũng ra dáng dân học tiếng Anh rồi đấy. Chốt thêm từ "$nextWord" ("$nextMeaning") cho gọn gàng xem nào.',
              emotion: AvatarEmotion.playfulTease,
            ),
    };
  }

  @override
  Future<PostCallReport?> endSession({
    required String sessionId,
    List<VocabItem> savedWords = const [],
  }) async {
    final state = _sessions.remove(sessionId);
    if (state == null || state.mode == AiCallMode.companion) {
      return null;
    }
    final elapsed = DateTime.now().difference(state.startedAt).inSeconds;
    final isMilo = state.character == LingoCharacter.milo;

    return PostCallReport(
      character: state.character,
      durationSeconds: elapsed < 1 ? 1 : elapsed,
      turnsCompleted: state.turnIndex,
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
