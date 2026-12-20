/// Activity types tracked by `GamificationEngine` (Stage A — Local Offline).
enum GamificationActivityType {
  lessonComplete('lesson_complete'),
  firstTryCorrect('first_try_correct'),
  matchingPairs('matching_pairs'),
  wordScramble('word_scramble'),
  sentenceBuilder('sentence_builder'),
  toBePractice('to_be_practice'),
  srsReview('srs_review'),
  grammarPractice('grammar_practice'),
  aiCallComplete('ai_call_complete'),
  topicTestOut('topic_test_out'),

  /// Tracks TTS listening / pronunciation exploration for the
  /// `Pronunciation Explorer` achievement group. Awards 0 XP and NEVER grants
  /// pronunciation-accuracy claims.
  pronunciationListen('pronunciation_listen');

  final String code;
  const GamificationActivityType(this.code);

  static GamificationActivityType? fromCode(String raw) {
    for (final value in GamificationActivityType.values) {
      if (value.code == raw) return value;
    }
    return null;
  }
}

/// Centralized, immutable XP rules and daily caps (Stage A).
///
/// Clients NEVER pass arbitrary XP amounts: `GamificationEngine` derives the
/// exact reward exclusively from [xpFor] and enforces every daily cap below.
class GamificationConfig {
  const GamificationConfig._();

  static const String defaultLocalUserId = 'local_user';

  // ── Authoritative XP table ────────────────────────────────────────────────
  static const int xpLessonComplete = 10;
  static const int xpFirstTryCorrect = 2;
  static const int xpMatchingPairs = 10;
  static const int xpWordScramble = 8;
  static const int xpSentenceBuilder = 12;
  static const int xpToBePractice = 15;
  static const int xpSrsReview = 1;
  static const int xpGrammarPractice = 10;
  static const int xpAiCallComplete = 15;
  static const int xpTopicTestOut = 25;

  static int xpFor(GamificationActivityType type) => switch (type) {
        GamificationActivityType.lessonComplete => xpLessonComplete,
        GamificationActivityType.firstTryCorrect => xpFirstTryCorrect,
        GamificationActivityType.matchingPairs => xpMatchingPairs,
        GamificationActivityType.wordScramble => xpWordScramble,
        GamificationActivityType.sentenceBuilder => xpSentenceBuilder,
        GamificationActivityType.toBePractice => xpToBePractice,
        GamificationActivityType.srsReview => xpSrsReview,
        GamificationActivityType.grammarPractice => xpGrammarPractice,
        GamificationActivityType.aiCallComplete => xpAiCallComplete,
        GamificationActivityType.topicTestOut => xpTopicTestOut,
        GamificationActivityType.pronunciationListen => 0,
      };

  // ── Daily Caps (anti-farming) ─────────────────────────────────────────────
  static const int dailyFirstTryXpCap = 20;
  static const int dailyMatchingPairsMaxRounds = 3;
  static const int dailyWordScrambleMaxRounds = 5;
  static const int dailySentenceBuilderMaxRounds = 5;
  static const int dailyToBeMaxLessons = 2;
  static const int dailyAiCallMaxSessions = 2;
  static const int aiCallMinDurationSeconds = 30;
  static const int aiCallMinUserTurns = 2;
  static const int dailySrsXpCap = 20;
  static const int dailyTotalXpCap = 120;
}
