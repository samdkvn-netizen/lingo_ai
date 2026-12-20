import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import 'avatar_2d_widget.dart';

/// Studio-lit 2D character stage for 1-way AI calls:
/// - Dynamic soft `RadialGradient` glow shifting by state (listening -> cyan,
///   speaking -> warm indigo/amber, idle -> subtle midnight glow).
/// - Pure Flutter breathing animation when idle (`scale 0.985 <-> 1.015`).
/// - Lightweight animated 5-bar waveform when listening or speaking.
/// - Respects `MediaQuery.disableAnimations` for 60fps & accessibility.
class StudioAvatarStage extends StatefulWidget {
  final LingoCharacter character;
  final AvatarEmotion emotion;
  final bool mouthOpen;
  final bool isListening;
  final bool isSpeaking;
  final double avatarSize;
  final double amplitude;

  const StudioAvatarStage({
    super.key,
    required this.character,
    required this.emotion,
    required this.mouthOpen,
    required this.isListening,
    required this.isSpeaking,
    this.avatarSize = 188,
    this.amplitude = 0.0,
  });

  @override
  State<StudioAvatarStage> createState() => _StudioAvatarStageState();
}

class _StudioAvatarStageState extends State<StudioAvatarStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _resolveGlowColor() {
    if (widget.isListening) return LingoColors.freezeIce;
    if (widget.isSpeaking) {
      return widget.character == LingoCharacter.rex
          ? LingoColors.streakAmber
          : const Color(0xFF818CF8);
    }
    return LingoColors.indigoBright;
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final glowColor = _resolveGlowColor();
    final activeAudio = widget.isListening || widget.isSpeaking;

    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final breathe = reduceMotion
                ? 1.0
                : (widget.isSpeaking
                    ? 1.0 + 0.012 * math.sin(_controller.value * math.pi * 4)
                    : 0.985 + 0.03 * _controller.value);
            return AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 360),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    glowColor.withValues(alpha: activeAudio ? 0.38 : 0.22),
                    glowColor.withValues(alpha: 0.06),
                    Colors.transparent,
                  ],
                  stops: const [0.3, 0.72, 1.0],
                ),
              ),
              child: Transform.scale(scale: breathe, child: child),
            );
          },
          child: Avatar2DWidget(
            character: widget.character,
            emotion: widget.emotion,
            mouthOpen: widget.mouthOpen,
            size: widget.avatarSize,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 24,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final phase = (_controller.value * math.pi * 2) + (i * 0.7);
                  final liveBoost = widget.isListening && widget.amplitude > 0.02
                      ? (widget.amplitude * 16.0 * (i == 2 ? 1.15 : (i == 1 || i == 3 ? 0.9 : 0.65)))
                      : 0.0;
                  final h = (!activeAudio || reduceMotion)
                      ? 5.0
                      : (7.0 +
                              liveBoost +
                              (liveBoost > 0 ? 4.0 : 13.0) *
                                  (0.5 + 0.5 * math.sin(phase)))
                          .clamp(5.0, 24.0);
                  return Container(
                    width: 4,
                    height: h,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: glowColor.withValues(alpha: activeAudio ? 0.95 : 0.35),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  );
                }),
              );
            },
          ),
        ),
      ],
      ),
    );
  }
}
