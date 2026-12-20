import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/profile/data/user_profile_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late SqliteUserProfileRepository repo;

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (d, v) async {
        await d.execute(
            'CREATE TABLE user_profile_local (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        await d.execute('''
          CREATE TABLE local_post_call_reports (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            character_code TEXT NOT NULL,
            duration_seconds INTEGER NOT NULL DEFAULT 0,
            suggestions_json TEXT NOT NULL DEFAULT '{}',
            saved_words_json TEXT NOT NULL DEFAULT '[]',
            created_at TEXT NOT NULL,
            expires_at TEXT NOT NULL
          )
        ''');
        await d.execute('''
          CREATE TABLE vocab_progress (
            vocab_id TEXT PRIMARY KEY,
            status TEXT NOT NULL DEFAULT 'new_',
            ease_factor REAL NOT NULL DEFAULT 2.5,
            interval_days INTEGER NOT NULL DEFAULT 0,
            repetitions INTEGER NOT NULL DEFAULT 0,
            next_review_at TEXT NOT NULL
          )
        ''');
        },
      ),
    );
    repo = SqliteUserProfileRepository(databaseOpener: () async => db);
  });

  tearDown(() async {
    await db.close();
  });

  LocalPostCallReport report({
    DateTime? createdAt,
    int retentionDays = 14,
    String characterCode = 'bunny_gentle',
  }) {
    final t = createdAt ?? DateTime(2026, 1, 1, 10);
    return LocalPostCallReport(
      characterCode: characterCode,
      durationSeconds: 120,
      suggestionsJson: const {
        'tip_vi': 'Tip A',
        'correction_hints_vi': ['A', 'B']
      },
      savedWordsJson: const ['take a break'],
      createdAt: t,
      expiresAt: t.add(Duration(days: retentionDays)),
    );
  }

  group('user_profile_local (key-value profile)', () {
    test('saves and reloads full profile round-trip', () async {
      await repo.saveProfile(const UserProfile(
        displayName: 'Minh',
        isAdultVerified: true,
        cefrLevel: 'A2',
        dailyWordGoal: 10,
        learningGoals: ['Giao tiếp hằng ngày', 'Du lịch'],
        selectedCharacterCode: 'fox_strict',
        onboardingCompleted: true,
        streakCount: 3,
        lastStudyDate: '2026-01-01',
        xpTotal: 150,
      ));

      final loaded = await repo.loadProfile();
      expect(loaded.displayName, 'Minh');
      expect(loaded.isAdultVerified, isTrue);
      expect(loaded.cefrLevel, 'A2');
      expect(loaded.dailyWordGoal, 10);
      expect(loaded.learningGoals, ['Giao tiếp hằng ngày', 'Du lịch']);
      expect(loaded.selectedCharacterCode, 'fox_strict');
      expect(loaded.onboardingCompleted, isTrue);
      expect(loaded.streakCount, 3);
      expect(loaded.lastStudyDate, '2026-01-01');
      expect(loaded.xpTotal, 150);
    });

    test('resetOnboardingState only clears onboarding keys', () async {
      await repo.saveProfile(const UserProfile(
        displayName: 'Minh',
        isAdultVerified: true,
        onboardingCompleted: true,
        streakCount: 2,
        xpTotal: 40,
      ));

      await repo.resetOnboardingState();

      final loaded = await repo.loadProfile();
      expect(loaded.displayName, isEmpty);
      expect(loaded.isAdultVerified, isFalse);
      expect(loaded.onboardingCompleted, isFalse);
      // Learning history / gamification is preserved.
      expect(loaded.streakCount, 2);
      expect(loaded.xpTotal, 40);
    });

    test('deleteAllUserData wipes profile, reports and SRS progress', () async {
      await repo.saveProfile(
          const UserProfile(displayName: 'Minh', onboardingCompleted: true));
      await repo.saveReport(report());
      await db
          .execute("INSERT INTO vocab_progress (vocab_id, status, ease_factor, "
              "interval_days, repetitions, next_review_at) VALUES "
              "('w1', 'learning', 2.5, 1, 1, '2026-01-02')");

      await repo.deleteAllUserData();

      final profile = await repo.loadProfile();
      expect(profile.onboardingCompleted, isFalse);
      expect(await repo.listReports(), isEmpty);
      final progress = await db.query('vocab_progress');
      expect(progress, isEmpty);
    });
  });

  group('local_post_call_reports', () {
    test('saves, lists (newest first) and deletes a single report', () async {
      final r1 = report(createdAt: DateTime(2026, 1, 1));
      final r2 = report(createdAt: DateTime(2026, 1, 5));

      await repo.saveReport(r1);
      await repo.saveReport(r2);

      final all = await repo.listReports();
      expect(all.length, 2);
      expect(all.first.createdAt, DateTime(2026, 1, 5));
      expect(all.first.suggestionsJson['tip_vi'], 'Tip A');
      expect(all.first.savedWordsJson, ['take a break']);
      expect(all.first.daysUntilExpiry, greaterThanOrEqualTo(0));

      await repo.deleteReport(all.first.id!);
      expect((await repo.listReports()).length, 1);
    });

    test('purgeExpiredReports deletes ONLY rows past expires_at', () async {
      final now = DateTime(2026, 1, 15, 12);
      // Expired (created 2026-01-01 + 14 days = expires 2026-01-15 10:00).
      await repo.saveReport(report(createdAt: DateTime(2026, 1, 1, 10)));
      // Still valid.
      await repo.saveReport(report(createdAt: DateTime(2026, 1, 10)));

      final deleted = await repo.purgeExpiredReports(now: now);
      expect(deleted, 1);

      final remaining = await repo.listReports();
      expect(remaining.length, 1);
      expect(remaining.first.createdAt, DateTime(2026, 1, 10));
    });

    test('retention window enforced between 7 and 30 days', () {
      expect(() => SqliteUserProfileRepository(retentionDays: 6),
          throwsA(isA<AssertionError>()));
      expect(() => SqliteUserProfileRepository(retentionDays: 31),
          throwsA(isA<AssertionError>()));
      expect(SqliteUserProfileRepository(retentionDays: 14).retentionDays, 14);
      expect(SqliteUserProfileRepository(retentionDays: 7).retentionDays, 7);
      expect(SqliteUserProfileRepository(retentionDays: 30).retentionDays, 30);
    });

    test('report toMap/fromMap JSON round-trip preserves payload', () {
      final r = report(createdAt: DateTime(2026, 1, 1, 8, 30));
      final restored = LocalPostCallReport.fromMap(r.toMap());
      expect(restored.characterCode, 'bunny_gentle');
      expect(restored.durationSeconds, 120);
      expect(restored.suggestionsJson['correction_hints_vi'], ['A', 'B']);
      expect(restored.savedWordsJson, ['take a break']);
      expect(restored.createdAt, r.createdAt);
      expect(restored.expiresAt, r.expiresAt);
    });
  });
}
