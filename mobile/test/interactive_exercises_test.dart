import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/core/audio/vocab_audio_service.dart';
import 'package:lingo_ai/features/grammar_basics/data/to_be_lessons.dart';
import 'package:lingo_ai/features/grammar_basics/presentation/to_be_practice_screen.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';
import 'package:lingo_ai/features/vocabulary/presentation/matching_pairs_screen.dart';
import 'package:lingo_ai/features/vocabulary/presentation/sentence_builder_screen.dart';
import 'package:lingo_ai/features/vocabulary/presentation/widgets/word_tile_builder.dart';
import 'package:lingo_ai/features/vocabulary/presentation/word_scramble_screen.dart';

class FakeVocabAudioService implements VocabAudioService {
  final List<String> spokenWords = [];
  final List<String> spokenSlow = [];
  final List<String> spokenSentences = [];
  int stopCount = 0;

  @override
  Future<AudioPlaybackResult> speakWord(String word, {String? audioUrl}) async {
    spokenWords.add(word);
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakSlow(String word, {String? audioUrl}) async {
    spokenSlow.add(word);
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakSentence(
    String sentence, {
    String? audioUrl,
  }) async {
    spokenSentences.add(sentence);
    return const AudioPlaybackResult.success();
  }

  @override
  Future<AudioPlaybackResult> speakWithSpeed(
    String text, {
    double speedMultiplier = 1.0,
    String? audioUrl,
  }) async {
    spokenSentences.add(text);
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

VocabItem _vocab({
  required String id,
  required String word,
  required String meaningVi,
  String ipa = '/test/',
  String example = 'I like this simple word.',
  String exampleVi = 'Tôi thích từ đơn giản này.',
}) =>
    VocabItem(
      id: id,
      word: word,
      phoneticIpa: ipa,
      partOfSpeech: 'noun',
      meaningVi: meaningVi,
      exampleSentence: example,
      exampleTranslationVi: exampleVi,
      topic: 'daily_life',
      dayIndex: 1,
    );

void main() {
  group('WordScrambleHelper & WordScrambleScreen', () {
    test('filterEligibleWords keeps only 3–8 ASCII single words without spaces',
        () {
      final pool = [
        _vocab(id: '1', word: 'go', meaningVi: 'đi'), // too short (2)
        _vocab(id: '2', word: 'tea', meaningVi: 'trà'), // valid (3)
        _vocab(id: '3', word: 'coffee', meaningVi: 'cà phê'), // valid (6)
        _vocab(id: '4', word: 'hospital', meaningVi: 'bệnh viện'), // valid (8)
        _vocab(id: '5', word: 'beautiful', meaningVi: 'đẹp'), // too long (9)
        _vocab(id: '6', word: 'good morning', meaningVi: 'chào buổi sáng'), // space
        _vocab(id: '7', word: 'check-in', meaningVi: 'làm thủ tục'), // hyphen
      ];

      final filtered = WordScrambleHelper.filterEligibleWords(pool);
      expect(filtered.map((w) => w.word).toList(), ['tea', 'coffee', 'hospital']);
    });

    test('applyOneLetterHint repairs wrong prefix and fills next correct letter',
        () {
      final bank = ['a', 't', 'e'];
      // User picked wrong first letter 'a' (index 0) for target 'tea'.
      final step1 = WordScrambleHelper.applyOneLetterHint(
        bankLetters: bank,
        selectedIndices: [0],
        targetWord: 'tea',
      );
      expect(step1.map((i) => bank[i]).join(), 't');

      final step2 = WordScrambleHelper.applyOneLetterHint(
        bankLetters: bank,
        selectedIndices: step1,
        targetWord: 'tea',
      );
      expect(step2.map((i) => bank[i]).join(), 'te');

      final step3 = WordScrambleHelper.applyOneLetterHint(
        bankLetters: bank,
        selectedIndices: step2,
        targetWord: 'tea',
      );
      expect(
        WordScrambleHelper.isCorrect(step3.map((i) => bank[i]).toList(), 'tea'),
        isTrue,
      );
    });

    testWidgets(
        'WordScrambleScreen speaks on Nghe/Nghe chậm, solves via hint, reveals IPA & awards XP',
        (tester) async {
      final audio = FakeVocabAudioService();
      var awardedXp = 0;

      await tester.pumpWidget(MaterialApp(
        home: WordScrambleScreen(
          words: [
            _vocab(id: '1', word: 'tea', meaningVi: 'trà', ipa: '/tiː/'),
          ],
          audioService: audio,
          roundLength: 1,
          random: Random(7),
          onAwardXp: (xp) async => awardedXp += xp,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nghe'));
      await tester.tap(find.text('Nghe chậm'));
      expect(audio.spokenWords, ['tea']);
      expect(audio.spokenSlow, ['tea']);

      // Tap "Gợi ý 1 chữ" 3 times to complete "tea".
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Gợi ý 1 chữ'));
        await tester.pumpAndSettle();
      }

      // Auto-speaks solved word and reveals IPA.
      expect(audio.spokenWords, ['tea', 'tea']);
      expect(find.text('/tiː/'), findsOneWidget);

      await tester.tap(find.text('Xem kết quả'));
      await tester.pumpAndSettle();

      expect(find.text('Hoàn thành xếp chữ!'), findsOneWidget);
      expect(awardedXp, 10);
    });
  });

  group('SentenceTileHelper & SentenceBuilderScreen', () {
    test('tokenize and matchesOrder ignore trailing punctuation and case', () {
      final tokens = SentenceTileHelper.tokenize('Hello, I\'m from Vietnam!');
      expect(tokens, ['Hello', "I'm", 'from', 'Vietnam']);
      expect(SentenceTileHelper.isEligibleSentence('Hello, I\'m from Vietnam!'),
          isTrue);
      expect(SentenceTileHelper.isEligibleSentence('Hi there.'), isFalse);
      expect(
        SentenceTileHelper.matchesOrder(
          ['hello', "i'm", 'from', 'vietnam.'],
          tokens,
        ),
        isTrue,
      );
    });

    testWidgets(
        'SentenceBuilderScreen supports Nghe mẫu, checks order, auto-speaks & awards XP',
        (tester) async {
      final audio = FakeVocabAudioService();
      var awardedXp = 0;

      await tester.pumpWidget(MaterialApp(
        home: SentenceBuilderScreen(
          words: [
            _vocab(
              id: 's1',
              word: 'coffee',
              meaningVi: 'cà phê',
              example: 'I drink hot coffee.',
              exampleVi: 'Tôi uống cà phê nóng.',
            ),
          ],
          audioService: audio,
          roundLength: 1,
          random: Random(3),
          onAwardXp: (xp) async => awardedXp += xp,
        ),
      ));
      await tester.pumpAndSettle();

      // Optional listen before arranging.
      await tester.tap(find.text('Nghe mẫu'));
      expect(audio.spokenSentences, ['I drink hot coffee.']);

      // Tap each word tile in the exact target order.
      for (final word in ['I', 'drink', 'hot', 'coffee']) {
        await tester.tap(find.widgetWithText(OutlinedButton, word));
        await tester.pumpAndSettle();
      }

      // Auto-speaks full sentence upon solving.
      expect(audio.spokenSentences, [
        'I drink hot coffee.',
        'I drink hot coffee.',
      ]);

      await tester.tap(find.text('Xem kết quả'));
      await tester.pumpAndSettle();
      expect(find.text('Hoàn thành xếp câu!'), findsOneWidget);
      expect(awardedXp, 10);
    });
  });

  group('MatchingPairsScreen', () {
    testWidgets(
        'pronounces tapped EN word, handles wrong retry, locks matched pairs & awards XP',
        (tester) async {
      final audio = FakeVocabAudioService();
      var awardedXp = 0;
      final items = [
        _vocab(id: 'm1', word: 'tea', meaningVi: 'trà'),
        _vocab(id: 'm2', word: 'milk', meaningVi: 'sữa'),
        _vocab(id: 'm3', word: 'bread', meaningVi: 'bánh mì'),
        _vocab(id: 'm4', word: 'water', meaningVi: 'nước'),
      ];

      await tester.pumpWidget(MaterialApp(
        home: MatchingPairsScreen(
          words: items,
          audioService: audio,
          pairCount: 4,
          random: Random(11),
          onAwardXp: (xp) async => awardedXp += xp,
        ),
      ));
      await tester.pumpAndSettle();

      // Wrong match: tap 'tea' (auto-speaks) + 'sữa'.
      await tester.tap(find.byKey(const ValueKey('match_en_m1')));
      await tester.pump();
      expect(audio.spokenWords, ['tea']);

      await tester.tap(find.byKey(const ValueKey('match_vi_m2')));
      await tester.pump();
      expect(find.textContaining('Sai: 1'), findsOneWidget);

      // Wait for brief red flash to clear so learner can retry.
      await tester.pump(const Duration(milliseconds: 500));

      // Now match all 4 pairs correctly.
      for (final item in items) {
        await tester.tap(find.byKey(ValueKey('match_en_${item.id}')));
        await tester.pump();
        await tester.tap(find.byKey(ValueKey('match_vi_${item.id}')));
        await tester.pumpAndSettle();
      }

      expect(find.text('Hoàn thành nối cặp!'), findsOneWidget);
      expect(find.text('Chọn đúng: 4 · Chọn sai: 1'), findsOneWidget);
      expect(awardedXp, 10);
    });
  });

  group('ToBe lessons data & ToBePracticeScreen', () {
    test('kToBeLessons has 25–30 unique valid A1 items', () {
      expect(kToBeLessons.length, inInclusiveRange(25, 30));

      final ids = <String>{};
      final sentences = <String>{};
      const validBe = {'am', 'is', 'are'};

      for (final item in kToBeLessons) {
        expect(ids.add(item.id), isTrue, reason: 'Duplicate id: ${item.id}');
        expect(
          sentences.add(item.fullSentenceEn.toLowerCase()),
          isTrue,
          reason: 'Duplicate sentence: ${item.fullSentenceEn}',
        );
        expect(validBe.contains(item.correctBe), isTrue);
        expect(item.meaningVi.trim(), isNotEmpty);
        expect(item.explanationVi.trim(), isNotEmpty);
        if (item.type == ToBeQuestionType.fillBlank) {
          expect(item.promptEn, contains('___'));
        }
      }

      expect(
        kToBeLessons.where((e) => e.type == ToBeQuestionType.fillBlank),
        isNotEmpty,
      );
      expect(
        kToBeLessons.where((e) => e.type == ToBeQuestionType.arrangeSentence),
        isNotEmpty,
      );
    });

    testWidgets(
        'ToBePracticeScreen shows Vietnamese hint on wrong [am/is/are] and auto-speaks on correct',
        (tester) async {
      final audio = FakeVocabAudioService();
      var awardedXp = 0;

      await tester.pumpWidget(MaterialApp(
        home: ToBePracticeScreen(
          lessons: const [
            ToBeLessonItem(
              id: 'test_tb_1',
              type: ToBeQuestionType.fillBlank,
              promptEn: 'I ___ from Vietnam.',
              fullSentenceEn: 'I am from Vietnam.',
              meaningVi: 'Tôi đến từ Việt Nam.',
              correctBe: 'am',
              explanationVi: 'Chủ ngữ "I" luôn đi với "am".',
            ),
          ],
          audioService: audio,
          roundLength: 1,
          onAwardXp: (xp) async => awardedXp += xp,
        ),
      ));
      await tester.pumpAndSettle();

      // Wrong answer: tap "is" -> shows 1-line Vietnamese explanation.
      await tester.tap(find.byKey(const ValueKey('to_be_btn_is')));
      await tester.pumpAndSettle();
      expect(find.text('Chủ ngữ "I" luôn đi với "am".'), findsOneWidget);
      expect(audio.spokenSentences, isEmpty);

      // Retry with correct answer "am" -> auto-speaks full sentence.
      await tester.tap(find.byKey(const ValueKey('to_be_btn_am')));
      await tester.pumpAndSettle();
      expect(audio.spokenSentences, ['I am from Vietnam.']);

      await tester.tap(find.text('Xem kết quả'));
      await tester.pumpAndSettle();
      expect(find.text('Hoàn thành bài "to be"!'), findsOneWidget);
      expect(awardedXp, 10);
    });
  });
}
