import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingo_ai/data/remote/backend_api_client.dart';
import 'package:lingo_ai/data/remote/supabase_auth_service.dart';
import 'package:lingo_ai/features/onboarding/presentation/beta_auth_step.dart';
import 'package:lingo_ai/features/vocabulary/data/vocab_repository.dart';
import 'package:lingo_ai/features/vocabulary/data/vocab_sync_service.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestAssetBundle extends CachingAssetBundle {
  final String jsonPayload;
  _TestAssetBundle(this.jsonPayload);

  @override
  Future<ByteData> load(String key) async {
    final bytes = utf8.encode(jsonPayload);
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      jsonPayload;
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('SupabaseAuthService', () {
    test('caches session in SQLite for offline use and clears on signOut', () async {
      final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);

      final auth = SupabaseAuthService(
        supabaseUrl: '',
        supabaseAnonKey: '',
        databaseOpener: () async => db,
      );

      final session = await auth.signUpWithPassword(
        email: 'BetaUser@Example.com',
        password: 'password123',
        inviteCode: 'beta-lingo-2026',
      );
      expect(session.email, 'betauser@example.com');
      expect(session.inviteCode, 'BETA-LINGO-2026');

      // Reload from SQLite in a fresh service instance (simulates offline restart).
      final authReloaded = SupabaseAuthService(
        supabaseUrl: '',
        supabaseAnonKey: '',
        databaseOpener: () async => db,
      );
      final cached = await authReloaded.loadCachedSession();
      expect(cached, isNotNull);
      expect(cached!.email, 'betauser@example.com');
      expect(await authReloaded.getValidAccessToken(), session.accessToken);

      await authReloaded.signOut();
      expect(await authReloaded.loadCachedSession(), isNull);
    });
  });

  group('VocabSyncService & SqliteVocabRepository', () {
    test('hot-updates vocab content_version without touching local SRS state', () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, v) async {
            await d.execute(
                'CREATE TABLE vocab_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
            await d.execute('''
              CREATE TABLE vocab_items (
                id TEXT PRIMARY KEY,
                language_code TEXT NOT NULL DEFAULT 'en',
                cefr_level TEXT NOT NULL DEFAULT 'A1',
                topic TEXT NOT NULL,
                day_index INTEGER NOT NULL DEFAULT 1,
                word TEXT NOT NULL,
                phonetic_ipa TEXT NOT NULL,
                part_of_speech TEXT NOT NULL,
                meaning_vi TEXT NOT NULL,
                example_sentence TEXT NOT NULL,
                example_translation_vi TEXT NOT NULL,
                audio_url TEXT NOT NULL DEFAULT '',
                content_version INTEGER NOT NULL DEFAULT 1,
                is_verified INTEGER NOT NULL DEFAULT 0,
                UNIQUE(language_code, word, part_of_speech)
              )
            ''');
            await d.execute('''
              CREATE TABLE vocab_progress (
                vocab_id TEXT PRIMARY KEY,
                status TEXT NOT NULL,
                ease_factor REAL NOT NULL,
                interval_days INTEGER NOT NULL,
                repetitions INTEGER NOT NULL,
                next_review_at TEXT NOT NULL,
                recall_score REAL NOT NULL,
                listening_score REAL NOT NULL,
                speaking_ok INTEGER NOT NULL
              )
            ''');
          },
        ),
      );
      addTearDown(db.close);

      final initialAsset = jsonEncode({
        'pack_id': 'test_pack',
        'language_code': 'en',
        'content_version': 1,
        'words': [
          {
            'id': 'w001',
            'language_code': 'en',
            'cefr_level': 'A1',
            'topic': 'greetings',
            'day_index': 1,
            'word': 'hello',
            'phonetic_ipa': '/həˈloʊ/',
            'part_of_speech': 'interjection',
            'meaning_vi': 'chào',
            'example_sentence': 'Hello!',
            'example_translation_vi': 'Chào!',
            'audio_url': '',
            'content_version': 1,
            'is_verified': false,
          }
        ],
      });

      final repo = SqliteVocabRepository(
        assetPath: 'test.json',
        assetBundle: _TestAssetBundle(initialAsset),
        defaultOnlyVerified: false,
        databaseOpener: () async => db,
      );
      await repo.ensureSeeded();
      expect(await repo.getCurrentContentVersion(), 1);

      // Record SRS mastered progress for w001.
      await repo.saveState(
        SrsState(
          vocabId: 'w001',
          status: VocabStatus.mastered,
          easeFactor: 2.6,
          intervalDays: 14,
          repetitions: 4,
          nextReviewAt: DateTime.utc(2026, 12, 30),
        ),
      );

      final mockHttp = MockClient((request) async {
        expect(request.url.path, '/v1/vocab/sync');
        expect(request.url.queryParameters['since_version'], '1');
        return http.Response(
          jsonEncode({
            'latest_content_version': 2,
            'has_updates': true,
            'total_returned': 1,
            'words': [
              {
                'id': 'w001',
                'language_code': 'en',
                'cefr_level': 'A1',
                'topic': 'greetings',
                'day_index': 1,
                'word': 'hello',
                'phonetic_ipa': '/həˈloʊ/',
                'part_of_speech': 'interjection',
                'meaning_vi': 'xin chào (đã kiểm duyệt)',
                'example_sentence': 'Hello, nice to meet you.',
                'example_translation_vi': 'Xin chào, rất vui được gặp bạn.',
                'audio_url': '',
                'content_version': 2,
                'is_verified': true,
              }
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final apiClient = BackendApiClient(
        baseUrl: 'http://localhost:8000',
        httpClient: mockHttp,
      );
      final syncService = VocabSyncService(repository: repo, apiClient: apiClient);
      final result = await syncService.syncIfAvailable(onlyVerified: false);

      expect(result, isNotNull);
      expect(result!.latestVersion, 2);
      expect(result.updatedCount, 1);
      expect(await repo.getCurrentContentVersion(), 2);

      // Verify updated text AND preserved SRS state.
      final words = await repo.loadPack(onlyVerified: true);
      expect(words.length, 1);
      expect(words.first.meaningVi, 'xin chào (đã kiểm duyệt)');
      final srs = await repo.stateFor('w001');
      expect(srs.status, VocabStatus.mastered);
      expect(srs.intervalDays, 14);
    });
  });

  group('BetaAuthStep widget', () {
    testWidgets('verifies invite code and authenticates user', (tester) async {
      final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);

      final auth = SupabaseAuthService(
        supabaseUrl: '',
        supabaseAnonKey: '',
        databaseOpener: () async => db,
      );
      var verifiedCalled = false;
      var redeemedCalled = false;
      final api = BackendApiClient(
        baseUrl: 'http://localhost:8000',
        httpClient: MockClient((req) async {
          if (req.url.path == '/v1/beta/verify-invite') {
            verifiedCalled = true;
            return http.Response(
              jsonEncode({'valid': true, 'code': 'BETA-LINGO-2026', 'remaining_uses': 49}),
              200,
            );
          }
          if (req.url.path == '/v1/beta/redeem-invite') {
            redeemedCalled = true;
            return http.Response(
              jsonEncode({'redeemed': true, 'already_redeemed': false}),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      AuthSession? authed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BetaAuthStep(
              authService: auth,
              backendApiClient: api,
              onAuthenticated: (s) => authed = s,
            ),
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('beta_invite_code_field')),
        'BETA-LINGO-2026',
      );
      await tester.enterText(
        find.byKey(const Key('beta_email_field')),
        'tester@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('beta_password_field')),
        'secret123',
      );
      await tester.tap(find.byKey(const Key('beta_auth_submit_button')));
      await tester.pumpAndSettle();

      expect(verifiedCalled, isTrue);
      expect(redeemedCalled, isTrue);
      expect(authed, isNotNull);
      expect(authed!.email, 'tester@example.com');
    });
  });
}
