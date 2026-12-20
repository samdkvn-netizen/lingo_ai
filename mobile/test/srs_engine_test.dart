import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';

void main() {
  final t0 = DateTime(2026, 12, 17, 8);

  SrsState fresh(String id) =>
      SrsState(vocabId: id, nextReviewAt: t0);

  group('SRS engine — forgotten (Quên)', () {
    test('resets interval & repetitions and schedules same-day review', () {
      final s = SrsState(
        vocabId: 'w1',
        status: VocabStatus.learning,
        easeFactor: 2.5,
        intervalDays: 10,
        repetitions: 2,
        nextReviewAt: t0,
      );
      final r = SrsEngine.review(
          current: s, rating: SrsRating.forgot, now: t0);
      expect(r.intervalDays, 0);
      expect(r.repetitions, 0);
      expect(r.easeFactor, closeTo(2.3, 0.001));
      expect(r.status, VocabStatus.learning);
      expect(r.nextReviewAt, t0.add(Duration(days: 0)));
    });

    test('ease factor never drops below minimum', () {
      var s = fresh('w2');
      for (var i = 0; i < 20; i++) {
        s = SrsEngine.review(
            current: s, rating: SrsRating.forgot, now: t0);
      }
      expect(s.easeFactor, greaterThanOrEqualTo(SrsEngine.minEase));
    });
  });

  group('SRS engine — hard (Khó)', () {
    test('small growth x1.2 and ease decreases', () {
      final s = SrsState(
        vocabId: 'w3',
        easeFactor: 2.5,
        intervalDays: 10,
        repetitions: 2,
        nextReviewAt: t0,
      );
      final r = SrsEngine.review(current: s, rating: SrsRating.hard, now: t0);
      expect(r.intervalDays, 12); // round(10*1.2)
      expect(r.repetitions, 3);
      expect(r.easeFactor, closeTo(2.4, 0.001));
      expect(r.status, VocabStatus.learning);
      expect(r.nextReviewAt, t0.add(const Duration(days: 12)));
    });

    test('first hard review gives 1 day', () {
      final r = SrsEngine.review(
          current: fresh('w4'), rating: SrsRating.hard, now: t0);
      expect(r.intervalDays, 1);
    });
  });

  group('SRS engine — good (Nhớ tốt)', () {
    test('progression 0 -> 1 -> 3 -> 3*ease', () {
      var s = fresh('w5');
      s = SrsEngine.review(current: s, rating: SrsRating.good, now: t0);
      expect(s.intervalDays, 1);
      s = SrsEngine.review(current: s, rating: SrsRating.good, now: t0);
      expect(s.intervalDays, 3);
      s = SrsEngine.review(current: s, rating: SrsRating.good, now: t0);
      expect(s.intervalDays, (3 * s.easeFactor).round());
    });

    test('ease increases but capped at max', () {
      var s = fresh('w6');
      for (var i = 0; i < 50; i++) {
        s = SrsEngine.review(current: s, rating: SrsRating.good, now: t0);
      }
      expect(s.easeFactor, lessThanOrEqualTo(SrsEngine.maxEase));
    });

    test('NEVER mastered just from seeing / early reps', () {
      var s = fresh('w7');
      s = SrsEngine.review(current: s, rating: SrsRating.good, now: t0);
      s = SrsEngine.review(current: s, rating: SrsRating.good, now: t0);
      expect(s.status, isNot(VocabStatus.mastered));
    });

    test('mastered only after 3+ good reps AND interval >= 21 days', () {
      var s = fresh('w8');
      var guard = 0;
      while (s.status != VocabStatus.mastered && guard < 100) {
        s = SrsEngine.review(current: s, rating: SrsRating.good, now: t0);
        guard++;
      }
      expect(s.status, VocabStatus.mastered);
      expect(s.repetitions, greaterThanOrEqualTo(3));
      expect(s.intervalDays,
          greaterThanOrEqualTo(SrsEngine.masteredMinIntervalDays));
    });
  });

  group('SRS due logic', () {
    test('learning word past next_review_at is due', () {
      final s = SrsState(
        vocabId: 'w9',
        status: VocabStatus.learning,
        nextReviewAt: t0.subtract(const Duration(hours: 1)),
      );
      expect(SrsEngine.isDue(s, now: t0), isTrue);
    });

    test('new & mastered words are never "due"', () {
      final n = fresh('w10');
      final m = SrsState(
        vocabId: 'w11',
        status: VocabStatus.mastered,
        nextReviewAt: t0.subtract(const Duration(days: 5)),
      );
      expect(SrsEngine.isDue(n, now: t0), isFalse);
      expect(SrsEngine.isDue(m, now: t0), isFalse);
    });

    test('future next_review_at is not due', () {
      final s = SrsEngine.review(
          current: fresh('w12'), rating: SrsRating.good, now: t0);
      expect(SrsEngine.isDue(s, now: t0), isFalse);
      expect(
          SrsEngine.isDue(s, now: t0.add(const Duration(days: 2))), isTrue);
    });
  });

  group('Model serialization', () {
    test('SrsState round-trips through map', () {
      final s = SrsState(
        vocabId: 'w13',
        status: VocabStatus.reviewDue,
        easeFactor: 2.35,
        intervalDays: 6,
        repetitions: 4,
        nextReviewAt: t0,
      );
      final back = SrsState.fromMap(s.toMap());
      expect(back.vocabId, 'w13');
      expect(back.status, VocabStatus.reviewDue);
      expect(back.easeFactor, 2.35);
      expect(back.intervalDays, 6);
      expect(back.repetitions, 4);
      expect(back.nextReviewAt, t0);
    });

    test('VocabItem parses content-pack JSON shape', () {
      final item = VocabItem.fromJson({
        'id': 'w001',
        'word': 'hello',
        'phonetic_ipa': '/həˈloʊ/',
        'part_of_speech': 'interjection',
        'meaning_vi': 'xin chào',
        'example_sentence': 'Hello!',
        'example_translation_vi': 'Xin chào!',
        'topic': 'greetings',
        'day_index': 1,
        'is_verified': false,
      });
      expect(item.word, 'hello');
      expect(item.isVerified, isFalse);
      final map = item.toMap();
      expect(map['is_verified'], 0);
      expect(VocabItem.fromMap(map).word, 'hello');
    });
  });
}
