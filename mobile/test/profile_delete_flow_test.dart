import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/profile/data/user_profile_repository.dart';
import 'package:lingo_ai/features/profile/presentation/profile_screen.dart';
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
          }),
    );
    repo = SqliteUserProfileRepository(databaseOpener: () async => db);
  });

  tearDown(() => db.close());

  UserProfile sampleProfile() => const UserProfile(
        displayName: 'Minh',
        isAdultVerified: true,
        cefrLevel: 'A2',
        dailyWordGoal: 10,
        onboardingCompleted: true,
        streakCount: 4,
        xpTotal: 90,
      );

  Future<void> pumpProfile(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ProfileScreen(
        profile: await repo.loadProfile(),
        profileRepository: repo,
        onProfileChanged: () {},
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> scrollAndTap(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('2-step confirm delete wipes profile, reports and SRS progress',
      (tester) async {
    // Seed data that must be wiped.
    await repo.saveProfile(sampleProfile());
    await repo.saveReport(LocalPostCallReport(
      characterCode: 'bunny_gentle',
      durationSeconds: 90,
      suggestionsJson: const {'tip_vi': 'T'},
      savedWordsJson: const ['hello'],
      createdAt: DateTime(2026, 1, 1),
      expiresAt: DateTime(2026, 1, 15),
    ));
    await db
        .execute("INSERT INTO vocab_progress (vocab_id, status, ease_factor, "
            "interval_days, repetitions, next_review_at) VALUES "
            "('w1', 'learning', 2.5, 1, 1, '2026-01-02')");

    await pumpProfile(tester);

    // Step 1 dialog.
    await scrollAndTap(tester, find.text('Xóa tài khoản & toàn bộ dữ liệu'));
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();

    // Step 2 dialog — final confirmation.
    await tester.tap(find.text('XÓA HẾT'));
    await tester.pumpAndSettle();

    expect(await repo.listReports(), isEmpty);
    final profile = await repo.loadProfile();
    expect(profile.onboardingCompleted, isFalse);
    expect(profile.displayName, isEmpty);
    expect(profile.streakCount, 0);
    final progress = await db.query('vocab_progress');
    expect(progress, isEmpty);
  });

  testWidgets('delete cancel keeps all data intact', (tester) async {
    await repo.saveProfile(sampleProfile());
    await pumpProfile(tester);

    await scrollAndTap(tester, find.text('Xóa tài khoản & toàn bộ dữ liệu'));
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    final profile = await repo.loadProfile();
    expect(profile.onboardingCompleted, isTrue);
    expect(profile.displayName, 'Minh');
  });

  testWidgets('Restart Onboarding (Closed Beta) resets onboarding only',
      (tester) async {
    await repo.saveProfile(sampleProfile());
    await repo.saveReport(LocalPostCallReport(
      characterCode: 'fox_strict',
      durationSeconds: 60,
      suggestionsJson: const {},
      savedWordsJson: const [],
      createdAt: DateTime(2026, 1, 1),
      expiresAt: DateTime(2026, 1, 15),
    ));
    await pumpProfile(tester);

    await scrollAndTap(tester, find.text('Chạy lại Onboarding (Closed Beta)'));
    await tester.tap(find.text('Chạy lại'));
    await tester.pumpAndSettle();

    final profile = await repo.loadProfile();
    expect(profile.onboardingCompleted, isFalse);
    // Learning data is preserved.
    expect(profile.streakCount, 4);
    expect(profile.xpTotal, 90);
    expect(await repo.listReports(), hasLength(1));
  });

  testWidgets('quick edit & save profile persists name/level/pace/character',
      (tester) async {
    await pumpProfile(tester);

    final nameField = find.byKey(const ValueKey('profile_name_field'));
    await tester.scrollUntilVisible(
      nameField,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(nameField, 'Hà');

    await scrollAndTap(tester, find.text('Rex'));
    await scrollAndTap(tester, find.text('A2'));
    await scrollAndTap(tester, find.text('20 từ'));
    await scrollAndTap(tester, find.text('Lưu thay đổi hồ sơ'));

    final profile = await repo.loadProfile();
    expect(profile.displayName, 'Hà');
    expect(profile.cefrLevel, 'A2');
    expect(profile.dailyWordGoal, 20);
    expect(profile.selectedCharacterCode, 'fox_strict');
  });
}
