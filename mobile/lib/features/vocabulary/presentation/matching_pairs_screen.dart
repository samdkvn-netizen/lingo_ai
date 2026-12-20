import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/widgets/lesson_celebration.dart';
import '../domain/vocab_srs.dart';

/// Pure helpers for building Matching Pairs rounds.
class MatchingPairsHelper {
  const MatchingPairsHelper._();

  /// Picks up to [count] (default 5) distinct vocabulary items for a round.
  static List<VocabItem> pickRoundWords(
    List<VocabItem> pool, {
    int count = 5,
    Random? random,
  }) {
    final seen = <String>{};
    final unique = <VocabItem>[];
    for (final item in pool) {
      final key = item.word.trim().toLowerCase();
      if (key.isEmpty || item.meaningVi.trim().isEmpty) continue;
      if (seen.add(key)) {
        unique.add(item);
      }
    }
    if (unique.length <= count) return List.unmodifiable(unique);
    final rng = random ?? Random();
    final copy = List<VocabItem>.from(unique)..shuffle(rng);
    return List.unmodifiable(copy.take(count).toList());
  }
}

/// Interactive offline **Matching Pairs** screen with pronunciation.
///
/// - Shows 4–5 pairs/round in two large columns (English left, Vietnamese right).
/// - Tapping an English card immediately pronounces it via [VocabAudioService].
/// - Correct pair locks green; wrong pair flashes red briefly then allows retry.
class MatchingPairsScreen extends StatefulWidget {
  final List<VocabItem> words;
  final VocabAudioService? audioService;
  final int pairCount;
  final Future<void> Function(int xp)? onAwardXp;
  final Random? random;

  const MatchingPairsScreen({
    super.key,
    required this.words,
    this.audioService,
    this.pairCount = 5,
    this.onAwardXp,
    this.random,
  });

  @override
  State<MatchingPairsScreen> createState() => _MatchingPairsScreenState();
}

class _MatchingPairsScreenState extends State<MatchingPairsScreen> {
  static const int _xpReward = 10;

  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  List<VocabItem> _leftItems = const [];
  List<VocabItem> _rightItems = const [];
  final Set<String> _matchedIds = <String>{};

  String? _selectedLeftId;
  String? _selectedRightId;
  String? _wrongLeftId;
  String? _wrongRightId;

  int _correctCount = 0;
  int _wrongCount = 0;
  bool _roundCompleted = false;
  bool _xpAwarded = false;
  Timer? _mismatchTimer;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _startNewRound();
  }

  @override
  void dispose() {
    _mismatchTimer?.cancel();
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  void _startNewRound() {
    _mismatchTimer?.cancel();
    _audio.stop();
    final rng = widget.random ?? Random();
    final picked = MatchingPairsHelper.pickRoundWords(
      widget.words,
      count: widget.pairCount.clamp(4, 5),
      random: rng,
    );
    final shuffledRight = List<VocabItem>.from(picked)..shuffle(rng);
    // Avoid identical order when > 1 pair.
    if (picked.length > 1 &&
        List.generate(picked.length, (i) => picked[i].id == shuffledRight[i].id)
            .every((same) => same)) {
      final first = shuffledRight.removeAt(0);
      shuffledRight.add(first);
    }

    setState(() {
      _leftItems = picked;
      _rightItems = shuffledRight;
      _matchedIds.clear();
      _selectedLeftId = null;
      _selectedRightId = null;
      _wrongLeftId = null;
      _wrongRightId = null;
      _correctCount = 0;
      _wrongCount = 0;
      _roundCompleted = false;
      _xpAwarded = false;
    });
  }

  void _tapEnglish(VocabItem item) {
    if (_matchedIds.contains(item.id) || _roundCompleted) return;
    _mismatchTimer?.cancel();
    // Auto-pronounce English word immediately on tap.
    _audio.speakWord(item.word, audioUrl: item.audioUrl);

    setState(() {
      _wrongLeftId = null;
      _wrongRightId = null;
      _selectedLeftId = item.id;
    });
    _evaluatePairIfReady();
  }

  void _tapVietnamese(VocabItem item) {
    if (_matchedIds.contains(item.id) || _roundCompleted) return;
    _mismatchTimer?.cancel();

    setState(() {
      _wrongLeftId = null;
      _wrongRightId = null;
      _selectedRightId = item.id;
    });
    _evaluatePairIfReady();
  }

  void _evaluatePairIfReady() {
    final leftId = _selectedLeftId;
    final rightId = _selectedRightId;
    if (leftId == null || rightId == null) return;

    if (leftId == rightId) {
      setState(() {
        _matchedIds.add(leftId);
        _selectedLeftId = null;
        _selectedRightId = null;
        _correctCount++;
      });
      if (_matchedIds.length == _leftItems.length) {
        _onRoundComplete();
      }
    } else {
      setState(() {
        _wrongCount++;
        _wrongLeftId = leftId;
        _wrongRightId = rightId;
        _selectedLeftId = null;
        _selectedRightId = null;
      });
      _mismatchTimer = Timer(const Duration(milliseconds: 450), () {
        if (!mounted) return;
        setState(() {
          _wrongLeftId = null;
          _wrongRightId = null;
        });
      });
    }
  }

  Future<void> _onRoundComplete() async {
    setState(() => _roundCompleted = true);
    if (!_xpAwarded && widget.onAwardXp != null) {
      _xpAwarded = true;
      try {
        await widget.onAwardXp!(_xpReward);
      } catch (_) {
        // Non-fatal: summary still displays cleanly.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_leftItems.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Nối cặp có phát âm')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Chưa đủ từ vựng để bắt đầu bài nối cặp.',
              style: TextStyle(fontSize: 18),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nối cặp có phát âm'),
      ),
      body: SafeArea(
        child: _roundCompleted ? _buildSummary(context) : _buildBoard(context),
      ),
    );
  }

  Widget _buildBoard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Đã nối: ${_matchedIds.length}/${_leftItems.length} cặp',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              'Đúng: $_correctCount · Sai: $_wrongCount',
              style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Chạm thẻ tiếng Anh (tự phát âm) rồi chạm nghĩa tiếng Việt tương ứng.',
          style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Tiếng Anh',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  for (final item in _leftItems)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _PairCard(
                        key: ValueKey('match_en_${item.id}'),
                        label: item.word,
                        leadingIcon: Icons.volume_up_rounded,
                        isMatched: _matchedIds.contains(item.id),
                        isSelected: _selectedLeftId == item.id,
                        isWrong: _wrongLeftId == item.id,
                        onTap: () => _tapEnglish(item),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Nghĩa tiếng Việt',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  for (final item in _rightItems)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _PairCard(
                        key: ValueKey('match_vi_${item.id}'),
                        label: item.meaningVi,
                        isMatched: _matchedIds.contains(item.id),
                        isSelected: _selectedRightId == item.id,
                        isWrong: _wrongRightId == item.id,
                        onTap: () => _tapVietnamese(item),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSummary(BuildContext context) {
    return LessonCelebration(
      icon: Icons.emoji_events_rounded,
      accentColor: Colors.amber.shade700,
      title: 'Hoàn thành nối cặp!',
      subtitle: 'Chọn đúng: $_correctCount · Chọn sai: $_wrongCount',
      xpAwarded: widget.onAwardXp != null ? _xpReward : null,
      primaryActionLabel: 'Chơi lượt mới',
      onPrimaryAction: _startNewRound,
      onSecondaryAction: () => Navigator.of(context).pop(),
    );
  }
}

class _PairCard extends StatelessWidget {
  final String label;
  final IconData? leadingIcon;
  final bool isMatched;
  final bool isSelected;
  final bool isWrong;
  final VoidCallback onTap;

  const _PairCard({
    super.key,
    required this.label,
    required this.isMatched,
    required this.isSelected,
    required this.isWrong,
    required this.onTap,
    this.leadingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color bg;
    final Color border;
    if (isMatched) {
      bg = Colors.green.withValues(alpha: 0.16);
      border = Colors.green.shade600;
    } else if (isWrong) {
      bg = scheme.errorContainer;
      border = scheme.error;
    } else if (isSelected) {
      bg = scheme.primaryContainer;
      border = scheme.primary;
    } else {
      bg = scheme.surface;
      border = scheme.outlineVariant;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: border,
          width: (isSelected || isMatched || isWrong) ? 2.2 : 1.2,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: isMatched ? null : onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 62),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                if (isMatched) ...[
                  Icon(Icons.check_circle,
                      size: 20, color: Colors.green.shade700),
                  const SizedBox(width: 6),
                ] else if (leadingIcon != null) ...[
                  Icon(leadingIcon, size: 20, color: scheme.primary),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
