import 'dart:math';

import 'package:flutter/material.dart';

/// Pure helper logic for tokenizing, filtering, shuffling, and matching
/// short English sentences in `SentenceBuilderScreen` and `ToBePracticeScreen`.
class SentenceTileHelper {
  const SentenceTileHelper._();

  static final RegExp _edgePunctuation = RegExp(r'^[^\w]+|[^\w]+$');

  /// Splits [sentence] into clean word tokens, stripping leading/trailing
  /// punctuation (such as `.`, `,`, `?`, `!`, quotes) while preserving
  /// internal apostrophes (e.g. `I'm`, `isn't`).
  static List<String> tokenize(String sentence) {
    final trimmed = sentence.trim();
    if (trimmed.isEmpty) return const [];
    final tokens = <String>[];
    for (final raw in trimmed.split(RegExp(r'\s+'))) {
      final cleaned = raw.replaceAll(_edgePunctuation, '').trim();
      if (cleaned.isNotEmpty) {
        tokens.add(cleaned);
      }
    }
    return List.unmodifiable(tokens);
  }

  /// Returns `true` when [sentence] has between [minWords] and [maxWords]
  /// clean tokens (default 4–8 words for adult A1–A2 learners).
  static bool isEligibleSentence(
    String sentence, {
    int minWords = 4,
    int maxWords = 8,
  }) {
    final count = tokenize(sentence).length;
    return count >= minWords && count <= maxWords;
  }

  /// Normalizes a single token for case- and punctuation-insensitive matching.
  static String normalizeToken(String token) =>
      token.replaceAll(_edgePunctuation, '').trim().toLowerCase();

  /// Checks whether [selected] matches [expected] in exact word order,
  /// ignoring capitalization and extraneous punctuation.
  static bool matchesOrder(List<String> selected, List<String> expected) {
    if (selected.length != expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (normalizeToken(selected[i]) != normalizeToken(expected[i])) {
        return false;
      }
    }
    return true;
  }

  /// Returns a shuffled copy of [tokens] guaranteed not to match the original
  /// order when at least two distinct tokens exist.
  static List<String> shuffleDistinct(List<String> tokens, {Random? random}) {
    if (tokens.length <= 1) return List<String>.from(tokens);
    final rng = random ?? Random();
    final copy = List<String>.from(tokens);
    final hasDistinct = tokens.toSet().length > 1;
    for (var attempt = 0; attempt < 8; attempt++) {
      copy.shuffle(rng);
      if (!hasDistinct || !matchesOrder(copy, tokens)) {
        return copy;
      }
    }
    // Deterministic swap fallback if random shuffles coincided.
    final first = copy.removeAt(0);
    copy.add(first);
    return copy;
  }
}

/// Reusable large-tile sentence arrangement widget for ages 18–60+.
///
/// Users tap word tiles in the bottom bank to append them to the answer area,
/// and tap placed tiles to return them to the bank.
class WordTileBuilderWidget extends StatelessWidget {
  final List<String> bankTokens;
  final List<int> selectedBankIndices;
  final bool locked;
  final bool? isCorrect;
  final ValueChanged<int> onTapBankIndex;
  final ValueChanged<int> onTapSelectedPosition;
  final VoidCallback onClear;

  const WordTileBuilderWidget({
    super.key,
    required this.bankTokens,
    required this.selectedBankIndices,
    required this.onTapBankIndex,
    required this.onTapSelectedPosition,
    required this.onClear,
    this.locked = false,
    this.isCorrect,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = switch (isCorrect) {
      true => Colors.green.shade600,
      false => scheme.error,
      null => scheme.outlineVariant,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 2),
          ),
          child: selectedBankIndices.isEmpty
              ? Center(
                  child: Text(
                    'Chạm các thẻ từ bên dưới để xếp thành câu…',
                    style: TextStyle(
                      fontSize: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var pos = 0; pos < selectedBankIndices.length; pos++)
                      ActionChip(
                        key: ValueKey('selected_tile_$pos'),
                        label: Text(
                          bankTokens[selectedBankIndices[pos]],
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        backgroundColor: isCorrect == true
                            ? Colors.green.withValues(alpha: 0.16)
                            : scheme.primaryContainer,
                        onPressed:
                            locked ? null : () => onTapSelectedPosition(pos),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        if (!locked && selectedBankIndices.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.refresh, size: 20),
              label: const Text('Xếp lại'),
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            for (var i = 0; i < bankTokens.length; i++)
              _BankWordChip(
                key: ValueKey('bank_tile_$i'),
                word: bankTokens[i],
                used: selectedBankIndices.contains(i),
                locked: locked,
                onTap: () => onTapBankIndex(i),
              ),
          ],
        ),
      ],
    );
  }
}

class _BankWordChip extends StatelessWidget {
  final String word;
  final bool used;
  final bool locked;
  final VoidCallback onTap;

  const _BankWordChip({
    super.key,
    required this.word,
    required this.used,
    required this.locked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(56, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: (used || locked) ? null : onTap,
      child: Text(
        word,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: used ? Colors.transparent : null,
        ),
      ),
    );
  }
}
