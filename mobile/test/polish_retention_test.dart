import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/core/character_voice_lines.dart';
import 'package:lingo_ai/features/ai_call/presentation/avatar_2d_widget.dart';
import 'package:lingo_ai/features/vocabulary/domain/study_session_mixer.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';

VocabItem _word(String id, String word) => VocabItem(
      id: id,
      languageCode: 'en',
      cefrLevel: 'A1',
      topic: 'greetings',
      dayIndex: 1,
      word: word,
      phoneticIpa: '/$word/',
      partOfSpeech: 'noun',
      meaningVi: 'nghĩa $word',
      exampleSentence: 'I like $word.',
      exampleTranslationVi: 'Tôi thích $word.',
    );

void main() {
  group('StudySessionMixer', () {
    test('mixes 70% new and 30% learned words when history >= 3', () {
      final newWords = [for (var i = 0; i < 10; i++) _word('n$i', 'new$i')];
      final oldWords = [for (var i = 0; i < 6; i++) _word('o$i', 'old$i')];

      final mixed = StudySessionMixer.buildMixedPool(
        newWords: newWords,
        learnedWords: oldWords,
        targetCount: 10,
        random: Random(42),
      );
      expect(mixed.length, 10);
      final oldCount = mixed.where((w) => w.id.startsWith('o')).length;
      final newCount = mixed.where((w) => w.id.startsWith('n')).length;
      expect(oldCount, 3);
      expect(newCount, 7);
    });

    test('falls back to 100% new words on Day 1 (< 3 learned words)', () {
      final newWords = [for (var i = 0; i < 10; i++) _word('n$i', 'new$i')];
      final oldWords = [_word('o1', 'old1')];
      final mixed = StudySessionMixer.buildMixedPool(
        newWords: newWords,
        learnedWords: oldWords,
        targetCount: 10,
        random: Random(42),
      );
      expect(mixed.length, 10);
      expect(mixed.every((w) => w.id.startsWith('n')), isTrue);
    });

    test('reinserts wrong item 2–3 positions ahead in queue', () {
      final q = [for (var i = 0; i < 6; i++) _word('w$i', 'word$i')];
      final updated = StudySessionMixer.reinsertWrongItem(q, 1, q[1], offset: 2);
      expect(updated.length, 7);
      expect(updated[4].id, 'w1');
    });
  });

  group('CharacterVoiceLines', () {
    test('contrasts Milo gentle tone vs Rex moderate and max_roast', () {
      final milo = CharacterVoiceLines.streakReminder(
        character: LingoCharacter.milo,
        streakDays: 5,
        completedToday: false,
      );
      final rexMod = CharacterVoiceLines.streakReminder(
        character: LingoCharacter.rex,
        streakDays: 5,
        completedToday: false,
        rexLevel: RexRoastLevel.moderate,
      );
      final rexMax = CharacterVoiceLines.streakReminder(
        character: LingoCharacter.rex,
        streakDays: 5,
        completedToday: false,
        rexLevel: RexRoastLevel.maxRoast,
      );

      expect(milo, isNot(equals(rexMod)));
      expect(rexMod, isNot(equals(rexMax)));
      expect(rexMax.contains('bay màu'), isTrue);
    });
  });
}
