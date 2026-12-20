import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/core/audio/vocab_audio_service.dart';
import 'package:lingo_ai/core/theme.dart';
import 'package:lingo_ai/features/ai_call/data/ai_call_service.dart';
import 'package:lingo_ai/features/home/presentation/home_screen.dart';
import 'package:lingo_ai/features/profile/data/user_profile_repository.dart';
import 'package:lingo_ai/features/profile/presentation/profile_screen.dart';
import 'package:lingo_ai/features/vocabulary/data/vocab_repository.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';
import 'package:lingo_ai/features/vocabulary/presentation/flashcard_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _SilentAudioService implements VocabAudioService {
  @override
  Future<void> dispose() async {}

  @override
  Future<AudioPlaybackResult> speakSentence(String sentence,
          {String? audioUrl}) async =>
      const AudioPlaybackResult.success();

  @override
  Future<AudioPlaybackResult> speakSlow(String word,
          {String? audioUrl}) async =>
      const AudioPlaybackResult.success();

  @override
  Future<AudioPlaybackResult> speakWithSpeed(String text,
          {double speedMultiplier = 1.0, String? audioUrl}) async =>
      const AudioPlaybackResult.success();

  @override
  Future<AudioPlaybackResult> speakWord(String word,
          {String? audioUrl}) async =>
      const AudioPlaybackResult.success();

  @override
  Future<void> stop() async {}
}

void main() {
  group('ThemeMode & FontScale persistence + ProfileScreen selectors', () {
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
          },
        ),
      );
      repo = SqliteUserProfileRepository(databaseOpener: () async => db);
    });

    tearDown(() => db.close());

    testWidgets(
        'switching Giao diện (dark/light) and Cỡ chữ (large) persists immediately',
        (tester) async {
      var notifyCount = 0;

      await tester.pumpWidget(MaterialApp(
        theme: LingoTheme.light(),
        darkTheme: LingoTheme.dark(),
        home: ProfileScreen(
          profile: await repo.loadProfile(),
          profileRepository: repo,
          onProfileChanged: () => notifyCount++,
        ),
      ));
      await tester.pumpAndSettle();

      // Default is system / normal.
      final initial = await repo.loadProfile();
      expect(initial.resolvedThemeMode, ThemeMode.system);
      expect(initial.fontScaleFactor, 1.0);

      // Select Dark mode.
      await tester.scrollUntilVisible(
        find.text('Tối'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tối'));
      await tester.pumpAndSettle();

      // Select Large font (+15%).
      await tester.scrollUntilVisible(
        find.text('Lớn (+15%)'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lớn (+15%)'));
      await tester.pumpAndSettle();

      final updated = await repo.loadProfile();
      expect(updated.themeMode, 'dark');
      expect(updated.resolvedThemeMode, ThemeMode.dark);
      expect(updated.fontScale, 'large');
      expect(updated.fontScaleFactor, 1.15);
      expect(notifyCount, 2);

      // Switch to Light mode and verify.
      await tester.ensureVisible(find.text('Sáng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sáng'));
      await tester.pumpAndSettle();
      final lightProfile = await repo.loadProfile();
      expect(lightProfile.resolvedThemeMode, ThemeMode.light);
    });
  });

  group('HomeScreen greeting, progress ring & AI Call CTA', () {
    late Directory tempDir;
    late LocalVocabRepository vocabRepo;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('lingo_home_test_');
      vocabRepo = LocalVocabRepository(
        packPath: 'assets/data/vocab_en_a1_a2_beta_300.json',
        storePath: '${tempDir.path}${Platform.pathSeparator}progress.json',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('HomeGreetingHelper selects morning/afternoon/evening accurately', () {
      expect(HomeGreetingHelper.greetingForHour(8, 'Lan'),
          'Chào buổi sáng, Lan!');
      expect(HomeGreetingHelper.greetingForHour(15, 'Minh'),
          'Chào buổi chiều, Minh!');
      expect(HomeGreetingHelper.greetingForHour(20, ''), 'Chào buổi tối!');
    });

    testWidgets(
        'renders time-of-day greeting, circular progress ring, and AI Call CTA',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: LingoTheme.light(),
        home: Scaffold(
          body: HomeScreen(
            vocabRepository: vocabRepo,
            audioService: _SilentAudioService(),
            aiCallService: MockAiCallService(),
            profile: const UserProfile(
              displayName: 'Hương',
              cefrLevel: 'A2',
              streakCount: 5,
              dailyWordGoal: 10,
              onboardingCompleted: true,
            ),
            nowProvider: () => DateTime(2026, 12, 18, 9, 30),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Chào buổi sáng, Hương!'), findsOneWidget);
      expect(find.text('A2'), findsOneWidget);
      expect(find.text('5 ngày'), findsOneWidget);
      expect(find.byKey(const ValueKey('home_progress_ring')), findsOneWidget);
      expect(find.text('Tiến độ học hôm nay'), findsOneWidget);
      expect(find.text('Gọi AI luyện nói ngay'), findsOneWidget);
      expect(find.text('Học từ mới'), findsOneWidget);
    });
  });

  group('FlashcardScreen 3D flip animation', () {
    testWidgets('flips smoothly between front and back without losing state',
        (tester) async {
      const item = VocabItem(
        id: 'f1',
        word: 'morning',
        phoneticIpa: '/ˈmɔːrnɪŋ/',
        partOfSpeech: 'noun',
        meaningVi: 'buổi sáng',
        exampleSentence: 'Good morning, friend!',
        exampleTranslationVi: 'Chào buổi sáng, bạn nhé!',
        topic: 'greetings',
        dayIndex: 1,
      );

      await tester.pumpWidget(MaterialApp(
        theme: LingoTheme.light(),
        home: FlashcardScreen(
          cards: [
            MapEntry(
              item,
              SrsState(vocabId: item.id, nextReviewAt: DateTime(2026)),
            ),
          ],
          audioService: _SilentAudioService(),
          resultToRating: (_) => SrsRating.good,
          onReviewed: (_, __) {},
          onFinish: () {},
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('morning'), findsOneWidget);
      expect(find.text('buổi sáng'), findsNothing);

      // Tap card text -> 3D flips to back face.
      await tester.tap(find.text('Chạm thẻ để xem nghĩa'));
      await tester.pumpAndSettle();
      expect(find.text('buổi sáng'), findsOneWidget);
      expect(find.text('Nghe câu ví dụ'), findsOneWidget);

      // Tap back face text -> flips back to front face.
      await tester.tap(find.text('buổi sáng'));
      await tester.pumpAndSettle();
      expect(find.text('morning'), findsOneWidget);
      expect(find.text('Nghe từ'), findsOneWidget);
    });
  });
}
