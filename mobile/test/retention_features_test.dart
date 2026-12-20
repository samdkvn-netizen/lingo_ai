import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/core/audio/vocab_audio_service.dart';
import 'package:lingo_ai/features/ai_call/data/ai_call_service.dart';
import 'package:lingo_ai/features/ai_call/presentation/avatar_2d_widget.dart';
import 'package:lingo_ai/features/grammar_basics/data/grammar_decks.dart';
import 'package:lingo_ai/features/grammar_basics/presentation/grammar_deck_practice_screen.dart';
import 'package:lingo_ai/features/profile/data/user_profile_repository.dart';
import 'package:lingo_ai/features/progress/domain/badges.dart';
import 'package:lingo_ai/features/situations/data/mini_situations.dart';
import 'package:lingo_ai/features/situations/presentation/mini_situations_screen.dart';
import 'package:lingo_ai/features/vocabulary/data/vocab_repository.dart';
import 'package:lingo_ai/features/vocabulary/presentation/quick_daily_session_screen.dart';
import 'package:lingo_ai/features/vocabulary/presentation/widgets/word_tile_builder.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeAudio implements VocabAudioService {
  final List<String> spokenWords = [];
  final List<String> spokenSentences = [];
  int stopCount = 0;

  @override
  Future<void> dispose() async {
    await stop();
  }

  @override
  Future<AudioPlaybackResult> speakSentence(String sentence,
      {String? audioUrl}) async {
    spokenSentences.add(sentence);
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakSlow(String word,
      {String? audioUrl}) async {
    spokenWords.add(word);
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakWithSpeed(String text,
      {double speedMultiplier = 1.0, String? audioUrl}) async {
    spokenSentences.add(text);
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakWord(String word,
      {String? audioUrl}) async {
    spokenWords.add(word);
    return const AudioPlaybackResult.success();
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

void main() {
  group('StreakFreezeEngine & 6 Badges', () {
    test('auto-protects streak after 1 missed day (max 1/week), resets on 2+ missed days',
        () {
      // Studied Monday 2026-12-14, opened Wednesday 2026-12-16 (1 missed day).
      const active = UserProfile(
        streakCount: 5,
        lastStudyDate: '2026-12-14',
      );
      final wed = DateTime(2026, 12, 16, 9, 0);
      final r1 = StreakFreezeEngine.evaluateOnAppOpen(profile: active, now: wed);
      expect(r1.freezeApplied, isTrue);
      expect(r1.streakReset, isFalse);
      expect(r1.profile.streakCount, 5);
      expect(r1.profile.lastFreezeDate, '2026-12-16');
      expect(r1.messageVi, contains('Lá chắn Streak'));

      // Missed another day in the SAME week (Friday 2026-12-18) -> freeze already used -> reset to 0.
      final fri = DateTime(2026, 12, 18, 9, 0);
      final r2 = StreakFreezeEngine.evaluateOnAppOpen(
        profile: r1.profile.copyWith(lastStudyDate: '2026-12-16'),
        now: fri,
      );
      expect(r2.freezeApplied, isFalse);
      expect(r2.streakReset, isTrue);
      expect(r2.profile.streakCount, 0);

      // Missed 2+ full days (gap = 3) -> resets even when freeze is unused.
      final thu = DateTime(2026, 12, 17, 9, 0);
      final r3 = StreakFreezeEngine.evaluateOnAppOpen(profile: active, now: thu);
      expect(r3.freezeApplied, isFalse);
      expect(r3.streakReset, isTrue);
      expect(r3.profile.streakCount, 0);
    });

    test('BadgeEvaluator computes all 6 milestone badges from real data', () {
      final emptyBadges = BadgeEvaluator.evaluate(
        profile: const UserProfile(),
        learnedWordsCount: 0,
        reportCount: 0,
      );
      expect(emptyBadges.length, 6);
      expect(emptyBadges.where((b) => b.unlocked), isEmpty);

      final allUnlocked = BadgeEvaluator.evaluate(
        profile: const UserProfile(
          onboardingCompleted: true,
          streakCount: 3,
          toBeCompleted: true,
          aiCallCompleted: true,
        ),
        learnedWordsCount: 50,
        reportCount: 1,
      );
      expect(allUnlocked.every((b) => b.unlocked), isTrue);
    });
  });

  group('3 new A1 Grammar Decks (a/an/the, do/does, have/has)', () {
    test('each deck has 12–15 unique valid lessons', () {
      expect(kExtraGrammarDecks.length, 3);
      for (final deck in kExtraGrammarDecks) {
        expect(deck.lessons.length, inInclusiveRange(12, 15));
        final ids = <String>{};
        final sentences = <String>{};
        for (final item in deck.lessons) {
          expect(ids.add(item.id), isTrue, reason: 'Duplicate id ${item.id}');
          expect(
            sentences.add(item.fullSentenceEn.toLowerCase()),
            isTrue,
            reason: 'Duplicate sentence ${item.fullSentenceEn}',
          );
          expect(deck.options.contains(item.correctOption), isTrue);
          expect(item.promptEn, contains('___'));
          expect(item.meaningVi.trim(), isNotEmpty);
          expect(item.explanationVi.trim(), isNotEmpty);
        }
      }
    });

    testWidgets(
        'GrammarDeckPracticeScreen shows Vietnamese hint on wrong, auto-speaks on right & awards +10 XP',
        (tester) async {
      final audio = _FakeAudio();
      var xp = 0;

      await tester.pumpWidget(MaterialApp(
        home: GrammarDeckPracticeScreen(
          deck: GrammarDeck(
            id: 'test_art',
            title: kArticlesDeck.title,
            shortLabel: kArticlesDeck.shortLabel,
            cheatSheetTitle: kArticlesDeck.cheatSheetTitle,
            cheatSheetBody: kArticlesDeck.cheatSheetBody,
            options: kArticlesDeck.options,
            lessons: [kArticlesDeck.lessons.first],
          ),
          audioService: audio,
          roundLength: 1,
          random: Random(1),
          onAwardXp: (v) async => xp += v,
        ),
      ));
      await tester.pumpAndSettle();

      // Wrong answer "an" for "I want ___ cup of tea."
      await tester.tap(find.byKey(const ValueKey('grammar_btn_an')));
      await tester.pumpAndSettle();
      expect(find.text(kArticlesDeck.lessons.first.explanationVi), findsOneWidget);

      // Right answer "a"
      await tester.tap(find.byKey(const ValueKey('grammar_btn_a')));
      await tester.pumpAndSettle();
      expect(audio.spokenSentences, ['I want a cup of tea.']);

      await tester.ensureVisible(find.text('Xem kết quả'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem kết quả'));
      await tester.pumpAndSettle();
      expect(xp, 10);
    });
  });

  group('Mini Situations (6 scenarios)', () {
    test('contains 6 distinct scenarios with 5–6 turns each', () {
      expect(kMiniSituations.length, 6);
      final ids = <String>{};
      for (final sit in kMiniSituations) {
        expect(ids.add(sit.id), isTrue);
        expect(sit.lines.length, inInclusiveRange(5, 6));
        expect(sit.keyWords, isNotEmpty);
      }
    });

    testWidgets(
        'tapping a bubble speaks sentence and Roleplay CTA opens AiCallScreen with scenario title',
        (tester) async {
      final audio = _FakeAudio();
      final db = await databaseFactory.openDatabase(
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
      addTearDown(db.close);
      final profileRepo =
          SqliteUserProfileRepository(databaseOpener: () async => db);

      await tester.pumpWidget(MaterialApp(
        home: MiniSituationsScreen(
          audioService: audio,
          aiCallService: MockAiCallService(),
          profileRepository: profileRepo,
          defaultCharacter: LingoCharacter.milo,
        ),
      ));
      await tester.pumpAndSettle();

      // Open "Gọi cà phê"
      await tester.tap(find.byKey(const ValueKey('situation_card_coffee_order')));
      await tester.pumpAndSettle();

      // Tap line 0 -> speaks via audio service.
      await tester.tap(find.byKey(const ValueKey('situation_line_0')));
      await tester.pump();
      expect(audio.spokenSentences, [kMiniSituations.first.lines.first.en]);

      // Tap "Đóng vai ngay với Milo" -> opens AiCallScreen with scenario title.
      await tester.tap(find.byKey(const ValueKey('situation_roleplay_cta')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Cô Milo · Gọi cà phê'), findsOneWidget);
    });
  });

  group('Quick Daily Session (3-minute closed loop)', () {
    late Directory tempDir;
    late LocalVocabRepository vocabRepo;
    late Database db;
    late SqliteUserProfileRepository profileRepo;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('lingo_qds_test_');
      vocabRepo = LocalVocabRepository(
        packPath: 'assets/data/vocab_en_a1_a2_beta_300.json',
        storePath: '${tempDir.path}${Platform.pathSeparator}progress.json',
      );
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
      profileRepo = SqliteUserProfileRepository(databaseOpener: () async => db);
    });

    tearDown(() async {
      await db.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets(
        'completes all 3 steps (4 Flashcards -> 4 Matching -> 2 Sentences) and awards +15 XP',
        (tester) async {
      final audio = _FakeAudio();
      await vocabRepo.ensureSeeded();
      final due = await vocabRepo.dueForReview();
      final all = await vocabRepo.filterVocab();
      final expectedFour = [...due, ...all].take(4).toList();
      final expectedSentences = [...expectedFour, ...all]
          .where((w) => SentenceTileHelper.isEligibleSentence(w.exampleSentence))
          .take(2)
          .toList();

      await tester.pumpWidget(MaterialApp(
        home: QuickDailySessionScreen(
          vocabRepository: vocabRepo,
          audioService: audio,
          aiCallService: MockAiCallService(),
          profileRepository: profileRepo,
          random: Random(5),
        ),
      ));
      await tester.pumpAndSettle();

      // Step 1: Advance through all 4 flashcards.
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(const ValueKey('qds_next_card_btn')));
        await tester.pumpAndSettle();
      }

      // Step 2: Match all 4 pairs.
      for (final item in expectedFour) {
        await tester.tap(find.byKey(ValueKey('qds_match_en_${item.id}')));
        await tester.pump();
        await tester.tap(find.byKey(ValueKey('qds_match_vi_${item.id}')));
        await tester.pumpAndSettle();
      }

      // Step 3: Arrange 2 sentences.
      for (final sentenceItem in expectedSentences) {
        final tokens = SentenceTileHelper.tokenize(sentenceItem.exampleSentence);
        for (final token in tokens) {
          final btn = find.widgetWithText(OutlinedButton, token).first;
          await tester.ensureVisible(btn);
          await tester.pump();
          await tester.tap(btn);
          await tester.pumpAndSettle();
        }
        final nextBtn = find.byKey(const ValueKey('qds_next_sentence_btn'));
        await tester.ensureVisible(nextBtn);
        await tester.pumpAndSettle();
        await tester.tap(nextBtn);
        await tester.pumpAndSettle();
      }

      // Completion screen + +15 XP + Streak updated.
      expect(find.text('Hoàn thành phiên 3 phút!'), findsOneWidget);
      expect(find.textContaining('Gọi Milo dùng ngay từ vừa học'), findsOneWidget);

      final savedProfile = await profileRepo.loadProfile();
      expect(savedProfile.xpTotal, 15);
      expect(savedProfile.streakCount, 1);
    });
  });
}
