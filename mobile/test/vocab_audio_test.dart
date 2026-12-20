import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/core/audio/vocab_audio_service.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';
import 'package:lingo_ai/features/vocabulary/presentation/flashcard_screen.dart';
import 'package:lingo_ai/features/vocabulary/presentation/quick_quiz_screen.dart';
import 'package:lingo_ai/features/vocabulary/presentation/vocabulary_detail_screen.dart';

class FakeVocabAudioService implements VocabAudioService {
  final List<String> spokenWords = [];
  final List<String> slowWords = [];
  final List<String> spokenSentences = [];
  int stopCount = 0;
  bool disposed = false;
  bool simulateFailure = false;

  AudioPlaybackResult _result() => simulateFailure
      ? const AudioPlaybackResult.failure(
          'Thiết bị chưa cài giọng đọc tiếng Anh (TTS).')
      : const AudioPlaybackResult.success();

  @override
  Future<AudioPlaybackResult> speakWord(String word, {String? audioUrl}) async {
    spokenWords.add(word);
    return _result();
  }

  @override
  Future<AudioPlaybackResult> speakSlow(String word, {String? audioUrl}) async {
    slowWords.add(word);
    return _result();
  }

  @override
  Future<AudioPlaybackResult> speakSentence(
    String sentence, {
    String? audioUrl,
  }) async {
    spokenSentences.add(sentence);
    return _result();
  }

  @override
  Future<AudioPlaybackResult> speakWithSpeed(
    String text, {
    double speedMultiplier = 1.0,
    String? audioUrl,
  }) async {
    spokenSentences.add(text);
    return _result();
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await stop();
  }
}

VocabItem _sampleWord({
  String id = 'w001',
  String word = 'hello',
  String meaning = 'xin chào',
  String example = 'Hello, my name is Lan.',
}) =>
    VocabItem(
      id: id,
      word: word,
      phoneticIpa: '/həˈloʊ/',
      partOfSpeech: 'interjection',
      meaningVi: meaning,
      exampleSentence: example,
      exampleTranslationVi: 'Xin chào, tên mình là Lan.',
      topic: 'greetings',
      dayIndex: 1,
      isVerified: false,
    );

void main() {
  group('VocabularyDetailScreen audio controls', () {
    testWidgets('plays normal, slow, and example sentence; stops on dispose',
        (tester) async {
      final fakeAudio = FakeVocabAudioService();
      final item = _sampleWord();
      final state = SrsState(vocabId: item.id, nextReviewAt: DateTime(2026));

      await tester.pumpWidget(MaterialApp(
        home: VocabularyDetailScreen(
          item: item,
          state: state,
          audioService: fakeAudio,
        ),
      ));

      await tester.tap(find.text('Nghe'));
      await tester.pump();
      expect(fakeAudio.spokenWords, ['hello']);

      await tester.tap(find.text('Nghe chậm'));
      await tester.pump();
      expect(fakeAudio.slowWords, ['hello']);

      await tester.tap(find.text('Nghe câu ví dụ'));
      await tester.pump();
      expect(fakeAudio.spokenSentences, ['Hello, my name is Lan.']);

      // Replace widget tree to trigger dispose -> stop() must be called.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(fakeAudio.stopCount, greaterThanOrEqualTo(1));
      expect(fakeAudio.disposed, isFalse);
    });

    testWidgets('shows Vietnamese SnackBar when TTS engine fails',
        (tester) async {
      final fakeAudio = FakeVocabAudioService()..simulateFailure = true;
      final item = _sampleWord();
      final state = SrsState(vocabId: item.id, nextReviewAt: DateTime(2026));

      await tester.pumpWidget(MaterialApp(
        home: VocabularyDetailScreen(
          item: item,
          state: state,
          audioService: fakeAudio,
        ),
      ));

      await tester.tap(find.text('Nghe'));
      await tester.pump();
      expect(
        find.text('Thiết bị chưa cài giọng đọc tiếng Anh (TTS).'),
        findsOneWidget,
      );
    });
  });

  group('FlashcardScreen audio controls', () {
    testWidgets('front speaks word, back speaks example, auto-speak works',
        (tester) async {
      final fakeAudio = FakeVocabAudioService();
      final w1 = _sampleWord(id: 'w1', word: 'coffee', meaning: 'cà phê');
      final w2 = _sampleWord(id: 'w2', word: 'water', meaning: 'nước');
      final cards = [
        MapEntry(w1, SrsState(vocabId: w1.id, nextReviewAt: DateTime(2026))),
        MapEntry(w2, SrsState(vocabId: w2.id, nextReviewAt: DateTime(2026))),
      ];

      await tester.pumpWidget(MaterialApp(
        home: FlashcardScreen(
          cards: cards,
          audioService: fakeAudio,
          initialAutoSpeak: true,
          resultToRating: (_) => SrsRating.good,
          onReviewed: (_, __) {},
          onFinish: () {},
        ),
      ));
      await tester.pump();

      // Auto-speak spoke the first card automatically.
      expect(fakeAudio.spokenWords, ['coffee']);

      // Tap slow button on front without flipping card.
      await tester.tap(find.text('Nghe chậm'));
      await tester.pump();
      expect(fakeAudio.slowWords, ['coffee']);
      expect(find.text('Lật thẻ'), findsOneWidget);

      // Flip card and play example sentence on back.
      await tester.tap(find.text('Lật thẻ'));
      await tester.pump();
      await tester.tap(find.text('Nghe câu ví dụ'));
      await tester.pump();
      expect(fakeAudio.spokenSentences, [w1.exampleSentence]);

      // Advance to next card -> stops audio and auto-speaks 'water'.
      await tester.tap(find.text('Thuộc rồi'));
      await tester.pump();
      expect(fakeAudio.stopCount, greaterThanOrEqualTo(2));
      expect(fakeAudio.spokenWords.first, 'coffee');
      expect(fakeAudio.spokenWords.last, 'water');
    });
  });

  group('QuickQuizScreen audio controls', () {
    testWidgets('plays normal & slow pronunciation for current question word',
        (tester) async {
      final fakeAudio = FakeVocabAudioService();
      final words = [
        _sampleWord(id: 'w1', word: 'morning', meaning: 'buổi sáng'),
        _sampleWord(id: 'w2', word: 'evening', meaning: 'buổi tối'),
      ];

      await tester.pumpWidget(MaterialApp(
        home: QuickQuizScreen(
          words: words,
          audioService: fakeAudio,
          onAnswered: (_, __) {},
          onFinish: () {},
        ),
      ));

      await tester.tap(find.text('Nghe phát âm'));
      await tester.pump();
      expect(fakeAudio.spokenWords, ['morning']);

      await tester.tap(find.text('Chậm'));
      await tester.pump();
      expect(fakeAudio.slowWords, ['morning']);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(fakeAudio.stopCount, greaterThanOrEqualTo(1));
    });
  });
}
