import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/journal/domain/offline_sentence_corrector.dart';
import 'package:lingo_ai/features/phrasebook/data/survival_phrasebook.dart';

void main() {
  test('Quick Survival Phrasebook has 60 unique phrases across 6 categories', () {
    expect(kSurvivalPhrases.length, 60);
    expect(kSurvivalCategoryLabels.length, 6);
    final ids = kSurvivalPhrases.map((p) => p.id).toSet();
    expect(ids.length, 60);
    for (final cat in kSurvivalCategoryLabels.keys) {
      final count = kSurvivalPhrases.where((p) => p.categoryKey == cat).length;
      expect(count, 10, reason: 'Category $cat should have 10 phrases');
    }
  });

  test('OfflineSentenceCorrector fixes missing to-be and capitalization', () {
    final res = OfflineSentenceCorrector.correct(
      'today i very tired',
      isRex: true,
    );
    expect(res.correctedEn, 'Today I am very tired.');
    expect(res.explanationVi, contains('am'));
    expect(res.characterCommentVi, isNotEmpty);
  });
}
