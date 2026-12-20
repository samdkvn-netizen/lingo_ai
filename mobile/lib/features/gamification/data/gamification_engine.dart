import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../domain/achievement_engine.dart';
import '../domain/gamification_config.dart';
import '../domain/level_engine.dart';
import '../domain/streak_snapshot.dart';
import 'gamification_database.dart';

/// Immutable learning event submitted to [GamificationEngine].
///
/// Clients NEVER pass a custom XP amount; the engine derives XP strictly from
/// [GamificationConfig.xpFor] and enforces idempotency + daily caps.
class LearningEvent {
  final String eventId;
  final String userId;
  final GamificationActivityType activityType;
  final String? sourceId;

  /// When `false`, records 0 XP (wrong answers NEVER deduct XP).
  final bool isCorrect;
  final Map<String, dynamic> metadata;
  final DateTime timestamp;

  LearningEvent({
    required this.eventId,
    this.userId = GamificationConfig.defaultLocalUserId,
    required this.activityType,
    this.sourceId,
    this.isCorrect = true,
    this.metadata = const {},
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

/// Result returned by [GamificationEngine.processEvent].
class GamificationEventResult {
  final String eventId;
  final bool wasDuplicate;
  final int xpAwarded;
  final String? capReason;
  final int totalXp;
  final LevelInfo levelBefore;
  final LevelInfo levelAfter;
  final bool shouldCelebrateLevelUp;
  final List<AchievementDefinition> newlyUnlockedAchievements;
  final int gemsAwarded;
  final int totalGems;

  const GamificationEventResult({
    required this.eventId,
    required this.wasDuplicate,
    required this.xpAwarded,
    this.capReason,
    required this.totalXp,
    required this.levelBefore,
    required this.levelAfter,
    required this.shouldCelebrateLevelUp,
    required this.newlyUnlockedAchievements,
    required this.gemsAwarded,
    required this.totalGems,
  });

  bool get leveledUp => levelAfter.level > levelBefore.level;
}

/// Offline-first Gamification Engine (Stage A).
///
/// Pipeline per [LearningEvent]:
/// Validate -> Idempotency (`event_id`) -> Daily Caps -> `xp_transactions`
/// -> LevelEngine -> AchievementEngine -> `gem_transactions` -> `gamification_sync_queue`.
class GamificationEngine {
  final GamificationDatabase _dbProvider;
  int _idCounter = 0;

  GamificationEngine({required GamificationDatabase database})
      : _dbProvider = database;

  /// Generates a deterministic-format unique local `event_id` for UI callers.
  String generateEventId(GamificationActivityType type, {String? sourceId}) {
    _idCounter++;
    final micros = DateTime.now().microsecondsSinceEpoch;
    final src = (sourceId ?? 'gen').replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${type.code}_${src}_${micros}_$_idCounter';
  }

  static String _isoDayPrefix(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Processes a single [LearningEvent] atomically inside SQLite.
  Future<GamificationEventResult> processEvent(LearningEvent event) async {
    final eventId = event.eventId.trim();
    if (eventId.isEmpty) {
      throw ArgumentError('LearningEvent.eventId must not be empty');
    }

    final db = await _dbProvider.database();
    final dayPrefix = _isoDayPrefix(event.timestamp);
    final tsIso = event.timestamp.toIso8601String();

    return db.transaction((txn) async {
      final totalXpBefore = await _sumXpInTxn(txn, event.userId);
      final totalGemsBefore = await _sumGemsInTxn(txn, event.userId);
      final levelBefore = LevelEngine.fromTotalXp(totalXpBefore);

      // 1. Idempotency check on `event_id`.
      final existing = await txn.query(
        GamificationDatabase.xpTransactionsTable,
        columns: ['transaction_id'],
        where: 'event_id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return GamificationEventResult(
          eventId: eventId,
          wasDuplicate: true,
          xpAwarded: 0,
          totalXp: totalXpBefore,
          levelBefore: levelBefore,
          levelAfter: levelBefore,
          shouldCelebrateLevelUp: false,
          newlyUnlockedAchievements: const [],
          gemsAwarded: 0,
          totalGems: totalGemsBefore,
        );
      }

      // 2. Compute authoritative XP + enforce Daily Caps.
      int xpAwarded = 0;
      String? capReason;

      if (!event.isCorrect) {
        // Wrong answers NEVER deduct XP and award 0 XP.
        xpAwarded = 0;
        capReason = 'incorrect_answer';
      } else {
        final baseXp = GamificationConfig.xpFor(event.activityType);
        if (baseXp > 0) {
          final todayTotalXp =
              await _sumXpForDayInTxn(txn, event.userId, dayPrefix);
          final remainingDailyTotal =
              max(0, GamificationConfig.dailyTotalXpCap - todayTotalXp);

          if (remainingDailyTotal <= 0) {
            xpAwarded = 0;
            capReason = 'daily_total_cap';
          } else {
            final activityStats = await _activityStatsForDayInTxn(
              txn,
              event.userId,
              event.activityType.code,
              dayPrefix,
            );
            final allowedByActivity = _applyActivityCap(
              type: event.activityType,
              baseXp: baseXp,
              todayActivityCount: activityStats.count,
              todayActivityXp: activityStats.xp,
            );
            if (allowedByActivity <= 0) {
              xpAwarded = 0;
              capReason = 'activity_daily_cap';
            } else {
              xpAwarded = min(allowedByActivity, remainingDailyTotal);
              if (xpAwarded < allowedByActivity) {
                capReason = 'daily_total_cap';
              }
            }
          }
        }
      }

      // 3. Insert XP ledger row (`xp_transactions`).
      await txn.insert(GamificationDatabase.xpTransactionsTable, {
        'transaction_id': 'xp_$eventId',
        'user_id': event.userId,
        'event_id': eventId,
        'activity_type': event.activityType.code,
        'xp_delta': xpAwarded,
        'source_id': event.sourceId,
        'created_at': tsIso,
        'metadata_json': jsonEncode(event.metadata),
      });

      // 4. Recompute total XP strictly from Ledger & mirror to `user_profile_local`.
      final totalXpAfter = await _sumXpInTxn(txn, event.userId);
      await _syncXpToProfileIfPresent(txn, totalXpAfter);

      // 5. Level evaluation & `last_celebrated_level` check.
      final levelAfter = LevelEngine.fromTotalXp(totalXpAfter);
      final lastCelebrated = await _getLastCelebratedLevelInTxn(
        txn,
        event.userId,
      );
      final shouldCelebrate = levelAfter.level > lastCelebrated;

      // 6. Achievement evaluation across all 5 groups.
      final metrics = await _collectMetricsInTxn(txn, event.userId);
      final existingAchievements =
          await _loadAchievementsInTxn(txn, event.userId);
      final evaluations = AchievementEngine.evaluateAll(
        userId: event.userId,
        metrics: metrics,
        existing: existingAchievements,
        now: event.timestamp,
      );

      final newlyUnlocked = <AchievementDefinition>[];
      int gemsAwarded = 0;

      for (final eval in evaluations) {
        final rec = eval.updatedRecord;
        await txn.insert(
          GamificationDatabase.userAchievementsTable,
          {
            'user_id': rec.userId,
            'achievement_id': rec.achievementId,
            'progress': rec.progress,
            'status': rec.status.code,
            'reward_claimed': rec.rewardClaimed ? 1 : 0,
            'unlocked_at': rec.unlockedAt?.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        if (eval.newlyUnlocked) {
          newlyUnlocked.add(eval.definition);
        }

        if (eval.shouldGrantGemReward && eval.definition.gemReward > 0) {
          final rewardEventId =
              'ach_reward_${event.userId}_${eval.definition.id}';
          final dupGem = await txn.query(
            GamificationDatabase.gemTransactionsTable,
            columns: ['transaction_id'],
            where: 'event_id = ?',
            whereArgs: [rewardEventId],
            limit: 1,
          );
          if (dupGem.isEmpty) {
            await txn.insert(GamificationDatabase.gemTransactionsTable, {
              'transaction_id': 'gem_$rewardEventId',
              'user_id': event.userId,
              'event_id': rewardEventId,
              'transaction_type': 'ACHIEVEMENT_REWARD',
              'amount': eval.definition.gemReward,
              'reference_id': eval.definition.id,
              'description': 'Thưởng danh hiệu: ${eval.definition.titleVi}',
              'created_at': tsIso,
            });
            gemsAwarded += eval.definition.gemReward;
          }
        }
      }

      // 7. Enqueue into `gamification_sync_queue` for future Stage B sync.
      await txn.insert(
        GamificationDatabase.syncQueueTable,
        {
          'event_id': eventId,
          'user_id': event.userId,
          'event_type': event.activityType.code,
          'payload_json': jsonEncode({
            'event_id': eventId,
            'activity_type': event.activityType.code,
            'xp_delta': xpAwarded,
            'source_id': event.sourceId,
            'created_at': tsIso,
          }),
          'created_at': tsIso,
          'synced': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );

      final totalGemsAfter = await _sumGemsInTxn(txn, event.userId);

      return GamificationEventResult(
        eventId: eventId,
        wasDuplicate: false,
        xpAwarded: xpAwarded,
        capReason: capReason,
        totalXp: totalXpAfter,
        levelBefore: levelBefore,
        levelAfter: levelAfter,
        shouldCelebrateLevelUp: shouldCelebrate,
        newlyUnlockedAchievements: List.unmodifiable(newlyUnlocked),
        gemsAwarded: gemsAwarded,
        totalGems: totalGemsAfter,
      );
    });
  }

  static int _applyActivityCap({
    required GamificationActivityType type,
    required int baseXp,
    required int todayActivityCount,
    required int todayActivityXp,
  }) {
    return switch (type) {
      GamificationActivityType.firstTryCorrect => min(
          baseXp,
          max(0, GamificationConfig.dailyFirstTryXpCap - todayActivityXp),
        ),
      GamificationActivityType.matchingPairs =>
        todayActivityCount >= GamificationConfig.dailyMatchingPairsMaxRounds
            ? 0
            : baseXp,
      GamificationActivityType.wordScramble =>
        todayActivityCount >= GamificationConfig.dailyWordScrambleMaxRounds
            ? 0
            : baseXp,
      GamificationActivityType.sentenceBuilder =>
        todayActivityCount >= GamificationConfig.dailySentenceBuilderMaxRounds
            ? 0
            : baseXp,
      GamificationActivityType.toBePractice =>
        todayActivityCount >= GamificationConfig.dailyToBeMaxLessons
            ? 0
            : baseXp,
      GamificationActivityType.aiCallComplete =>
        todayActivityCount >= GamificationConfig.dailyAiCallMaxSessions
            ? 0
            : baseXp,
      GamificationActivityType.srsReview => min(
          baseXp,
          max(0, GamificationConfig.dailySrsXpCap - todayActivityXp),
        ),
      GamificationActivityType.lessonComplete ||
      GamificationActivityType.grammarPractice ||
      GamificationActivityType.topicTestOut =>
        baseXp,
      GamificationActivityType.pronunciationListen => 0,
    };
  }

  /// Recomputes total XP directly from `xp_transactions` ledger.
  Future<int> recomputeTotalXpFromLedger({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final db = await _dbProvider.database();
    return _sumXpInTxn(db, userId);
  }

  /// Recomputes total Gems directly from `gem_transactions` ledger.
  Future<int> recomputeTotalGemsFromLedger({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final db = await _dbProvider.database();
    return _sumGemsInTxn(db, userId);
  }

  Future<LevelInfo> getLevelInfo({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final totalXp = await recomputeTotalXpFromLedger(userId: userId);
    return LevelEngine.fromTotalXp(totalXp);
  }

  Future<int> getLastCelebratedLevel({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final db = await _dbProvider.database();
    return _getLastCelebratedLevelInTxn(db, userId);
  }

  /// Persists `last_celebrated_level` so a level-up banner is never shown twice.
  Future<void> markLevelCelebrated({
    required int level,
    String userId = GamificationConfig.defaultLocalUserId,
    DateTime? now,
  }) async {
    final db = await _dbProvider.database();
    final current = await _getLastCelebratedLevelInTxn(db, userId);
    final next = level > current ? level : current;
    await db.insert(
      GamificationDatabase.userStateTable,
      {
        'user_id': userId,
        'last_celebrated_level': next,
        'updated_at': (now ?? DateTime.now()).toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<UserAchievementRecord>> listUserAchievements({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final db = await _dbProvider.database();
    final map = await _loadAchievementsInTxn(db, userId);
    return map.values.toList(growable: false);
  }

  Future<List<Map<String, Object?>>> getPendingSyncQueue({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final db = await _dbProvider.database();
    return db.query(
      GamificationDatabase.syncQueueTable,
      where: 'user_id = ? AND synced = 0',
      whereArgs: [userId],
      orderBy: 'queue_id ASC',
    );
  }

  // ── Internal SQLite queries ───────────────────────────────────────────────

  static Future<int> _sumXpInTxn(DatabaseExecutor txn, String userId) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(xp_delta), 0) AS total '
      'FROM ${GamificationDatabase.xpTransactionsTable} '
      'WHERE user_id = ?',
      [userId],
    );
    return rows.isEmpty ? 0 : (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  static Future<int> _sumGemsInTxn(DatabaseExecutor txn, String userId) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS total '
      'FROM ${GamificationDatabase.gemTransactionsTable} '
      'WHERE user_id = ?',
      [userId],
    );
    return rows.isEmpty ? 0 : (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  static Future<int> _sumXpForDayInTxn(
    DatabaseExecutor txn,
    String userId,
    String dayPrefix,
  ) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(xp_delta), 0) AS total '
      'FROM ${GamificationDatabase.xpTransactionsTable} '
      'WHERE user_id = ? AND created_at LIKE ?',
      [userId, '$dayPrefix%'],
    );
    return rows.isEmpty ? 0 : (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  static Future<({int count, int xp})> _activityStatsForDayInTxn(
    DatabaseExecutor txn,
    String userId,
    String activityCode,
    String dayPrefix,
  ) async {
    final rows = await txn.rawQuery(
      'SELECT COUNT(*) AS cnt, COALESCE(SUM(xp_delta), 0) AS total '
      'FROM ${GamificationDatabase.xpTransactionsTable} '
      'WHERE user_id = ? AND activity_type = ? AND created_at LIKE ? AND xp_delta > 0',
      [userId, activityCode, '$dayPrefix%'],
    );
    if (rows.isEmpty) return (count: 0, xp: 0);
    return (
      count: (rows.first['cnt'] as num?)?.toInt() ?? 0,
      xp: (rows.first['total'] as num?)?.toInt() ?? 0,
    );
  }

  static Future<int> _getLastCelebratedLevelInTxn(
    DatabaseExecutor txn,
    String userId,
  ) async {
    final rows = await txn.query(
      GamificationDatabase.userStateTable,
      columns: ['last_celebrated_level'],
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return LevelEngine.minLevel;
    return (rows.first['last_celebrated_level'] as num?)?.toInt() ??
        LevelEngine.minLevel;
  }

  static Future<bool> _tableExists(
    DatabaseExecutor txn,
    String tableName,
  ) async {
    final rows = await txn.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      [tableName],
    );
    return rows.isNotEmpty;
  }

  static Future<void> _syncXpToProfileIfPresent(
    DatabaseExecutor txn,
    int totalXp,
  ) async {
    if (!await _tableExists(txn, 'user_profile_local')) return;
    await txn.insert(
      'user_profile_local',
      {'key': 'xp_total', 'value': totalXp.toString()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<AchievementMetricsSnapshot> _collectMetricsInTxn(
    DatabaseExecutor txn,
    String userId,
  ) async {
    Future<int> countActivities(List<String> codes) async {
      final placeholders = List.filled(codes.length, '?').join(',');
      final rows = await txn.rawQuery(
        'SELECT COUNT(*) AS cnt '
        'FROM ${GamificationDatabase.xpTransactionsTable} '
        'WHERE user_id = ? AND activity_type IN ($placeholders)',
        [userId, ...codes],
      );
      return rows.isEmpty ? 0 : (rows.first['cnt'] as num?)?.toInt() ?? 0;
    }

    final completedSessions = await countActivities(const [
      'lesson_complete',
      'matching_pairs',
      'word_scramble',
      'sentence_builder',
      'to_be_practice',
      'grammar_practice',
    ]);
    final grammarLessons = await countActivities(const [
      'to_be_practice',
      'grammar_practice',
    ]);
    final toBeCompleted = await countActivities(const ['to_be_practice']);
    final sentenceBuilder = await countActivities(const ['sentence_builder']);
    final pronListen = await countActivities(const ['pronunciation_listen']);
    final srsReviews = await countActivities(const ['srs_review']);

    // Vocabulary Master: STRICTLY `status == 'mastered'` in `vocab_progress`.
    int masteredVocab = 0;
    if (await _tableExists(txn, 'vocab_progress')) {
      final rows = await txn.rawQuery(
        "SELECT COUNT(*) AS cnt FROM vocab_progress WHERE status = 'mastered'",
      );
      masteredVocab =
          rows.isEmpty ? 0 : (rows.first['cnt'] as num?)?.toInt() ?? 0;
    }

    // Streak from `user_profile_local`.
    int streakCount = 0;
    if (await _tableExists(txn, 'user_profile_local')) {
      final rows = await txn.query(
        'user_profile_local',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: ['streak_count'],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        streakCount = int.tryParse(rows.first['value'] as String? ?? '') ?? 0;
      }
    }

    return AchievementMetricsSnapshot(
      completedSessionsCount: completedSessions,
      streakCount: streakCount,
      masteredVocabCount: masteredVocab,
      grammarLessonsCount: grammarLessons,
      toBeCompletedCount: toBeCompleted,
      sentenceBuilderCount: sentenceBuilder,
      pronunciationListenCount: pronListen,
      srsReviewCount: srsReviews,
    );
  }

  static Future<Map<String, UserAchievementRecord>> _loadAchievementsInTxn(
    DatabaseExecutor txn,
    String userId,
  ) async {
    final rows = await txn.query(
      GamificationDatabase.userAchievementsTable,
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    final result = <String, UserAchievementRecord>{};
    for (final row in rows) {
      final id = row['achievement_id'] as String;
      result[id] = UserAchievementRecord(
        userId: row['user_id'] as String,
        achievementId: id,
        progress: (row['progress'] as num?)?.toInt() ?? 0,
        status: AchievementStatus.fromCode(row['status'] as String?),
        rewardClaimed: ((row['reward_claimed'] as num?)?.toInt() ?? 0) == 1,
        unlockedAt: DateTime.tryParse(row['unlocked_at'] as String? ?? ''),
      );
    }
    return result;
  }

  /// Computes a local offline UTC+7 [StreakSnapshot] (including 7-day Mon..Sun
  /// calendar strip and today's XP) directly from `xp_transactions` +
  /// `streak_daily_logs`.
  Future<StreakSnapshot> getLocalStreakSnapshot({
    String userId = GamificationConfig.defaultLocalUserId,
    int streakFreezeCount = 0,
    DateTime? nowUtc,
  }) async {
    final db = await _dbProvider.database();
    final txRows = await db.query(
      GamificationDatabase.xpTransactionsTable,
      columns: ['xp_delta', 'created_at'],
      where: 'user_id = ? AND xp_delta > 0',
      whereArgs: [userId],
    );
    final xpByDay = <String, int>{};
    for (final row in txRows) {
      final delta = (row['xp_delta'] as num?)?.toInt() ?? 0;
      final parsed = DateTime.tryParse(row['created_at'] as String? ?? '');
      if (delta <= 0 || parsed == null) continue;
      final vn = parsed.toUtc().add(const Duration(hours: 7));
      final key =
          '${vn.year.toString().padLeft(4, '0')}-${vn.month.toString().padLeft(2, '0')}-${vn.day.toString().padLeft(2, '0')}';
      xpByDay[key] = (xpByDay[key] ?? 0) + delta;
    }

    final frozenDates = <String>{};
    if (await _tableExists(db, 'streak_daily_logs')) {
      final logRows = await db.query(
        'streak_daily_logs',
        columns: ['activity_date'],
        where: "user_id = ? AND status = 'frozen'",
        whereArgs: [userId],
      );
      for (final row in logRows) {
        final d = (row['activity_date'] as String? ?? '').trim();
        if (d.isNotEmpty) frozenDates.add(d);
      }
    }

    return StreakSnapshot.computeLocal(
      xpByDayIso: xpByDay,
      frozenDatesIso: frozenDates,
      streakFreezeCount: streakFreezeCount,
      nowUtc: nowUtc,
    );
  }

  /// Counts total distinct UTC+7 study days with >= 10 valid XP (strictly
  /// excludes frozen days) for the 8-tier Lifetime Rank.
  Future<int> getTotalCompletedStudyDays({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final db = await _dbProvider.database();
    final txRows = await db.query(
      GamificationDatabase.xpTransactionsTable,
      columns: ['xp_delta', 'created_at'],
      where: 'user_id = ? AND xp_delta > 0',
      whereArgs: [userId],
    );
    final xpByDay = <String, int>{};
    for (final row in txRows) {
      final delta = (row['xp_delta'] as num?)?.toInt() ?? 0;
      final parsed = DateTime.tryParse(row['created_at'] as String? ?? '');
      if (delta <= 0 || parsed == null) continue;
      final vn = parsed.toUtc().add(const Duration(hours: 7));
      final key =
          '${vn.year.toString().padLeft(4, '0')}-${vn.month.toString().padLeft(2, '0')}-${vn.day.toString().padLeft(2, '0')}';
      xpByDay[key] = (xpByDay[key] ?? 0) + delta;
    }
    return xpByDay.values.where((xp) => xp >= StreakSnapshot.dailyMinXp).length;
  }

  /// Lists up to [limit] unsynced learning events from `gamification_sync_queue`.
  Future<List<Map<String, dynamic>>> listPendingSyncEvents({
    String userId = GamificationConfig.defaultLocalUserId,
    int limit = 100,
  }) async {
    final db = await _dbProvider.database();
    final rows = await db.query(
      GamificationDatabase.syncQueueTable,
      where: 'user_id = ? AND synced = 0',
      whereArgs: [userId],
      orderBy: 'queue_id ASC',
      limit: limit,
    );
    final events = <Map<String, dynamic>>[];
    for (final row in rows) {
      final payloadRaw = row['payload_json'] as String? ?? '{}';
      Map<String, dynamic> payload = const {};
      try {
        final decoded = jsonDecode(payloadRaw);
        if (decoded is Map<String, dynamic>) payload = decoded;
      } catch (_) {}
      events.add({
        'event_id': row['event_id'] as String,
        'activity_type': payload['activity_type'] ?? row['event_type'],
        'source_id': payload['source_id'],
        'is_correct': payload['is_correct'] ?? true,
        'occurred_at': payload['timestamp'] ?? row['created_at'],
        'metadata': payload['metadata'] is Map ? payload['metadata'] : const {},
      });
    }
    return events;
  }

  /// Marks synced event IDs so they are never re-sent unnecessarily.
  Future<void> markSyncEventsCompleted(List<String> eventIds) async {
    if (eventIds.isEmpty) return;
    final db = await _dbProvider.database();
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in eventIds) {
        batch.update(
          GamificationDatabase.syncQueueTable,
          {'synced': 1},
          where: 'event_id = ?',
          whereArgs: [id],
        );
      }
      await batch.commit(noResult: true);
    });
  }
}
