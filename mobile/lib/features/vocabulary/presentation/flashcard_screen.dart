import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../domain/vocab_srs.dart';

/// Review-mode for a flashcard: rating 3 levels only (Quên / Hơi nhớ / Thuộc rồi).
enum FlashcardResult { forgot, hard, good }

/// Minimal, readable flashcard screen for adults 18-60+ with offline TTS,
/// 1-thumb swipe gestures, Audio-Only listening mode, and SRS interval hints.
/// Parent (controller/repository) applies [SrsEngine.review] in [onReviewed].
class FlashcardScreen extends StatefulWidget {
  final List<MapEntry<VocabItem, SrsState>> cards;
  final SrsRating Function(FlashcardResult result) resultToRating;
  final void Function(VocabItem item, FlashcardResult result) onReviewed;
  final VoidCallback onFinish;
  final VocabAudioService? audioService;
  final bool initialAutoSpeak;

  /// When true ("Luyện tai — Audio Only"), the front face hides the written
  /// English word & IPA so the learner practices pure listening recall first.
  final bool audioOnlyFront;

  const FlashcardScreen({
    super.key,
    required this.cards,
    required this.resultToRating,
    required this.onReviewed,
    required this.onFinish,
    this.audioService,
    this.initialAutoSpeak = false,
    this.audioOnlyFront = false,
  });

  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen>
    with SingleTickerProviderStateMixin {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  late final AnimationController _flipController;
  late final Animation<double> _flipCurve;
  late List<MapEntry<VocabItem, SrsState>> _queue;
  final Set<String> _reinsertedIds = <String>{};
  late bool _autoSpeak;
  int _index = 0;
  bool _flipped = false;
  double _dragDx = 0;
  bool _finishScheduled = false;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _queue = List<MapEntry<VocabItem, SrsState>>.of(widget.cards);
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
      value: 1.0,
    );
    _flipCurve = CurvedAnimation(
      parent: _flipController,
      curve: Curves.easeOutCubic,
    );
    _autoSpeak = widget.initialAutoSpeak || widget.audioOnlyFront;
    if (_autoSpeak && _queue.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _index >= _queue.length) return;
        final item = _queue[_index].key;
        _play(() => _audio.speakWord(item.word, audioUrl: item.audioUrl));
      });
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  void _setFlipped(bool flipped) {
    LingoHaptics.selection();
    _audio.stop();
    setState(() => _flipped = flipped);
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _flipController.value = 1.0;
    } else {
      _flipController.forward(from: 0.0);
    }
    if (flipped && _index < _queue.length) {
      final item = _queue[_index].key;
      _play(() => _audio.speakWord(item.word, audioUrl: item.audioUrl));
    }
  }

  Future<void> _play(Future<AudioPlaybackResult> Function() action) async {
    final result = await action();
    if (!result.ok && mounted && result.errorMessageVi != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(result.errorMessageVi!)));
    }
  }

  void _review(FlashcardResult r) {
    if (_index >= _queue.length) return;
    if (r == FlashcardResult.good) {
      LingoHaptics.medium();
    } else {
      LingoHaptics.light();
    }
    final entry = _queue[_index];
    final item = entry.key;
    _audio.stop();
    widget.onReviewed(item, r);
    if (!mounted) return;

    setState(() {
      if (r == FlashcardResult.forgot && !_reinsertedIds.contains(item.id)) {
        _reinsertedIds.add(item.id);
        final updatedState = SrsEngine.review(
          current: entry.value,
          rating: widget.resultToRating(r),
        );
        final insertAt = math.min(_index + 3, _queue.length);
        _queue.insert(insertAt, MapEntry(item, updatedState));
      }
      _index++;
      _flipped = false;
      _dragDx = 0;
    });
    _flipController.value = 1.0;
    if (_autoSpeak && _index < _queue.length) {
      final nextItem = _queue[_index].key;
      _play(() => _audio.speakWord(nextItem.word, audioUrl: nextItem.audioUrl));
    }
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    setState(() {
      _dragDx = (_dragDx + details.delta.dx).clamp(-140.0, 140.0);
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    final vx = details.primaryVelocity ?? 0;
    if (_dragDx < -72 || vx < -320) {
      _review(FlashcardResult.forgot);
    } else if (_dragDx > 72 || vx > 320) {
      _review(FlashcardResult.good);
    } else {
      setState(() => _dragDx = 0);
    }
  }

  String _intervalHint(int days) {
    if (days <= 0) return 'Ôn lại ngay';
    if (days == 1) return 'Sau 1 ngày';
    return 'Sau $days ngày';
  }

  @override
  Widget build(BuildContext context) {
    if (_index >= _queue.length) {
      if (!_finishScheduled) {
        _finishScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => widget.onFinish());
      }
      return const SizedBox.shrink();
    }
    final entry = _queue[_index];
    final item = entry.key;
    final state = entry.value;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mutedColor = colors.onSurfaceVariant;
    final nextHard = SrsEngine.review(current: state, rating: SrsRating.hard);
    final nextGood = SrsEngine.review(current: state, rating: SrsRating.good);
    final isOneStepFromMastery = state.status != VocabStatus.mastered &&
        nextGood.status == VocabStatus.mastered;
    final isSwipeLeft = _dragDx < -24;
    final isSwipeRight = _dragDx > 24;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.audioOnlyFront
              ? 'Luyện tai  ${_index + 1}/${_queue.length}'
              : 'Flashcard  ${_index + 1}/${_queue.length}',
        ),
        actions: [
          IconButton(
            tooltip: _autoSpeak
                ? 'Tự phát âm khi mở thẻ: Bật'
                : 'Tự phát âm khi mở thẻ: Tắt',
            icon: Icon(_autoSpeak ? Icons.volume_up : Icons.volume_off),
            onPressed: () {
              setState(() => _autoSpeak = !_autoSpeak);
              if (_autoSpeak) {
                _play(
                  () => _audio.speakWord(item.word, audioUrl: item.audioUrl),
                );
              } else {
                _audio.stop();
              }
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isOneStepFromMastery) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: LingoColors.successDark.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: LingoColors.successDark.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: LingoColors.successDark,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Đúng 1 lần nữa là thành thạo từ này!',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: LingoColors.successDark,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            Expanded(
              child: RepaintBoundary(
                child: GestureDetector(
                  key: const ValueKey('flashcard_flip_surface'),
                  onTap: () => _setFlipped(!_flipped),
                  onHorizontalDragUpdate: _onHorizontalDragUpdate,
                  onHorizontalDragEnd: _onHorizontalDragEnd,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  transform: Matrix4.translationValues(_dragDx * 0.45, 0, 0)
                    ..rotateZ(_dragDx * 0.0008),
                  transformAlignment: Alignment.center,
                  child: AnimatedBuilder(
                    animation: _flipCurve,
                    builder: (context, child) {
                      // Smooth 3D Y-axis rotation (~350ms) into the revealed face.
                      final progress = _flipCurve.value;
                      final direction = _flipped ? 1.0 : -1.0;
                      final angle =
                          (1.0 - progress) * (math.pi / 2.2) * direction;
                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0012)
                          ..rotateY(angle),
                        child: child,
                      );
                    },
                    child: Card(
                      elevation: 3,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                        side: BorderSide(
                          color: isSwipeLeft
                              ? const Color(0xFFDC2626).withValues(alpha: 0.7)
                              : isSwipeRight
                                  ? LingoColors.successDark.withValues(alpha: 0.7)
                                  : colors.outlineVariant,
                          width: (isSwipeLeft || isSwipeRight) ? 2 : 1,
                        ),
                      ),
                      child: Stack(
                        children: [
                          if (isSwipeLeft || isSwipeRight)
                            Positioned(
                              top: 16,
                              left: isSwipeRight ? 16 : null,
                              right: isSwipeLeft ? 16 : null,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: (isSwipeRight
                                          ? LingoColors.successDark
                                          : const Color(0xFFDC2626))
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  isSwipeRight ? 'Thuộc rồi →' : '← Quên',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: isSwipeRight
                                        ? LingoColors.successDark
                                        : const Color(0xFFDC2626),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          Center(
                            child: !_flipped
                                ? _buildFrontFace(context, item, mutedColor)
                                : _buildBackFace(context, item, mutedColor),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Vuốt trái: Quên  •  Chạm: Lật thẻ  •  Vuốt phải: Thuộc rồi',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: mutedColor),
            ),
            const SizedBox(height: 12),
            if (_flipped)
              Row(
                children: [
                  Expanded(
                    child: _RatingButton(
                      label: 'Quên',
                      subtitle: 'Ôn lại ngay',
                      accentColor: const Color(0xFFDC2626),
                      onPressed: () => _review(FlashcardResult.forgot),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _RatingButton(
                      label: 'Hơi nhớ',
                      subtitle: _intervalHint(nextHard.intervalDays),
                      accentColor: LingoColors.streakAmber,
                      onPressed: () => _review(FlashcardResult.hard),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _RatingButton(
                      label: 'Thuộc rồi',
                      subtitle: _intervalHint(nextGood.intervalDays),
                      accentColor: LingoColors.successDark,
                      onPressed: () => _review(FlashcardResult.good),
                    ),
                  ),
                ],
              )
            else
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: () => _setFlipped(true),
                  child: const Text('Lật thẻ'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFrontFace(
    BuildContext context,
    VocabItem item,
    Color mutedColor,
  ) {
    final theme = Theme.of(context);
    if (widget.audioOnlyFront) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: LingoColors.indigoBright.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.headphones_rounded,
                size: 36,
                color: LingoColors.indigoBright,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Nghe và nhớ lại nghĩa',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => _play(
                    () => _audio.speakWord(item.word, audioUrl: item.audioUrl),
                  ),
                  icon: const Icon(Icons.volume_up),
                  label: const Text('Nghe lại'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => _play(
                    () => _audio.speakSlow(item.word, audioUrl: item.audioUrl),
                  ),
                  icon: const Icon(Icons.slow_motion_video),
                  label: const Text('Nghe chậm'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Chạm thẻ để hiện chữ & nghĩa',
              style: theme.textTheme.bodySmall?.copyWith(color: mutedColor),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            item.word,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            item.phoneticIpa,
            style: LingoTypography.ipaStyle(
              context,
              fontSize: 16,
              color: mutedColor,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                onPressed: () => _play(
                  () => _audio.speakWord(item.word, audioUrl: item.audioUrl),
                ),
                icon: const Icon(Icons.volume_up),
                label: const Text('Nghe từ'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                onPressed: () => _play(
                  () => _audio.speakSlow(item.word, audioUrl: item.audioUrl),
                ),
                icon: const Icon(Icons.slow_motion_video),
                label: const Text('Nghe chậm'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Chạm thẻ để xem nghĩa',
            style: theme.textTheme.bodySmall?.copyWith(color: mutedColor),
          ),
        ],
      ),
    );
  }

  Widget _buildBackFace(
    BuildContext context,
    VocabItem item,
    Color mutedColor,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.audioOnlyFront) ...[
            Text(
              item.word,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.phoneticIpa,
              style: LingoTypography.ipaStyle(
                context,
                fontSize: 15,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            item.meaningVi,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(item.exampleSentence, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            item.exampleTranslationVi,
            textAlign: TextAlign.center,
            style: TextStyle(color: mutedColor),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
            ),
            onPressed: () => _play(
              () => _audio.speakSentence(item.exampleSentence),
            ),
            icon: const Icon(Icons.record_voice_over),
            label: const Text('Nghe câu ví dụ'),
          ),
        ],
      ),
    );
  }
}

class _RatingButton extends StatelessWidget {
  final String label;
  final String subtitle;
  final Color accentColor;
  final VoidCallback onPressed;

  const _RatingButton({
    required this.label,
    required this.subtitle,
    required this.accentColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LingoPressable(
      onTap: onPressed,
      child: Semantics(
        button: true,
        label: '$label, $subtitle',
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
