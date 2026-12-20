import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/core/audio/vocab_audio_service.dart';
import 'package:lingo_ai/features/ai_call/data/ai_call_service.dart';
import 'package:lingo_ai/features/ai_call/presentation/ai_call_screen.dart';
import 'package:lingo_ai/features/ai_call/presentation/avatar_2d_widget.dart';
import 'package:lingo_ai/features/profile/data/user_profile_repository.dart';
import 'package:lingo_ai/features/vocabulary/data/vocab_repository.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class RecordingAudioService implements VocabAudioService {
  final List<(String text, double speed)> calls = [];
  int stopCount = 0;

  @override
  Future<AudioPlaybackResult> speakWord(String word, {String? audioUrl}) async {
    calls.add((word, 1.0));
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakSlow(String word, {String? audioUrl}) async {
    calls.add((word, 0.6));
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakSentence(
    String sentence, {
    String? audioUrl,
  }) async {
    calls.add((sentence, 1.0));
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakWithSpeed(
    String text, {
    double speedMultiplier = 1.0,
    String? audioUrl,
  }) async {
    calls.add((text, speedMultiplier));
    return const AudioPlaybackResult.success();
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    await stop();
  }
}

void main() {
  group('MockAiCallService — Learning Mode vs Companion Mode', () {
    test('Learning Mode weaves recent words, cycles emotions, returns report',
        () async {
      final service = MockAiCallService();
      const recent = [
        VocabItem(
          id: 'w009',
          word: 'coffee',
          phoneticIpa: '/ˈkɔːfi/',
          partOfSpeech: 'noun',
          meaningVi: 'cà phê',
          exampleSentence: 'I drink coffee.',
          exampleTranslationVi: 'Tôi uống cà phê.',
          topic: 'food_drink',
          dayIndex: 9,
        ),
        VocabItem(
          id: 'w010',
          word: 'airport',
          phoneticIpa: '/ˈerpɔːrt/',
          partOfSpeech: 'noun',
          meaningVi: 'sân bay',
          exampleSentence: 'Go to the airport.',
          exampleTranslationVi: 'Đi đến sân bay.',
          topic: 'travel_transport',
          dayIndex: 15,
        ),
      ];

      final miloSession = await service.startSession(
        character: LingoCharacter.milo,
        mode: AiCallMode.learning,
        recentWords: recent,
      );
      expect(miloSession.openingTurn.replyEn, contains('coffee'));

      final turn1 = await service.sendTurn(sessionId: miloSession.sessionId);
      expect(turn1.emotion, AvatarEmotion.happy);
      expect(turn1.replyEn, contains('airport'));
      expect(turn1.suggestedVocab, isNotNull);

      final turn2 = await service.sendTurn(sessionId: miloSession.sessionId);
      expect(turn2.emotion, AvatarEmotion.confused);

      final report = await service.endSession(
        sessionId: miloSession.sessionId,
        savedWords: [turn1.suggestedVocab!],
      );
      expect(report, isNotNull);
      expect(report!.turnsCompleted, 2);
      expect(report.practicedWords, ['coffee', 'airport']);
      expect(report.savedWords.length, 1);
    });

    test('Rex Learning Mode uses playfulTease and Companion Mode has no report',
        () async {
      final service = MockAiCallService();

      final rexLearning = await service.startSession(
        character: LingoCharacter.rex,
        mode: AiCallMode.learning,
      );
      final rexTurn1 = await service.sendTurn(sessionId: rexLearning.sessionId);
      expect(rexTurn1.emotion, AvatarEmotion.playfulTease);

      final companion = await service.startSession(
        character: LingoCharacter.rex,
        mode: AiCallMode.companion,
      );
      final compTurn = await service.sendTurn(sessionId: companion.sessionId);
      expect(compTurn.correctionHintVi, isNull);
      expect(compTurn.suggestedVocab, isNull);

      final compReport = await service.endSession(
        sessionId: companion.sessionId,
      );
      expect(compReport, isNull);
    });
  });

  group('AiCallScreen interactive widget tests', () {
    late Directory tempDir;
    late LocalVocabRepository repo;
    late Database profileDb;
    late SqliteUserProfileRepository profileRepo;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('lingo_ai_call_test_');
      repo = LocalVocabRepository(
        packPath: 'assets/data/vocab_en_a1_a2_beta_300.json',
        storePath: '${tempDir.path}${Platform.pathSeparator}progress.json',
      );
      // Widget tests run in a FakeAsync zone where file-based sqflite I/O
      // never resolves, so use an in-memory database for post-call reports.
      profileDb = await databaseFactory.openDatabase(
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
      profileRepo =
          SqliteUserProfileRepository(databaseOpener: () async => profileDb);
    });

    tearDown(() async {
      await profileDb.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets(
        'defaults to Learning without Hints/SAVE buttons, auto-saves new vocab to repo, shows Post-call Report',
        (tester) async {
      final audio = RecordingAudioService();

      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AiCallScreen(
                    character: LingoCharacter.milo,
                    vocabRepository: repo,
                    audioService: audio,
                    profileRepository: profileRepo,
                  ),
                ),
              ),
              child: const Text('Open Call'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('Open Call'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // Opening turn spoke at 1.0x; Hints & manual SAVE/SKIP buttons are absent.
      expect(audio.calls.length, 1);
      expect(audio.calls.first.$2, 1.0);
      expect(find.byKey(const ValueKey('ai_call_live_subtitles')), findsOneWidget);
      expect(find.text('Gợi ý'), findsNothing);
      expect(find.text('SAVE'), findsNothing);
      expect(find.text('SKIP'), findsNothing);

      // Tap Replay icon on Live Subtitles box.
      await tester.tap(find.byTooltip('Nghe lại'));
      await tester.pump();
      expect(audio.calls.length, greaterThanOrEqualTo(2));

      // Tap central Micro button twice (start -> stop & send turn 1).
      final micFinder = find.byKey(const ValueKey('ai_call_ptt_button'));
      await tester.tap(micFinder);
      await tester.pump();
      await tester.tap(micFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      // Manual SAVE button is gone; suggested word was auto-saved as learning.
      expect(find.text('SAVE'), findsNothing);
      final savedState = await repo.stateFor('ai_take_a_break');
      expect(savedState.status, VocabStatus.learning);
      expect(savedState.status, isNot(VocabStatus.mastered));

      // End Call in Learning Mode -> Post-call Report shows auto-saved label.
      await tester.tap(find.text('Tắt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.textContaining('Báo cáo sau cuộc gọi'), findsOneWidget);
      expect(find.textContaining('Đã tự động lưu vào Học tập'), findsOneWidget);

      await tester.tap(find.text('Hoàn tất'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Open Call'), findsOneWidget);
    });

    testWidgets('Companion Mode ends directly without Post-call Report',
        (tester) async {
      final audio = RecordingAudioService();

      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AiCallScreen(
                    character: LingoCharacter.rex,
                    vocabRepository: repo,
                    audioService: audio,
                    profileRepository: profileRepo,
                    initialMode: AiCallMode.companion,
                  ),
                ),
              ),
              child: const Text('Open Companion'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('Open Companion'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      await tester.tap(find.text('Tắt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // No Post-call Report shown; returned straight to previous screen.
      expect(find.textContaining('Báo cáo sau cuộc gọi'), findsNothing);
      expect(find.text('Open Companion'), findsOneWidget);
      expect(audio.stopCount, greaterThanOrEqualTo(1));
    });
  });
}
