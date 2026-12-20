import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import 'vocab_srs.dart';

/// Pure study session algorithms for Endless Practice, Interleaved 2-Layer
/// Review, and Yesterday-Today 70/30 Vocabulary Linking (100% offline, 0đ).
class StudySessionMixer {
  const StudySessionMixer._();

  /// Builds a mixed word pool targeting **70% new words + 30% previously
  /// learned words**. Gracefully falls back to 100% new words on Day 1 when
  /// fewer than 3 learned words exist.
  static List<VocabItem> buildMixedPool({
    required List<VocabItem> newWords,
    required List<VocabItem> learnedWords,
    int targetCount = 10,
    Random? random,
  }) {
    if (newWords.isEmpty && learnedWords.isEmpty) return const [];
    final rng = random ?? Random();
    final newIds = {for (final w in newWords) w.id};
    final oldPool = learnedWords.where((w) => !newIds.contains(w.id)).toList()
      ..shuffle(rng);
    final freshPool = List<VocabItem>.of(newWords)..shuffle(rng);

    if (oldPool.length < 3) {
      return freshPool.take(targetCount).toList();
    }

    final oldTarget = (targetCount * 0.3).round().clamp(1, oldPool.length);
    final newTarget = (targetCount - oldTarget).clamp(0, freshPool.length);
    final result = <VocabItem>[
      ...freshPool.take(newTarget),
      ...oldPool.take(oldTarget),
    ];
    if (result.length < targetCount) {
      final usedIds = {for (final w in result) w.id};
      for (final w in [...freshPool, ...oldPool]) {
        if (result.length >= targetCount) break;
        if (usedIds.add(w.id)) result.add(w);
      }
    }
    result.shuffle(rng);
    return result;
  }

  /// Selects 3–5 warm-up words from previously studied & due SRS words for the
  /// 60-second session warm-up (returns empty on Day 1 when no history exists).
  static List<VocabItem> buildWarmupWords({
    required List<VocabItem> dueWords,
    required List<VocabItem> recentlyLearnedWords,
    int maxCount = 5,
  }) {
    final seen = <String>{};
    final result = <VocabItem>[];
    for (final w in [...dueWords, ...recentlyLearnedWords]) {
      if (result.length >= maxCount) break;
      if (seen.add(w.id)) result.add(w);
    }
    return result.length >= 3 ? result : const [];
  }

  /// Re-inserts a missed [wrongItem] back into [queue] 2–3 positions ahead of
  /// [currentIndex] so the learner reinforces it immediately within the same
  /// session. Returns a new list without mutating the caller's list.
  static List<VocabItem> reinsertWrongItem(
    List<VocabItem> queue,
    int currentIndex,
    VocabItem wrongItem, {
    int offset = 2,
  }) {
    final next = List<VocabItem>.of(queue);
    final insertAt = (currentIndex + offset + 1).clamp(0, next.length);
    next.insert(insertAt, wrongItem);
    return next;
  }
}

/// Renders an English example sentence with **2-color Combo Highlighting**:
/// - Current new word -> Indigo/Amber highlight (bold)
/// - Previously known words -> Emerald highlight (semi-bold)
class ComboSentenceText extends StatelessWidget {
  final String sentence;
  final String newWord;
  final Set<String> knownWordsLower;
  final TextStyle? baseStyle;

  const ComboSentenceText({
    super.key,
    required this.sentence,
    required this.newWord,
    this.knownWordsLower = const {},
    this.baseStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = baseStyle ??
        theme.textTheme.bodyLarge?.copyWith(fontSize: 16.5, height: 1.45) ??
        const TextStyle(fontSize: 16.5, height: 1.45);
    final newLower = newWord.trim().toLowerCase();
    final tokens = sentence.split(RegExp(r'(\s+)'));

    return RichText(
      text: TextSpan(
        style: style,
        children: [
          for (final token in tokens)
            _spanForToken(token, newLower, theme),
        ],
      ),
    );
  }

  TextSpan _spanForToken(String token, String newLower, ThemeData theme) {
    final clean = token.toLowerCase().replaceAll(RegExp(r"[^a-z']"), '');
    if (clean.isEmpty) return TextSpan(text: token);

    if (newLower.isNotEmpty &&
        (clean == newLower ||
            (newLower.length >= 4 && clean.startsWith(newLower)))) {
      return TextSpan(
        text: token,
        style: TextStyle(
          color: theme.brightness == Brightness.dark
              ? LingoColors.streakAmber
              : LingoColors.indigoBright,
          fontWeight: FontWeight.w800,
          decoration: TextDecoration.underline,
        ),
      );
    }

    if (knownWordsLower.contains(clean)) {
      return TextSpan(
        text: token,
        style: TextStyle(
          color: theme.brightness == Brightness.dark
              ? LingoColors.successDark
              : LingoColors.successLight,
          fontWeight: FontWeight.w700,
        ),
      );
    }

    return TextSpan(text: token);
  }
}
