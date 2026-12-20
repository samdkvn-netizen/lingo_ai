import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/core/character_voice_lines.dart';
import 'package:lingo_ai/features/ai_call/domain/voice_drill_engine.dart';
import 'package:lingo_ai/features/ai_call/presentation/avatar_2d_widget.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';

VocabItem _item(String id, String word, String vi, String sent, String sentVi) =>
    VocabItem(
      id: id,
      languageCode: 'en',
      cefrLevel: 'A1',
      topic: 'greetings',
      dayIndex: 1,
      word: word,
      phoneticIpa: '/$word/',
      partOfSpeech: 'noun',
      meaningVi: vi,
      exampleSentence: sent,
      exampleTranslationVi: sentVi,
    );

void main() {
  group('VoiceDrillEngine', () {
    test('progresses from word drill (Stage 1) to sentence drill (Stage 2) and rates SRS good', () {
      final words = [
        _item('w1', 'hello', 'xin chào', 'Hello my friend.', 'Xin chào bạn của tôi.'),
        _item('w2', 'coffee', 'cà phê', 'I drink coffee every morning.', 'Tôi uống cà phê mỗi sáng.'),
      ];
      final engine = VoiceDrillEngine(
        words: words,
        character: LingoCharacter.milo,
      );

      final p1 = engine.currentPrompt!;
      expect(p1.stage, VoiceDrillStage.wordViToEn);
      expect(p1.promptVi.contains('xin chào'), isTrue);

      final r1 = engine.evaluateSpokenAnswer('Hello!');
      expect(r1.isCorrect, isTrue);
      expect(r1.srsRatingToSave, SrsRating.good);

      final p2 = engine.currentPrompt!;
      expect(p2.stage, VoiceDrillStage.sentenceViToEn);
      expect(p2.targetEn, 'Hello my friend.');

      final r2 = engine.evaluateSpokenAnswer('hello my friend');
      expect(r2.isCorrect, isTrue);
      expect(engine.currentWordIndex, 1);
    });

    test('enforces max 1 retry per missed word then marks SRS forgot and advances', () {
      final words = [
        _item('w1', 'coffee', 'cà phê', 'I drink coffee.', 'Tôi uống cà phê.'),
        _item('w2', 'water', 'nước', 'I drink water.', 'Tôi uống nước.'),
      ];
      final engine = VoiceDrillEngine(
        words: words,
        character: LingoCharacter.rex,
        rexLevel: RexRoastLevel.maxRoast,
      );

      // 1st miss -> retry once with Rex max_roast feedback
      final miss1 = engine.evaluateSpokenAnswer('Quên rồi');
      expect(miss1.isCorrect, isFalse);
      expect(miss1.needsRetryOnce, isTrue);
      expect(miss1.srsRatingToSave, isNull);
      expect(engine.isAwaitingRetry, isTrue);
      expect(engine.currentWordIndex, 0);

      // 2nd miss -> SRS forgot & advances to next word (no infinite loop)
      final miss2 = engine.evaluateSpokenAnswer('không biết');
      expect(miss2.isCorrect, isFalse);
      expect(miss2.needsRetryOnce, isFalse);
      expect(miss2.srsRatingToSave, SrsRating.forgot);
      expect(engine.currentWordIndex, 1);
    });
  });
}
