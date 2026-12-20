import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/app_config.dart';

/// Local user profile stored as a key-value table (MVP v1.0, offline-first).
///
/// Keys persisted in `user_profile_local`:
/// `display_name`, `is_adult_verified`, `cefr_level`, `daily_word_goal`,
/// `learning_goals` (JSON array), `selected_character_code`,
/// `onboarding_completed`, `streak_count`, `last_study_date`, `xp_total`.
class UserProfile {
  final String displayName;
  final bool isAdultVerified;
  final String cefrLevel;
  final int dailyWordGoal;
  final List<String> learningGoals;
  final String selectedCharacterCode;
  final bool onboardingCompleted;
  final int streakCount;
  final String? lastStudyDate;
  final int xpTotal;

  /// `'system'` (default) | `'light'` | `'dark'`.
  final String themeMode;

  /// `'normal'` (`1.0`, default) | `'large'` (`1.15` for ages 35–60+).
  final String fontScale;

  /// YYYY-MM-DD of the most recent weekly Streak Freeze used (max 1/week).
  final String? lastFreezeDate;

  /// Badge milestones persisted locally in `user_profile_local`.
  final bool toBeCompleted;
  final bool aiCallCompleted;

  /// Tactile haptic feedback preference (default ON, toggleable in Profile).
  final bool hapticsEnabled;

  /// Up to 3 unlocked achievement IDs pinned to the Hero Profile Card.
  final List<String> pinnedAchievements;

  /// Cumulative lifetime AI speaking seconds (numeric counter only; zero PII).
  final int totalAiCallSeconds;

  /// Daily study reminder preferences (opt-in local notification).
  final bool reminderEnabled;
  final String reminderTime;

  /// Default TTS playback speed (`true` = slow, `false` = normal).
  final bool defaultTtsSlow;

  /// Local post-call report retention window (`7`, `14`, or `30` days).
  final int reportRetentionDays;

  /// Whether the Beta tester tapped "Quan tâm gói Premium".
  final bool premiumInterestRecorded;

  /// Rex's 2-level personality intensity (`'moderate'` | `'max_roast'`).
  final String rexRoastLevel;

  /// Floating Mini Boss Closed Beta feedback mascot toggle (default ON).
  final bool miniBossEnabled;

  const UserProfile({
    this.displayName = '',
    this.isAdultVerified = false,
    this.cefrLevel = 'A1',
    this.dailyWordGoal = AppConfig.defaultDailyWordGoal,
    this.learningGoals = const [],
    this.selectedCharacterCode = 'bunny_gentle',
    this.onboardingCompleted = false,
    this.streakCount = 0,
    this.lastStudyDate,
    this.xpTotal = 0,
    this.themeMode = 'system',
    this.fontScale = 'normal',
    this.lastFreezeDate,
    this.toBeCompleted = false,
    this.aiCallCompleted = false,
    this.hapticsEnabled = true,
    this.pinnedAchievements = const [],
    this.totalAiCallSeconds = 0,
    this.reminderEnabled = false,
    this.reminderTime = '20:30',
    this.defaultTtsSlow = false,
    this.reportRetentionDays = AppConfig.reportRetentionDays,
    this.premiumInterestRecorded = false,
    this.rexRoastLevel = 'moderate',
    this.miniBossEnabled = true,
  });

  ThemeMode get resolvedThemeMode => switch (themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  double get fontScaleFactor => fontScale == 'large' ? 1.15 : 1.0;

  UserProfile copyWith({
    String? displayName,
    bool? isAdultVerified,
    String? cefrLevel,
    int? dailyWordGoal,
    List<String>? learningGoals,
    String? selectedCharacterCode,
    bool? onboardingCompleted,
    int? streakCount,
    String? lastStudyDate,
    bool clearLastStudyDate = false,
    int? xpTotal,
    String? themeMode,
    String? fontScale,
    String? lastFreezeDate,
    bool clearLastFreezeDate = false,
    bool? toBeCompleted,
    bool? aiCallCompleted,
    bool? hapticsEnabled,
    List<String>? pinnedAchievements,
    int? totalAiCallSeconds,
    bool? reminderEnabled,
    String? reminderTime,
    bool? defaultTtsSlow,
    int? reportRetentionDays,
    bool? premiumInterestRecorded,
    String? rexRoastLevel,
    bool? miniBossEnabled,
  }) =>
      UserProfile(
        displayName: displayName ?? this.displayName,
        isAdultVerified: isAdultVerified ?? this.isAdultVerified,
        cefrLevel: cefrLevel ?? this.cefrLevel,
        dailyWordGoal: dailyWordGoal ?? this.dailyWordGoal,
        learningGoals: learningGoals ?? this.learningGoals,
        selectedCharacterCode:
            selectedCharacterCode ?? this.selectedCharacterCode,
        onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
        streakCount: streakCount ?? this.streakCount,
        lastStudyDate:
            clearLastStudyDate ? null : (lastStudyDate ?? this.lastStudyDate),
        xpTotal: xpTotal ?? this.xpTotal,
        themeMode: themeMode ?? this.themeMode,
        fontScale: fontScale ?? this.fontScale,
        lastFreezeDate: clearLastFreezeDate
            ? null
            : (lastFreezeDate ?? this.lastFreezeDate),
        toBeCompleted: toBeCompleted ?? this.toBeCompleted,
        aiCallCompleted: aiCallCompleted ?? this.aiCallCompleted,
        hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
        pinnedAchievements: pinnedAchievements ?? this.pinnedAchievements,
        totalAiCallSeconds: totalAiCallSeconds ?? this.totalAiCallSeconds,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderTime: reminderTime ?? this.reminderTime,
        defaultTtsSlow: defaultTtsSlow ?? this.defaultTtsSlow,
        reportRetentionDays: reportRetentionDays ?? this.reportRetentionDays,
        premiumInterestRecorded:
            premiumInterestRecorded ?? this.premiumInterestRecorded,
        rexRoastLevel: rexRoastLevel ?? this.rexRoastLevel,
        miniBossEnabled: miniBossEnabled ?? this.miniBossEnabled,
      );
}

/// Result of evaluating weekly Streak Freeze when the learner opens the app.
class StreakFreezeResult {
  final UserProfile profile;
  final bool freezeApplied;
  final bool streakReset;
  final String? messageVi;

  const StreakFreezeResult({
    required this.profile,
    this.freezeApplied = false,
    this.streakReset = false,
    this.messageVi,
  });
}

/// Pure, deterministic Streak + weekly Streak Freeze engine (1 free freeze/week).
class StreakFreezeEngine {
  const StreakFreezeEngine._();

  static String isoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime _dayOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static DateTime? _parseIsoDay(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) return null;
    return _dayOnly(parsed);
  }

  /// Returns `true` when [a] and [b] fall in the same Monday-based calendar week.
  static bool isSameWeek(DateTime a, DateTime b) {
    final da = _dayOnly(a);
    final db = _dayOnly(b);
    final startA = da.subtract(Duration(days: da.weekday - 1));
    final startB = db.subtract(Duration(days: db.weekday - 1));
    return startA == startB;
  }

  /// Whether the free weekly Streak Freeze is still available during [now]'s week.
  static bool isFreezeAvailable(UserProfile profile, DateTime now) {
    final lastFreeze = _parseIsoDay(profile.lastFreezeDate);
    if (lastFreeze == null) return true;
    return !isSameWeek(lastFreeze, now);
  }

  /// Evaluates streak continuity on app open:
  /// - 0 or 1 day gap (studied today or yesterday): streak intact.
  /// - Exactly 2 calendar days gap (missed 1 full day): auto-applies free
  ///   weekly Streak Freeze if not yet used this week; otherwise resets to 0.
  /// - 3+ calendar days gap (missed 2+ full days): resets streak to 0.
  static StreakFreezeResult evaluateOnAppOpen({
    required UserProfile profile,
    required DateTime now,
  }) {
    if (profile.streakCount <= 0) {
      return StreakFreezeResult(profile: profile);
    }
    final lastStudy = _parseIsoDay(profile.lastStudyDate);
    if (lastStudy == null) {
      return StreakFreezeResult(profile: profile);
    }
    final today = _dayOnly(now);
    final gapDays = today.difference(lastStudy).inDays;

    if (gapDays <= 1) {
      return StreakFreezeResult(profile: profile);
    }

    if (gapDays == 2 && isFreezeAvailable(profile, today)) {
      final yesterday = today.subtract(const Duration(days: 1));
      final updated = profile.copyWith(
        lastStudyDate: isoDate(yesterday),
        lastFreezeDate: isoDate(today),
      );
      return StreakFreezeResult(
        profile: updated,
        freezeApplied: true,
        messageVi:
            'Lá chắn Streak đã tự động bảo vệ chuỗi ${profile.streakCount} ngày '
            'của bạn sau 1 ngày nghỉ! Hôm nay học nhẹ 3 phút nhé.',
      );
    }

    final reset = profile.copyWith(streakCount: 0);
    return StreakFreezeResult(
      profile: reset,
      streakReset: true,
    );
  }

  /// Records a completed study session on [now]: updates `streakCount`,
  /// `lastStudyDate`, and adds [xpDelta] to `xpTotal`.
  static UserProfile recordStudy({
    required UserProfile profile,
    required DateTime now,
    int xpDelta = 0,
  }) {
    final today = _dayOnly(now);
    final todayIso = isoDate(today);
    final lastStudy = _parseIsoDay(profile.lastStudyDate);

    int nextStreak;
    if (lastStudy == null) {
      nextStreak = 1;
    } else {
      final gapDays = today.difference(lastStudy).inDays;
      if (gapDays <= 0) {
        nextStreak = profile.streakCount < 1 ? 1 : profile.streakCount;
      } else if (gapDays == 1) {
        nextStreak = profile.streakCount + 1;
      } else if (gapDays == 2 && isFreezeAvailable(profile, today)) {
        nextStreak = profile.streakCount + 1;
      } else {
        nextStreak = 1;
      }
    }

    return profile.copyWith(
      streakCount: nextStreak,
      lastStudyDate: todayIso,
      xpTotal: profile.xpTotal + (xpDelta > 0 ? xpDelta : 0),
    );
  }
}

/// Local post-call report persisted ONLY for `Learning Mode` calls
/// (`Vocabulary-Only Memory` — never contains raw conversation transcripts).
class LocalPostCallReport {
  final int? id;
  final String characterCode;
  final int durationSeconds;
  final Map<String, dynamic> suggestionsJson;
  final List<String> savedWordsJson;
  final DateTime createdAt;
  final DateTime expiresAt;

  const LocalPostCallReport({
    this.id,
    required this.characterCode,
    required this.durationSeconds,
    required this.suggestionsJson,
    required this.savedWordsJson,
    required this.createdAt,
    required this.expiresAt,
  });

  int get daysUntilExpiry {
    final diff = expiresAt.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff;
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'character_code': characterCode,
        'duration_seconds': durationSeconds,
        'suggestions_json': jsonEncode(suggestionsJson),
        'saved_words_json': jsonEncode(savedWordsJson),
        'created_at': createdAt.toIso8601String(),
        'expires_at': expiresAt.toIso8601String(),
      };

  factory LocalPostCallReport.fromMap(Map<String, dynamic> map) =>
      LocalPostCallReport(
        id: map['id'] as int?,
        characterCode: map['character_code'] as String? ?? 'bunny_gentle',
        durationSeconds: (map['duration_seconds'] as num?)?.toInt() ?? 0,
        suggestionsJson: _decodeJson(map['suggestions_json'] as String?),
        savedWordsJson: _decodeList(map['saved_words_json'] as String?),
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.now(),
        expiresAt: DateTime.tryParse(map['expires_at'] as String? ?? '') ??
            DateTime.now().add(
              const Duration(days: AppConfig.reportRetentionDays),
            ),
      );

  static Map<String, dynamic> _decodeJson(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : const {};
  }

  static List<String> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded.map((e) => e.toString()).toList();
    }
    return const [];
  }
}

/// SQLite-backed local storage for user profile + local post-call reports.
///
/// - Uses the SAME database file as `SqliteVocabRepository` so profile and
///   reports live in one local store, while `vocab_meta`, `vocab_items` and
///   `vocab_progress` tables stay untouched.
/// - Auto-purges expired `local_post_call_reports` on every app open.
/// - NEVER stores conversation transcripts.
class SqliteUserProfileRepository {
  static const String _dbName = 'lingo_ai_vocab.db';
  static const String profileTable = 'user_profile_local';
  static const String reportTable = 'local_post_call_reports';

  final Future<Database> Function()? _databaseOpener;
  final int retentionDays;
  Database? _db;

  SqliteUserProfileRepository({
    Future<Database> Function()? databaseOpener,
    int? retentionDays,
  })  : _databaseOpener = databaseOpener,
        retentionDays = retentionDays ?? AppConfig.reportRetentionDays {
    assert(
      this.retentionDays >= AppConfig.reportRetentionMinDays &&
          this.retentionDays <= AppConfig.reportRetentionMaxDays,
      'reportRetentionDays must be within 7–30',
    );
  }

  Future<Database> _database() async {
    if (_db != null && _db!.isOpen) return _db!;
    final opener = _databaseOpener;
    if (opener != null) {
      _db = await opener();
      return _db!;
    }
    final dbDir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbDir, _dbName),
      version: 1,
      onCreate: (db, version) => _createSchema(db),
    );
    await _ensureTables(_db!);
    return _db!;
  }

  static Future<void> _createSchema(Database db) => _ensureTables(db);

  static Future<void> _ensureTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $profileTable (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $reportTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        character_code TEXT NOT NULL,
        duration_seconds INTEGER NOT NULL DEFAULT 0,
        suggestions_json TEXT NOT NULL DEFAULT '{}',
        saved_words_json TEXT NOT NULL DEFAULT '[]',
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_local_post_call_reports_expires_at
      ON $reportTable (expires_at)
    ''');
  }

  // ── Auto-cleanup ──────────────────────────────────────────────────────────

  /// Deletes only rows of `local_post_call_reports` past `expires_at`.
  /// Returns number of deleted rows. Called automatically on every app open
  /// (see `HomeShell`) and available for manual tests.
  Future<int> purgeExpiredReports({DateTime? now}) async {
    final db = await _database();
    final t = now ?? DateTime.now();
    return db.delete(
      reportTable,
      where: 'expires_at <= ?',
      whereArgs: [t.toIso8601String()],
    );
  }

  /// Immediately purges local reports older than [days] when the learner
  /// shortens their report retention window (7 / 14 / 30 days).
  Future<int> purgeReportsOlderThan(int days, {DateTime? now}) async {
    final db = await _database();
    final cutoff = (now ?? DateTime.now()).subtract(Duration(days: days));
    return db.delete(
      reportTable,
      where: 'created_at <= ?',
      whereArgs: [cutoff.toIso8601String()],
    );
  }

  // ── Post-call reports (Learning Mode ONLY) ───────────────────────────────

  Future<int> saveReport(LocalPostCallReport report) async {
    final db = await _database();
    return db.insert(reportTable, report.toMap());
  }

  Future<List<LocalPostCallReport>> listReports() async {
    final db = await _database();
    final rows = await db.query(
      reportTable,
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(LocalPostCallReport.fromMap).toList();
  }

  Future<int> deleteReport(int id) async {
    final db = await _database();
    return db.delete(reportTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteAllReports() async {
    final db = await _database();
    return db.delete(reportTable);
  }

  // ── User profile (key-value) ──────────────────────────────────────────────

  Future<String?> readValue(String key) async {
    final db = await _database();
    final rows = await db.query(
      profileTable,
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> writeValues(Map<String, String?> values) async {
    final db = await _database();
    await db.transaction((txn) async {
      for (final entry in values.entries) {
        if (entry.value == null) {
          await txn.delete(
            profileTable,
            where: 'key = ?',
            whereArgs: [entry.key],
          );
        } else {
          await txn.insert(
            profileTable,
            {'key': entry.key, 'value': entry.value},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  Future<UserProfile> loadProfile() async {
    final db = await _database();
    final rows = await db.query(profileTable);
    final map = {
      for (final r in rows) r['key'] as String: r['value'] as String?
    };
    String? s(String key) => map[key];
    int? i(String key) => map[key] == null ? null : int.tryParse(map[key]!);
    bool b(String key) => map[key] == '1' || map[key] == 'true';
    List<String> list(String key) {
      final raw = map[key];
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
      return const [];
    }

    return UserProfile(
      displayName: s('display_name') ?? '',
      isAdultVerified: b('is_adult_verified'),
      cefrLevel: s('cefr_level') ?? 'A1',
      dailyWordGoal: i('daily_word_goal') ?? AppConfig.defaultDailyWordGoal,
      learningGoals: list('learning_goals'),
      selectedCharacterCode: s('selected_character_code') ?? 'bunny_gentle',
      onboardingCompleted: b('onboarding_completed'),
      streakCount: i('streak_count') ?? 0,
      lastStudyDate: s('last_study_date'),
      xpTotal: i('xp_total') ?? 0,
      themeMode: _normalizeThemeMode(s('theme_mode')),
      fontScale: s('font_scale') == 'large' ? 'large' : 'normal',
      lastFreezeDate: s('last_freeze_date'),
      toBeCompleted: b('to_be_completed'),
      aiCallCompleted: b('ai_call_completed'),
      hapticsEnabled: s('haptics_enabled') == null ? true : b('haptics_enabled'),
      pinnedAchievements: list('pinned_achievements').take(3).toList(),
      totalAiCallSeconds: i('total_ai_call_seconds') ?? 0,
      reminderEnabled: b('reminder_enabled'),
      reminderTime: s('reminder_time') ?? '20:30',
      defaultTtsSlow: b('default_tts_slow'),
      reportRetentionDays: i('report_retention_days') ?? AppConfig.reportRetentionDays,
      premiumInterestRecorded: b('premium_interest_recorded'),
      rexRoastLevel: s('rex_roast_level') == 'max_roast' ? 'max_roast' : 'moderate',
      miniBossEnabled: s('mini_boss_enabled') != '0',
    );
  }

  static String _normalizeThemeMode(String? raw) {
    return switch (raw) {
      'light' => 'light',
      'dark' => 'dark',
      _ => 'system',
    };
  }

  Future<void> saveProfile(UserProfile profile) => writeValues({
        'display_name': profile.displayName,
        'is_adult_verified': profile.isAdultVerified ? '1' : '0',
        'cefr_level': profile.cefrLevel,
        'daily_word_goal': profile.dailyWordGoal.toString(),
        'learning_goals': jsonEncode(profile.learningGoals),
        'selected_character_code': profile.selectedCharacterCode,
        'onboarding_completed': profile.onboardingCompleted ? '1' : '0',
        'streak_count': profile.streakCount.toString(),
        'last_study_date': profile.lastStudyDate,
        'xp_total': profile.xpTotal.toString(),
        'theme_mode': profile.themeMode,
        'font_scale': profile.fontScale,
        'last_freeze_date': profile.lastFreezeDate,
        'to_be_completed': profile.toBeCompleted ? '1' : '0',
        'ai_call_completed': profile.aiCallCompleted ? '1' : '0',
        'haptics_enabled': profile.hapticsEnabled ? '1' : '0',
        'pinned_achievements': jsonEncode(profile.pinnedAchievements.take(3).toList()),
        'total_ai_call_seconds': profile.totalAiCallSeconds.toString(),
        'reminder_enabled': profile.reminderEnabled ? '1' : '0',
        'reminder_time': profile.reminderTime,
        'default_tts_slow': profile.defaultTtsSlow ? '1' : '0',
        'report_retention_days': profile.reportRetentionDays.toString(),
        'premium_interest_recorded': profile.premiumInterestRecorded ? '1' : '0',
        'rex_roast_level': profile.rexRoastLevel,
      'mini_boss_enabled': profile.miniBossEnabled ? '1' : '0',
      });

  /// Evaluates Streak Freeze on app open and persists any state change.
  Future<StreakFreezeResult> applyStreakFreezeIfNeeded({DateTime? now}) async {
    final profile = await loadProfile();
    final result = StreakFreezeEngine.evaluateOnAppOpen(
      profile: profile,
      now: now ?? DateTime.now(),
    );
    if (result.freezeApplied || result.streakReset) {
      await writeValues({
        'streak_count': result.profile.streakCount.toString(),
        'last_study_date': result.profile.lastStudyDate,
        'last_freeze_date': result.profile.lastFreezeDate,
      });
    }
    return result;
  }

  /// Records a completed study session: updates streak, `last_study_date`,
  /// and increments `xp_total` by [xpDelta].
  Future<UserProfile> recordStudySession({
    int xpDelta = 0,
    DateTime? now,
  }) async {
    final profile = await loadProfile();
    final updated = StreakFreezeEngine.recordStudy(
      profile: profile,
      now: now ?? DateTime.now(),
      xpDelta: xpDelta,
    );
    await writeValues({
      'streak_count': updated.streakCount.toString(),
      'last_study_date': updated.lastStudyDate,
      'xp_total': updated.xpTotal.toString(),
    });
    return updated;
  }

  Future<void> markToBeCompleted() =>
      writeValues(const {'to_be_completed': '1'});

  Future<void> markAiCallCompleted() =>
      writeValues(const {'ai_call_completed': '1'});

  /// Resets ONLY onboarding state (Closed Beta "Restart Onboarding" entry).
  /// Never touches vocabulary progress, reports, or personal data.
  Future<void> resetOnboardingState() => writeValues(const {
        'display_name': null,
        'is_adult_verified': null,
        'learning_goals': null,
        'selected_character_code': null,
        'onboarding_completed': null,
      });

  /// Full local wipe: profile, onboarding, local reports, SRS progress.
  /// Keeps the vocabulary pack (public content) intact. Hook for the future
  /// `DELETE /v1/account` backend call.
  Future<void> deleteAllUserData() async {
    final db = await _database();
    await db.execute('DELETE FROM $profileTable');
    await db.execute('DELETE FROM $reportTable');
    await db.execute('DELETE FROM vocab_progress');
  }

  /// Closes the underlying database when this repository owns it.
  Future<void> closeInternal() async {
    await _db?.close();
    _db = null;
  }
}
