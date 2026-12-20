import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/core/app_config.dart';
import 'package:lingo_ai/features/vocabulary/data/vocab_repository.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';

void main() {
  const betaPackPath = 'assets/data/vocab_en_a1_a2_beta_300.json';

  group('300-word A1–A2 beta pack JSON parsing & integrity', () {
    test('parses all 300 words with 30 days x 10 words and zero duplicates', () {
      final raw = File(betaPackPath).readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final pack = VocabPack.fromJson(decoded);

      expect(pack.packId, 'vocab_en_a1_a2_beta_300');
      expect(pack.contentVersion, 2);
      expect(pack.words.length, 300);

      final uniqueKeys = pack.words.map((w) => w.uniqueKey).toSet();
      expect(uniqueKeys.length, 300);

      final byDay = <int, int>{};
      for (final w in pack.words) {
        expect(w.word.trim(), isNotEmpty);
        expect(w.phoneticIpa.trim(), isNotEmpty);
        expect(w.meaningVi.trim(), isNotEmpty);
        expect(w.exampleSentence.trim(), isNotEmpty);
        expect(w.exampleTranslationVi.trim(), isNotEmpty);
        expect(w.isVerified, isTrue);
        byDay[w.dayIndex] = (byDay[w.dayIndex] ?? 0) + 1;
      }
      expect(byDay.length, 30);
      for (var d = 1; d <= 30; d++) {
        expect(byDay[d], 10, reason: 'Day $d should have exactly 10 words');
      }
    });

    test('VocabPack.fromJson deduplicates (language_code, word, part_of_speech)',
        () {
      final pack = VocabPack.fromJson({
        'pack_id': 'dup_test',
        'language_code': 'en',
        'content_version': 1,
        'words': [
          {
            'id': 'w1',
            'word': 'Hello',
            'part_of_speech': 'interjection',
            'phonetic_ipa': '/həˈloʊ/',
            'meaning_vi': 'xin chào',
            'example_sentence': 'Hello!',
            'example_translation_vi': 'Xin chào!',
            'topic': 'greetings',
            'day_index': 1,
            'is_verified': false,
          },
          {
            'id': 'w2',
            'word': 'hello',
            'part_of_speech': 'INTERJECTION',
            'phonetic_ipa': '/həˈloʊ/',
            'meaning_vi': 'xin chào (trùng)',
            'example_sentence': 'Hello again!',
            'example_translation_vi': 'Xin chào lần nữa!',
            'topic': 'greetings',
            'day_index': 1,
            'is_verified': false,
          },
        ],
      });
      expect(pack.words.length, 1);
      expect(pack.words.first.id, 'w1');
    });
  });

  group('VocabRepository seeding, filtering, daily pace & SRS rules', () {
    late Directory tempDir;
    late LocalVocabRepository repo;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('lingo_vocab_test_');
      repo = LocalVocabRepository(
        packPath: betaPackPath,
        storePath: '${tempDir.path}${Platform.pathSeparator}progress.json',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('idempotent seeding tracks content_version without duplicates',
        () async {
      await repo.ensureSeeded();
      final firstLoad = await repo.loadPack();
      await repo.ensureSeeded();
      final secondLoad = await repo.loadPack();

      expect(repo.seededContentVersion, 2);
      expect(firstLoad.length, 300);
      expect(secondLoad.length, 300);
    });

    test('filters by topic, day_index, and query', () async {
      final greetings = await repo.filterVocab(topic: 'greetings');
      expect(greetings.length, 20);
      expect(greetings.every((w) => w.topic == 'greetings'), isTrue);

      final day15 = await repo.filterVocab(dayIndex: 15);
      expect(day15.length, 10);
      expect(day15.every((w) => w.dayIndex == 15), isTrue);

      final combined =
          await repo.filterVocab(topic: 'food_drink', dayIndex: 9);
      expect(combined.length, 10);

      final searchCoffee = await repo.filterVocab(query: 'coffee');
      expect(searchCoffee.any((w) => w.word == 'coffee'), isTrue);

      final topics = await repo.listTopics();
      final days = await repo.listDays();
      expect(topics.length, 15);
      expect(days.length, 30);
    });

    test('respects ONLY_VERIFIED_VOCAB config flag', () async {
      expect(AppConfig.onlyVerifiedVocab, isFalse);
      // Add 1 unverified AI-suggested word alongside the 300 verified words.
      await repo.saveSuggestedWord(const VocabItem(
        id: 'ai_unverified_test',
        word: 'unverified_sample',
        phoneticIpa: '/ˌʌnˈverɪfaɪd/',
        partOfSpeech: 'noun',
        meaningVi: 'từ mẫu chưa kiểm duyệt',
        exampleSentence: 'This is a sample.',
        exampleTranslationVi: 'Đây là một ví dụ.',
        topic: 'daily_life',
        dayIndex: 31,
        isVerified: false,
      ));
      final betaVisible = await repo.loadPack(onlyVerified: false);
      final prodVisible = await repo.loadPack(onlyVerified: true);

      expect(betaVisible.length, 301);
      expect(prodVisible.length, 300);
      expect(prodVisible.every((w) => w.isVerified), isTrue);
      expect(prodVisible.any((w) => w.id == 'ai_unverified_test'), isFalse);
    });

    test('supports flexible daily word pace 5 / 10 / 15 / 20 only', () async {
      for (final pace in const [5, 10, 15, 20]) {
        await repo.setDailyWordGoal(pace);
        expect(await repo.getDailyWordGoal(), pace);
      }
      expect(() => repo.setDailyWordGoal(7), throwsArgumentError);
    });

    test('viewing a word never marks it mastered; SRS persists across loads',
        () async {
      final t0 = DateTime(2026, 12, 17, 9);
      final initial = await repo.stateFor('w001');
      expect(initial.status, VocabStatus.new_);
      expect(initial.status, isNot(VocabStatus.mastered));

      final reviewed = SrsEngine.review(
        current: initial,
        rating: SrsRating.forgot,
        now: t0,
      );
      await repo.saveState(reviewed);

      // Simulate reopening the app with a fresh repository instance.
      final reopened = LocalVocabRepository(
        packPath: betaPackPath,
        storePath: '${tempDir.path}${Platform.pathSeparator}progress.json',
      );
      final restored = await reopened.stateFor('w001');
      expect(restored.status, VocabStatus.learning);
      expect(restored.intervalDays, 0);

      final due = await reopened.dueForReview(now: t0);
      expect(due.any((w) => w.id == 'w001'), isTrue);
    });
  });
}
