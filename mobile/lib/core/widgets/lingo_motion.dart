import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Centralized, toggleable HapticFeedback controller for LINGO AI.
/// Controlled by the learner's Profile setting (`hapticsEnabled`).
class LingoHaptics {
  LingoHaptics._();

  static bool enabled = true;

  static void selection() {
    if (!enabled) return;
    HapticFeedback.selectionClick();
  }

  static void light() {
    if (!enabled) return;
    HapticFeedback.lightImpact();
  }

  static void medium() {
    if (!enabled) return;
    HapticFeedback.mediumImpact();
  }
}

/// Reusable tactile pressable button/card wrapper with `scale 0.97` feedback
/// and optional light haptic. Automatically disables animation when system
/// `Reduce Motion` (`MediaQuery.disableAnimations`) is enabled.
class LingoPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool haptic;
  final double pressedScale;
  final BorderRadius? borderRadius;

  const LingoPressable({
    super.key,
    required this.child,
    this.onTap,
    this.haptic = true,
    this.pressedScale = 0.97,
    this.borderRadius,
  });

  @override
  State<LingoPressable> createState() => _LingoPressableState();
}

class _LingoPressableState extends State<LingoPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
      onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
      onTapCancel: widget.onTap == null ? null : () => _setPressed(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) LingoHaptics.light();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: (_pressed && !reduceMotion) ? widget.pressedScale : 1.0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Lightweight 60fps translucent pill (no heavy `BackdropFilter` blur in lists)
/// designed for Hero cards on mid-range Android devices like Redmi 13C.
class LingoGlassPill extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? borderColor;

  const LingoGlassPill({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    this.backgroundColor,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: borderColor ?? Colors.white.withValues(alpha: 0.24),
          width: 1,
        ),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return LingoPressable(onTap: onTap, child: box);
  }
}

/// Smoothly animated linear progress bar for XP / Daily Goal / Topic mastery.
class LingoAnimatedProgressBar extends StatelessWidget {
  final double progress;
  final Color fillColor;
  final Color trackColor;
  final double height;

  const LingoAnimatedProgressBar({
    super.key,
    required this.progress,
    required this.fillColor,
    required this.trackColor,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: trackColor,
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: clamped),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => FractionallySizedBox(
            widthFactor: value,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: BorderRadius.circular(height),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Animated Streak flame badge that pulses gently when today's >=10 XP goal is hit.
class LingoStreakFlameBadge extends StatelessWidget {
  final int streakDays;
  final bool completedToday;
  final bool compact;

  const LingoStreakFlameBadge({
    super.key,
    required this.streakDays,
    required this.completedToday,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final flameColor = completedToday
        ? LingoColors.streakAmber
        : Colors.white.withValues(alpha: 0.55);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.92, end: completedToday ? 1.0 : 0.96),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 350),
      curve: Curves.elasticOut,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            color: flameColor,
            size: compact ? 18 : 20,
          ),
          const SizedBox(width: 4),
          Text(
            '$streakDays ngày',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 13 : 14,
            ),
          ),
        ],
      ),
    );
  }
}

/// Rich deep-toned gradient definitions for Profile Themes (used on both Home
/// Hero card and Profile header — WCAG AAA crisp white text in Light & Dark).
class LingoProfileThemeStyle {
  final String itemId;
  final String nameVi;
  final List<Color> gradientColors;
  final Color glowColor;

  const LingoProfileThemeStyle({
    required this.itemId,
    required this.nameVi,
    required this.gradientColors,
    required this.glowColor,
  });

  LinearGradient get gradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradientColors,
      );

  static const LingoProfileThemeStyle midnightIndigo = LingoProfileThemeStyle(
    itemId: 'theme_midnight_indigo',
    nameVi: 'Midnight Indigo',
    gradientColors: [Color(0xFF1E1B4B), Color(0xFF312E81), Color(0xFF4338CA)],
    glowColor: Color(0xFF818CF8),
  );

  static const LingoProfileThemeStyle warmEspresso = LingoProfileThemeStyle(
    itemId: 'theme_warm_espresso',
    nameVi: 'Warm Espresso',
    gradientColors: [Color(0xFF2C1B18), Color(0xFF4A2E25), Color(0xFF7C4A33)],
    glowColor: Color(0xFFF59E0B),
  );

  static const LingoProfileThemeStyle nordicSage = LingoProfileThemeStyle(
    itemId: 'theme_nordic_sage',
    nameVi: 'Nordic Sage',
    gradientColors: [Color(0xFF102A26), Color(0xFF1B433C), Color(0xFF2D6A5E)],
    glowColor: Color(0xFF34D399),
  );

  static const LingoProfileThemeStyle royalPlum = LingoProfileThemeStyle(
    itemId: 'theme_royal_plum',
    nameVi: 'Royal Plum',
    gradientColors: [Color(0xFF2B133A), Color(0xFF4C1D6E), Color(0xFF6D28D9)],
    glowColor: Color(0xFFC084FC),
  );

  static LingoProfileThemeStyle resolve(String? itemId) {
    return switch (itemId) {
      'theme_warm_espresso' || 'theme_warm_sunset' => warmEspresso,
      'theme_nordic_sage' || 'theme_emerald_mist' => nordicSage,
      'theme_royal_plum' => royalPlum,
      _ => midnightIndigo,
    };
  }
}

/// Visual ring styling for equipped Avatar Frames around Milo/Rex.
class LingoAvatarFrameStyle {
  final Color borderColor;
  final Color glowColor;
  final double borderWidth;

  const LingoAvatarFrameStyle({
    required this.borderColor,
    required this.glowColor,
    this.borderWidth = 3.0,
  });

  static LingoAvatarFrameStyle? resolve(String? itemId) {
    return switch (itemId) {
      'frame_emerald_ring' => const LingoAvatarFrameStyle(
          borderColor: Color(0xFF10B981),
          glowColor: Color(0xFF34D399),
        ),
      'frame_amber_glow' => const LingoAvatarFrameStyle(
          borderColor: Color(0xFFF59E0B),
          glowColor: Color(0xFFFBBF24),
        ),
      'frame_royal_gold' => const LingoAvatarFrameStyle(
          borderColor: Color(0xFFEAB308),
          glowColor: Color(0xFFFDE047),
          borderWidth: 3.5,
        ),
      'frame_aurora_teal' => const LingoAvatarFrameStyle(
          borderColor: Color(0xFF38BDF8),
          glowColor: Color(0xFF2DD4BF),
          borderWidth: 3.5,
        ),
      _ => null,
    };
  }
}
