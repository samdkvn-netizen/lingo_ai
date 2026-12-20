/// Five achievement groups for LINGO AI Stage A.
enum AchievementGroup {
  learningJourney('learning_journey'),
  vocabularyMaster('vocabulary_master'),
  grammarMaster('grammar_master'),
  pronunciationExplorer('pronunciation_explorer'),
  srsMaster('srs_master');

  final String code;
  const AchievementGroup(this.code);
}

/// Lifecycle state of an achievement row in `user_achievements`.
enum AchievementStatus {
  locked('locked'),
  inProgress('in_progress'),
  unlocked('unlocked');

  final String code;
  const AchievementStatus(this.code);

  static AchievementStatus fromCode(String? raw) {
    for (final s in AchievementStatus.values) {
      if (s.code == raw) return s;
    }
    return AchievementStatus.locked;
  }
}

/// Static definition of a single achievement milestone.
class AchievementDefinition {
  final String id;
  final AchievementGroup group;
  final String titleVi;
  final String descriptionVi;
  final int target;
  final int gemReward;
  final String? noteVi;

  const AchievementDefinition({
    required this.id,
    required this.group,
    required this.titleVi,
    required this.descriptionVi,
    required this.target,
    required this.gemReward,
    this.noteVi,
  });
}

/// Real local metrics used to evaluate achievements (no fake/estimated counts).
class AchievementMetricsSnapshot {
  /// Completed learning sessions/lessons (e.g. lesson, matching, scramble, sentence, grammar).
  final int completedSessionsCount;

  /// Current streak count (days).
  final int streakCount;

  /// Strictly `vocab_progress.status == 'mastered'` count per SRS.
  /// Never counts flashcards merely viewed or `learning` / `reviewDue` words.
  final int masteredVocabCount;

  /// Completed grammar lessons (`to_be_practice` + `grammar_practice`).
  final int grammarLessonsCount;

  /// Completed `to_be_practice` sessions.
  final int toBeCompletedCount;

  /// Completed `sentence_builder` rounds.
  final int sentenceBuilderCount;

  /// Count of TTS listening / pronunciation exploration events.
  /// Note: TTS listening != verified pronunciation accuracy.
  final int pronunciationListenCount;

  /// Count of valid SRS review events.
  final int srsReviewCount;

  const AchievementMetricsSnapshot({
    this.completedSessionsCount = 0,
    this.streakCount = 0,
    this.masteredVocabCount = 0,
    this.grammarLessonsCount = 0,
    this.toBeCompletedCount = 0,
    this.sentenceBuilderCount = 0,
    this.pronunciationListenCount = 0,
    this.srsReviewCount = 0,
  });
}

/// Persisted achievement record for a user.
class UserAchievementRecord {
  final String userId;
  final String achievementId;
  final int progress;
  final AchievementStatus status;
  final bool rewardClaimed;
  final DateTime? unlockedAt;

  const UserAchievementRecord({
    required this.userId,
    required this.achievementId,
    required this.progress,
    required this.status,
    required this.rewardClaimed,
    this.unlockedAt,
  });
}

/// Result of evaluating a single achievement against [AchievementMetricsSnapshot].
class AchievementEvaluation {
  final AchievementDefinition definition;
  final UserAchievementRecord updatedRecord;
  final bool newlyUnlocked;
  final bool shouldGrantGemReward;

  const AchievementEvaluation({
    required this.definition,
    required this.updatedRecord,
    required this.newlyUnlocked,
    required this.shouldGrantGemReward,
  });
}

/// Complete catalog of all 5 achievement groups (19 milestones total).
const List<AchievementDefinition> kAchievementDefinitions = [
  // ── A. Learning Journey ───────────────────────────────────────────────────
  AchievementDefinition(
    id: 'journey_first_lesson',
    group: AchievementGroup.learningJourney,
    titleVi: 'Bài học đầu tiên',
    descriptionVi: 'Hoàn thành phiên học đầu tiên của bạn',
    target: 1,
    gemReward: 20,
  ),
  AchievementDefinition(
    id: 'journey_streak_3',
    group: AchievementGroup.learningJourney,
    titleVi: '3 ngày liên tiếp',
    descriptionVi: 'Duy trì chuỗi học 3 ngày liên tiếp',
    target: 3,
    gemReward: 30,
  ),
  AchievementDefinition(
    id: 'journey_streak_7',
    group: AchievementGroup.learningJourney,
    titleVi: '7 ngày liên tiếp',
    descriptionVi: 'Duy trì chuỗi học 7 ngày liên tiếp',
    target: 7,
    gemReward: 50,
  ),
  AchievementDefinition(
    id: 'journey_streak_14',
    group: AchievementGroup.learningJourney,
    titleVi: '14 ngày liên tiếp',
    descriptionVi: 'Duy trì chuỗi học 14 ngày liên tiếp',
    target: 14,
    gemReward: 75,
  ),
  AchievementDefinition(
    id: 'journey_streak_30',
    group: AchievementGroup.learningJourney,
    titleVi: '30 ngày liên tiếp',
    descriptionVi: 'Duy trì chuỗi học bền bỉ 30 ngày liên tiếp',
    target: 30,
    gemReward: 100,
  ),
  AchievementDefinition(
    id: 'journey_streak_60',
    group: AchievementGroup.learningJourney,
    titleVi: '60 ngày liên tiếp',
    descriptionVi: 'Duy trì chuỗi học bền bỉ 60 ngày liên tiếp',
    target: 60,
    gemReward: 150,
  ),
  AchievementDefinition(
    id: 'journey_streak_100',
    group: AchievementGroup.learningJourney,
    titleVi: '100 ngày liên tiếp',
    descriptionVi: 'Chinh phục cột mốc chuỗi học 100 ngày liên tiếp',
    target: 100,
    gemReward: 250,
  ),
  AchievementDefinition(
    id: 'journey_sessions_100',
    group: AchievementGroup.learningJourney,
    titleVi: '100 phiên học',
    descriptionVi: 'Hoàn thành 100 phiên học trên LINGO AI',
    target: 100,
    gemReward: 100,
  ),

  // ── B. Vocabulary Master (ONLY `status == mastered` per SRS) ──────────────
  AchievementDefinition(
    id: 'vocab_master_25',
    group: AchievementGroup.vocabularyMaster,
    titleVi: 'Thành thạo 25 từ',
    descriptionVi: 'Đạt trạng thái thành thạo (mastered) 25 từ theo SRS',
    target: 25,
    gemReward: 25,
  ),
  AchievementDefinition(
    id: 'vocab_master_50',
    group: AchievementGroup.vocabularyMaster,
    titleVi: 'Thành thạo 50 từ',
    descriptionVi: 'Đạt trạng thái thành thạo (mastered) 50 từ theo SRS',
    target: 50,
    gemReward: 40,
  ),
  AchievementDefinition(
    id: 'vocab_master_100',
    group: AchievementGroup.vocabularyMaster,
    titleVi: 'Thành thạo 100 từ',
    descriptionVi: 'Đạt trạng thái thành thạo (mastered) 100 từ theo SRS',
    target: 100,
    gemReward: 80,
  ),
  AchievementDefinition(
    id: 'vocab_master_300',
    group: AchievementGroup.vocabularyMaster,
    titleVi: 'Thành thạo 300 từ',
    descriptionVi: 'Đạt trạng thái thành thạo (mastered) toàn bộ 300 từ A1–A2',
    target: 300,
    gemReward: 150,
  ),

  // ── C. Grammar Master ─────────────────────────────────────────────────────
  AchievementDefinition(
    id: 'grammar_10_lessons',
    group: AchievementGroup.grammarMaster,
    titleVi: '10 bài ngữ pháp',
    descriptionVi: 'Hoàn thành 10 bài luyện ngữ pháp A1',
    target: 10,
    gemReward: 30,
  ),
  AchievementDefinition(
    id: 'grammar_to_be_done',
    group: AchievementGroup.grammarMaster,
    titleVi: 'Hoàn thành To Be',
    descriptionVi: 'Hoàn thành bài luyện động từ to be (am / is / are)',
    target: 1,
    gemReward: 50,
  ),
  AchievementDefinition(
    id: 'grammar_sentence_50',
    group: AchievementGroup.grammarMaster,
    titleVi: '50 Sentence Builder',
    descriptionVi: 'Hoàn thành 50 lượt sắp xếp câu (Sentence Builder)',
    target: 50,
    gemReward: 100,
  ),
  AchievementDefinition(
    id: 'grammar_sentence_100',
    group: AchievementGroup.grammarMaster,
    titleVi: '100 bài luyện câu',
    descriptionVi: 'Hoàn thành 100 lượt sắp xếp câu thành thạo',
    target: 100,
    gemReward: 120,
  ),

  // ── D. Pronunciation Explorer (TTS listening != accuracy grading) ─────────
  AchievementDefinition(
    id: 'pron_explore_50',
    group: AchievementGroup.pronunciationExplorer,
    titleVi: '50 lượt nghe phát âm',
    descriptionVi: 'Nghe & luyện phát âm 50 lượt qua TTS',
    target: 50,
    gemReward: 15,
    noteVi: 'Ghi chú: Nghe TTS ≠ chấm phát âm chính xác.',
  ),
  AchievementDefinition(
    id: 'pron_explore_100',
    group: AchievementGroup.pronunciationExplorer,
    titleVi: '100 lượt nghe phát âm',
    descriptionVi: 'Nghe & luyện phát âm 100 lượt qua TTS',
    target: 100,
    gemReward: 30,
    noteVi: 'Ghi chú: Nghe TTS ≠ chấm phát âm chính xác.',
  ),
  AchievementDefinition(
    id: 'pron_explore_300',
    group: AchievementGroup.pronunciationExplorer,
    titleVi: '300 lượt nghe phát âm',
    descriptionVi: 'Nghe & luyện phát âm 300 lượt qua TTS',
    target: 300,
    gemReward: 60,
    noteVi: 'Ghi chú: Nghe TTS ≠ chấm phát âm chính xác.',
  ),

  // ── E. SRS Master ─────────────────────────────────────────────────────────
  AchievementDefinition(
    id: 'srs_master_50',
    group: AchievementGroup.srsMaster,
    titleVi: '50 lượt ôn SRS',
    descriptionVi: 'Hoàn thành 50 lượt ôn tập SRS hợp lệ',
    target: 50,
    gemReward: 20,
  ),
  AchievementDefinition(
    id: 'srs_master_200',
    group: AchievementGroup.srsMaster,
    titleVi: '200 lượt ôn SRS',
    descriptionVi: 'Hoàn thành 200 lượt ôn tập SRS hợp lệ',
    target: 200,
    gemReward: 50,
  ),
  AchievementDefinition(
    id: 'srs_master_500',
    group: AchievementGroup.srsMaster,
    titleVi: '500 lượt ôn SRS',
    descriptionVi: 'Hoàn thành 500 lượt ôn tập SRS hợp lệ',
    target: 500,
    gemReward: 100,
  ),
];

/// Pure achievement evaluator.
///
/// Guarantees:
/// - Never downgrades an already `unlocked` achievement.
/// - Never requests Gem reward twice (`rewardClaimed == true` blocks re-grant).
class AchievementEngine {
  const AchievementEngine._();

  static int _metricValueFor(
    AchievementDefinition def,
    AchievementMetricsSnapshot m,
  ) {
    return switch (def.id) {
      'journey_first_lesson' || 'journey_sessions_100' =>
        m.completedSessionsCount,
      'journey_streak_3' ||
      'journey_streak_7' ||
      'journey_streak_14' ||
      'journey_streak_30' ||
      'journey_streak_60' ||
      'journey_streak_100' =>
        m.streakCount,
      'vocab_master_25' ||
      'vocab_master_50' ||
      'vocab_master_100' ||
      'vocab_master_300' =>
        m.masteredVocabCount,
      'grammar_10_lessons' => m.grammarLessonsCount,
      'grammar_to_be_done' => m.toBeCompletedCount,
      'grammar_sentence_50' || 'grammar_sentence_100' => m.sentenceBuilderCount,
      'pron_explore_50' || 'pron_explore_100' || 'pron_explore_300' =>
        m.pronunciationListenCount,
      'srs_master_50' || 'srs_master_200' || 'srs_master_500' =>
        m.srsReviewCount,
      _ => 0,
    };
  }

  static List<AchievementEvaluation> evaluateAll({
    required String userId,
    required AchievementMetricsSnapshot metrics,
    required Map<String, UserAchievementRecord> existing,
    required DateTime now,
    List<AchievementDefinition> definitions = kAchievementDefinitions,
  }) {
    final results = <AchievementEvaluation>[];

    for (final def in definitions) {
      final prev = existing[def.id];
      final rawMetric = _metricValueFor(def, metrics);
      final clampedProgress = rawMetric.clamp(0, def.target);

      // Never lose an already unlocked achievement.
      if (prev != null && prev.status == AchievementStatus.unlocked) {
        final shouldGrant = !prev.rewardClaimed && def.gemReward > 0;
        results.add(AchievementEvaluation(
          definition: def,
          updatedRecord: UserAchievementRecord(
            userId: userId,
            achievementId: def.id,
            progress: def.target,
            status: AchievementStatus.unlocked,
            rewardClaimed: prev.rewardClaimed || shouldGrant,
            unlockedAt: prev.unlockedAt ?? now,
          ),
          newlyUnlocked: false,
          shouldGrantGemReward: shouldGrant,
        ));
        continue;
      }

      if (rawMetric >= def.target) {
        final shouldGrant = def.gemReward > 0 && !(prev?.rewardClaimed ?? false);
        results.add(AchievementEvaluation(
          definition: def,
          updatedRecord: UserAchievementRecord(
            userId: userId,
            achievementId: def.id,
            progress: def.target,
            status: AchievementStatus.unlocked,
            rewardClaimed: shouldGrant || (prev?.rewardClaimed ?? false),
            unlockedAt: now,
          ),
          newlyUnlocked: true,
          shouldGrantGemReward: shouldGrant,
        ));
      } else {
        final bestProgress = prev == null
            ? clampedProgress
            : (clampedProgress > prev.progress ? clampedProgress : prev.progress);
        final nextStatus = bestProgress > 0
            ? AchievementStatus.inProgress
            : AchievementStatus.locked;
        results.add(AchievementEvaluation(
          definition: def,
          updatedRecord: UserAchievementRecord(
            userId: userId,
            achievementId: def.id,
            progress: bestProgress,
            status: nextStatus,
            rewardClaimed: prev?.rewardClaimed ?? false,
            unlockedAt: null,
          ),
          newlyUnlocked: false,
          shouldGrantGemReward: false,
        ));
      }
    }

    return List.unmodifiable(results);
  }
}
