import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingo_ai/data/remote/backend_api_client.dart';
import 'package:lingo_ai/features/ai_call/data/ai_call_service.dart';
import 'package:lingo_ai/features/ai_call/data/remote_ai_call_service.dart';
import 'package:lingo_ai/features/ai_call/presentation/avatar_2d_widget.dart';
import 'package:lingo_ai/features/profile/data/user_profile_repository.dart';
import 'package:lingo_ai/features/profile/presentation/profile_screen.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const sampleVocab = [
    VocabItem(
      id: 'w001',
      word: 'coffee',
      phoneticIpa: '/ˈkɔːfi/',
      partOfSpeech: 'noun',
      meaningVi: 'cà phê',
      exampleSentence: 'I drink coffee every morning.',
      exampleTranslationVi: 'Tôi uống cà phê mỗi sáng.',
      topic: 'food_drink',
      dayIndex: 1,
    ),
    VocabItem(
      id: 'w002',
      word: 'airport',
      phoneticIpa: '/ˈerpɔːrt/',
      partOfSpeech: 'noun',
      meaningVi: 'sân bay',
      exampleSentence: 'We go to the airport.',
      exampleTranslationVi: 'Chúng tôi đi ra sân bay.',
      topic: 'travel_transport',
      dayIndex: 2,
    ),
  ];

  group('BackendApiClient', () {
    test('GET /v1/quota/status sends Bearer header and parses QuotaStatus',
        () async {
      String? capturedAuth;
      Uri? capturedUri;

      final mockClient = MockClient((request) async {
        capturedAuth = request.headers['Authorization'];
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'plan': 'free',
            'daily_limit_seconds': 300,
            'daily_limit_calls': 2,
            'used_seconds': 60,
            'used_calls': 1,
            'remaining_seconds': 240,
            'remaining_calls': 1,
            'last_reset_date': '2026-12-18',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = BackendApiClient(
        baseUrl: 'http://10.0.2.2:8000/',
        tokenProvider: () => 'mock:user-42',
        httpClient: mockClient,
      );

      final status = await api.getQuotaStatus();
      expect(capturedUri.toString(), 'http://10.0.2.2:8000/v1/quota/status');
      expect(capturedAuth, 'Bearer mock:user-42');
      expect(status.plan, 'free');
      expect(status.remainingCalls, 1);
      expect(status.remainingSeconds, 240);
      expect(status.isExhausted, isFalse);
    });

    test('HTTP 429 QUOTA_EXCEEDED throws QuotaExceededException in Vietnamese',
        () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'detail': {
              'code': 'QUOTA_EXCEEDED',
              'reason': 'DAILY_CALL_LIMIT',
              'message': 'Bạn đã dùng hết số lượt gọi miễn phí hôm nay.',
            },
          }),
          429,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = BackendApiClient(
        baseUrl: 'http://10.0.2.2:8000',
        tokenProvider: () => 'mock:user-42',
        httpClient: mockClient,
      );

      await expectLater(
        () => api.postCallTurn({'mode': 'learning', 'text': 'hello'}),
        throwsA(
          isA<QuotaExceededException>()
              .having((e) => e.code, 'code', 'QUOTA_EXCEEDED')
              .having((e) => e.reason, 'reason', 'DAILY_CALL_LIMIT')
              .having((e) => e.messageVi, 'messageVi', contains('offline')),
        ),
      );
    });

    test('SocketException and TimeoutException map to NetworkException',
        () async {
      final offlineClient = MockClient(
        (request) async => throw const SocketException('Connection refused'),
      );
      final offlineApi = BackendApiClient(
        baseUrl: 'http://10.0.2.2:8000',
        tokenProvider: () => 'mock:u1',
        httpClient: offlineClient,
      );

      await expectLater(
        () => offlineApi.getQuotaStatus(),
        throwsA(
          isA<NetworkException>().having(
            (e) => e.messageVi,
            'messageVi',
            contains('offline'),
          ),
        ),
      );

      final slowClient = MockClient((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return http.Response('{}', 200);
      });
      final timeoutApi = BackendApiClient(
        baseUrl: 'http://10.0.2.2:8000',
        tokenProvider: () => 'mock:u1',
        httpClient: slowClient,
        timeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        () => timeoutApi.getQuotaStatus(),
        throwsA(
          isA<NetworkException>().having(
            (e) => e.messageVi,
            'messageVi',
            contains('quá thời gian'),
          ),
        ),
      );
    });

    test('DELETE /v1/account sends DELETE request and returns true', () async {
      String? capturedMethod;
      String? capturedPath;
      String? capturedAuth;

      final mockClient = MockClient((request) async {
        capturedMethod = request.method;
        capturedPath = request.url.path;
        capturedAuth = request.headers['Authorization'];
        return http.Response(
          jsonEncode({'deleted': true, 'user_id': 'user-42'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = BackendApiClient(
        baseUrl: 'http://10.0.2.2:8000',
        tokenProvider: () => 'mock:user-42',
        httpClient: mockClient,
      );

      final deleted = await api.deleteAccount();
      expect(deleted, isTrue);
      expect(capturedMethod, 'DELETE');
      expect(capturedPath, '/v1/account');
      expect(capturedAuth, 'Bearer mock:user-42');
    });
  });

  group('RemoteAiCallService', () {
    test(
        'Learning Mode: startSession -> sendTurn -> endSession maps response and omits transcript',
        () async {
      final recordedRequests = <String>[];
      Map<String, dynamic>? turnRequestBody;
      Map<String, dynamic>? endRequestBody;

      final mockClient = MockClient((request) async {
        recordedRequests.add('${request.method} ${request.url.path}');
        if (request.url.path == '/v1/quota/status') {
          return http.Response(
            jsonEncode({
              'plan': 'free',
              'daily_limit_seconds': 300,
              'daily_limit_calls': 2,
              'used_seconds': 0,
              'used_calls': 0,
              'remaining_seconds': 300,
              'remaining_calls': 2,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/v1/call/turn') {
          turnRequestBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'reply_en': 'Nice try! Let us practice coffee together.',
              'reply_vi': 'Bạn nói khá rõ rồi! Cùng luyện từ coffee nhé.',
              'emotion': 'happy',
              'mispronounced_words': [
                {'word': 'coffee', 'tip': 'nhấn âm đầu'}
              ],
              'suggested_vocab': [
                {'word': 'practice', 'meaning_vi': 'luyện tập'}
              ],
              'error_tags': ['pronunciation_ending_sound'],
              'tts_hint': {
                'provider': 'mock',
                'character': 'bunny_gentle',
                'speed': 1.0,
                'text': 'Nice try! Let us practice coffee together.',
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/v1/call/end') {
          endRequestBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'metrics_logged': true, 'log_id': 'log_1'}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });

      final service = RemoteAiCallService(
        apiClient: BackendApiClient(
          baseUrl: 'http://10.0.2.2:8000',
          tokenProvider: () => 'mock:learner-1',
          httpClient: mockClient,
        ),
        correctionLevel: 'gentle',
      );

      final session = await service.startSession(
        character: LingoCharacter.milo,
        mode: AiCallMode.learning,
        recentWords: sampleVocab,
      );
      expect(session.targetWords, ['coffee', 'airport']);
      expect(session.openingTurn.replyEn, contains('coffee'));

      final turn = await service.sendTurn(
        sessionId: session.sessionId,
        userUtterance: 'I like coffee in the morning',
      );
      expect(turnRequestBody, isNotNull);
      expect(turnRequestBody!['mode'], 'learning');
      expect(turnRequestBody!['character'], 'bunny_gentle');
      expect(turnRequestBody!['correction_level'], 'gentle');
      expect(turnRequestBody!['recent_vocab'], ['coffee', 'airport']);
      expect(turnRequestBody!['text'], 'I like coffee in the morning');

      expect(turn.replyEn, 'Nice try! Let us practice coffee together.');
      expect(turn.replyVi, contains('coffee'));
      expect(turn.emotion, AvatarEmotion.happy);
      expect(turn.mispronouncedWords, ['coffee (nhấn âm đầu)']);
      expect(turn.correctionHintVi, contains('coffee'));
      expect(turn.suggestedVocab, isNotNull);
      expect(turn.suggestedVocab!.word, 'practice');
      expect(turn.suggestedVocab!.meaningVi, 'luyện tập');
      expect(turn.errorTags, ['pronunciation_ending_sound']);
      expect(turn.ttsHint?['provider'], 'mock');

      final report = await service.endSession(
        sessionId: session.sessionId,
        savedWords: [turn.suggestedVocab!],
      );
      expect(report, isNotNull);
      expect(report!.turnsCompleted, 1);
      expect(report.savedWords.length, 1);

      expect(endRequestBody, isNotNull);
      expect(endRequestBody!['session_type'], 'call_learning');
      expect(endRequestBody!['duration_seconds'], greaterThanOrEqualTo(1));
      expect(endRequestBody!['words_used_count'], 2);
      expect(endRequestBody!['error_tags'], ['pronunciation_ending_sound']);
      // Privacy invariant: NEVER send transcript!
      expect(endRequestBody!.containsKey('transcript'), isFalse);
      expect(endRequestBody!.containsKey('text'), isFalse);

      expect(recordedRequests, [
        'GET /v1/quota/status',
        'POST /v1/call/turn',
        'POST /v1/call/end',
      ]);
    });

    test(
        'Companion Mode: ignores corrections, always sends error_tags: [] and no transcript',
        () async {
      Map<String, dynamic>? endRequestBody;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/v1/quota/status') {
          return http.Response(
            jsonEncode({
              'plan': 'free',
              'remaining_seconds': 200,
              'remaining_calls': 2,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/v1/call/turn') {
          return http.Response(
            jsonEncode({
              'reply_en': 'Haha, that sounds fun! Tell me more.',
              'reply_vi': 'Haha, nghe vui đấy! Kể thêm đi.',
              'emotion': 'playful_tease',
              // Even if backend somehow sent tags, Companion Mode must drop them.
              'suggested_vocab': [
                {'word': 'ignored', 'meaning_vi': 'bỏ qua'}
              ],
              'error_tags': ['should_not_be_logged'],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/v1/call/end') {
          endRequestBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'metrics_logged': true}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });

      final service = RemoteAiCallService(
        apiClient: BackendApiClient(
          baseUrl: 'http://10.0.2.2:8000',
          tokenProvider: () => 'mock:rex-fan',
          httpClient: mockClient,
        ),
      );

      final session = await service.startSession(
        character: LingoCharacter.rex,
        mode: AiCallMode.companion,
      );
      final turn = await service.sendTurn(
        sessionId: session.sessionId,
        userUtterance: 'Today was awesome!',
      );
      expect(turn.emotion, AvatarEmotion.playfulTease);
      expect(turn.suggestedVocab, isNull);
      expect(turn.correctionHintVi, isNull);
      expect(turn.errorTags, isEmpty);

      final report = await service.endSession(sessionId: session.sessionId);
      expect(report, isNull);

      expect(endRequestBody, isNotNull);
      expect(endRequestBody!['session_type'], 'call_companion');
      expect(endRequestBody!['error_tags'], isEmpty);
      expect(endRequestBody!.containsKey('transcript'), isFalse);
    });

    test('startSession throws QuotaExceededException when quota is exhausted',
        () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'plan': 'free',
            'daily_limit_seconds': 300,
            'daily_limit_calls': 2,
            'used_seconds': 300,
            'used_calls': 2,
            'remaining_seconds': 0,
            'remaining_calls': 0,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = RemoteAiCallService(
        apiClient: BackendApiClient(
          baseUrl: 'http://10.0.2.2:8000',
          tokenProvider: () => 'mock:u1',
          httpClient: mockClient,
        ),
      );

      await expectLater(
        () => service.startSession(
          character: LingoCharacter.milo,
          mode: AiCallMode.learning,
        ),
        throwsA(
          isA<QuotaExceededException>().having(
            (e) => e.messageVi,
            'messageVi',
            contains('hết lượt gọi'),
          ),
        ),
      );
    });
  });

  group('ProfileScreen remote backend integration', () {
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

    tearDown(() => db.close());

    testWidgets(
        'displays live quota from GET /v1/quota/status and calls DELETE /v1/account before wiping SQLite',
        (tester) async {
      await repo.saveProfile(const UserProfile(
        displayName: 'An',
        onboardingCompleted: true,
      ));

      final events = <String>[];
      final mockClient = MockClient((request) async {
        events.add('${request.method} ${request.url.path}');
        if (request.url.path == '/v1/quota/status') {
          return http.Response(
            jsonEncode({
              'plan': 'free',
              'daily_limit_seconds': 300,
              'daily_limit_calls': 2,
              'used_seconds': 120,
              'used_calls': 1,
              'remaining_seconds': 180,
              'remaining_calls': 1,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'DELETE' && request.url.path == '/v1/account') {
          // Verify local profile has NOT been wiped yet when server DELETE runs.
          final stillPresent = await repo.loadProfile();
          expect(stillPresent.displayName, 'An');
          return http.Response(
            jsonEncode({'deleted': true, 'user_id': 'mock-user'}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });

      final apiClient = BackendApiClient(
        baseUrl: 'http://10.0.2.2:8000',
        tokenProvider: () => 'mock:an',
        httpClient: mockClient,
      );

      await tester.pumpWidget(MaterialApp(
        home: ProfileScreen(
          profile: await repo.loadProfile(),
          profileRepository: repo,
          onProfileChanged: () {},
          backendApiClient: apiClient,
        ),
      ));
      await tester.pumpAndSettle();

      // Quota card displays live remaining calls and minutes from backend.
      expect(find.textContaining('1/2 lượt · 3 phút'), findsOneWidget);

      // Scroll to and trigger 2-step delete.
      final scrollable = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      final deleteBtn = find.text('Xóa tài khoản & toàn bộ dữ liệu');
      await tester.scrollUntilVisible(deleteBtn, 200, scrollable: scrollable);
      await tester.pumpAndSettle();
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('XÓA HẾT'));
      await tester.pumpAndSettle();

      expect(events, ['GET /v1/quota/status', 'DELETE /v1/account']);
      final afterDelete = await repo.loadProfile();
      expect(afterDelete.displayName, isEmpty);
      expect(afterDelete.onboardingCompleted, isFalse);
    });
  });
}
