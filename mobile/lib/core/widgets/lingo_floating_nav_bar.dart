import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'lingo_motion.dart';

/// "Liquid Dewdrop Dock" ("Giọt nước trên lá khoai môn") floating navigation
/// bar for LINGO AI's 5-tab HomeShell.
///
/// Design & performance highlights (60fps on Redmi 13C):
/// - Single fixed `ClipRRect + BackdropFilter` glass pill (`borderRadius: 34`),
///   automatically reducing blur when `MediaQuery.disableAnimations` is enabled.
/// - Porcelain Light & Midnight Dark vertical liquid gradients + specular
///   curved top highlight + 2-layer floating drop shadow.
/// - Elastic sliding sub-dewdrop indicator (`Curves.easeOutBack`, 320ms) that
///   smoothly hides/morphs when the raised Center Dewdrop Orb (index 2: Gọi AI)
///   is selected.
/// - Raised Center Dewdrop Orb (`+12px`) with Deep Indigo radial gradient,
///   curved top-left water glint, emerald AI-ready dot (`#10B981`), and subtle
///   1.06 scale + glow when selected.
class LingoFloatingNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool aiReady;

  const LingoFloatingNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.aiReady = true,
  });

  static const double dockHeight = 68;
  static const double orbSize = 58;
  static const double orbLift = 12;

  static const _tabs = [
    _DockTabSpec(
      index: 0,
      label: 'Trang chủ',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    _DockTabSpec(
      index: 1,
      label: 'Học tập',
      icon: Icons.school_outlined,
      activeIcon: Icons.school_rounded,
    ),
    _DockTabSpec(
      index: 2,
      label: 'Gọi AI',
      icon: Icons.mic_none_rounded,
      activeIcon: Icons.mic_rounded,
    ),
    _DockTabSpec(
      index: 3,
      label: 'Tiến độ',
      icon: Icons.insights_outlined,
      activeIcon: Icons.insights_rounded,
    ),
    _DockTabSpec(
      index: 4,
      label: 'Hồ sơ',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  double _alignmentXFor(int index) {
    // 5 equal slots across [-1.0 .. 1.0] -> centers at -1, -0.5, 0, 0.5, 1.
    return -1.0 + (index.clamp(0, 4) * 0.5);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    // Keep blur sigma <= 10 for smooth 60fps on Redmi 13C.
    final blurSigma = reduceMotion ? 4.0 : 9.0;
    final isCenterSelected = selectedIndex == 2;

    final fillGradient = isDark
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFF162038).withValues(alpha: 0.74),
              const Color(0xFF0F172A).withValues(alpha: 0.58),
            ],
          )
        : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0.72),
              Colors.white.withValues(alpha: 0.52),
            ],
          );

    final shadows = isDark
        ? [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.48),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ]
        : [
            BoxShadow(
              color: const Color(0xFF1E1B4B).withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: const Color(0xFF1E1B4B).withValues(alpha: 0.06),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ];

    return RepaintBoundary(
      child: SafeArea(
        top: false,
        child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 11),
        child: SizedBox(
          height: dockHeight + orbLift,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // ── Main Floating Liquid Glass Pill ──────────────────────────
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: dockHeight,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(34),
                    boxShadow: shadows,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(34),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: blurSigma,
                        sigmaY: blurSigma,
                      ),
                      child: CustomPaint(
                        foregroundPainter: _DewdropGlassBorderPainter(
                          isDark: isDark,
                          radius: 34,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: fillGradient,
                            borderRadius: BorderRadius.circular(34),
                          ),
                          child: Stack(
                            children: [
                              // Curved specular water-surface highlight along top edge
                              Positioned(
                                top: 2.5,
                                left: 26,
                                right: 26,
                                height: 10,
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.white.withValues(
                                            alpha: isDark ? 0.22 : 0.70,
                                          ),
                                          Colors.white.withValues(alpha: 0.0),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Elastic sliding sub-dewdrop indicator (fades into Center Orb on index 2)
                              Positioned.fill(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 6,
                                  ),
                                  child: AnimatedOpacity(
                                    opacity: isCenterSelected ? 0.0 : 1.0,
                                    duration: reduceMotion
                                        ? Duration.zero
                                        : const Duration(milliseconds: 200),
                                    child: AnimatedAlign(
                                      alignment: Alignment(
                                        _alignmentXFor(selectedIndex),
                                        0,
                                      ),
                                      duration: reduceMotion
                                          ? Duration.zero
                                          : const Duration(milliseconds: 320),
                                      curve: Curves.easeOutBack,
                                      child: FractionallySizedBox(
                                        widthFactor: 0.2,
                                        heightFactor: 1.0,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(26),
                                            color: isDark
                                                ? Colors.white
                                                    .withValues(alpha: 0.12)
                                                : LingoColors.indigoBright
                                                    .withValues(alpha: 0.11),
                                            border: Border.all(
                                              color: isDark
                                                  ? Colors.white
                                                      .withValues(alpha: 0.22)
                                                  : Colors.white
                                                      .withValues(alpha: 0.85),
                                              width: 1,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // 5-slot interactive row (center slot reserved for raised Orb)
                              Row(
                                children: [
                                  for (final tab in _tabs)
                                    Expanded(
                                      child: tab.index == 2
                                          ? const SizedBox.expand()
                                          : _DewdropTabButton(
                                              spec: tab,
                                              selected:
                                                  selectedIndex == tab.index,
                                              isDark: isDark,
                                              onTap: () {
                                                LingoHaptics.selection();
                                                onSelected(tab.index);
                                              },
                                            ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // ── Raised Center Dewdrop Orb (index 2: Gọi AI) ──────────────
              Positioned(
                bottom: (dockHeight - orbSize) / 2 + orbLift,
                child: Semantics(
                  label: 'Gọi AI',
                  button: true,
                  selected: isCenterSelected,
                  child: GestureDetector(
                    key: const ValueKey('dock_center_ai_orb'),
                    onTap: () {
                      LingoHaptics.medium();
                      onSelected(2);
                    },
                    child: AnimatedScale(
                      scale: (isCenterSelected && !reduceMotion) ? 1.06 : 1.0,
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      curve: Curves.easeOutBack,
                      child: AnimatedContainer(
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 240),
                        width: orbSize,
                        height: orbSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const RadialGradient(
                            center: Alignment(-0.32, -0.36),
                            radius: 0.92,
                            colors: [
                              Color(0xFF6366F1),
                              Color(0xFF4F46E5),
                              Color(0xFF1E1B4B),
                            ],
                            stops: [0.0, 0.45, 1.0],
                          ),
                          border: Border.all(
                            color: isCenterSelected
                                ? LingoColors.successDark.withValues(alpha: 0.85)
                                : Colors.white.withValues(alpha: 0.48),
                            width: isCenterSelected ? 2.0 : 1.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isCenterSelected
                                      ? LingoColors.successDark
                                      : const Color(0xFF4F46E5))
                                  .withValues(
                                alpha: isCenterSelected ? 0.46 : 0.34,
                              ),
                              blurRadius: isCenterSelected ? 22 : 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            // Curved top-left specular water-drop glint
                            Positioned(
                              top: 7,
                              left: 11,
                              child: Transform.rotate(
                                angle: -0.55,
                                child: Container(
                                  width: 15,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: Colors.white.withValues(alpha: 0.48),
                                  ),
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.mic_rounded,
                              color: Colors.white,
                              size: 27,
                            ),
                            // Emerald AI-ready status dot at top-right
                            if (aiReady)
                              Positioned(
                                top: 4,
                                right: 4,
                                child: Container(
                                  width: 11,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: LingoColors.successDark,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.8,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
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

class _DockTabSpec {
  final int index;
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const _DockTabSpec({
    required this.index,
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

class _DewdropTabButton extends StatelessWidget {
  final _DockTabSpec spec;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _DewdropTabButton({
    required this.spec,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor =
        isDark ? const Color(0xFFA5B4FC) : LingoColors.indigoBright;
    final inactiveColor = isDark
        ? Colors.white.withValues(alpha: 0.62)
        : const Color(0xFF475569);
    final color = selected ? activeColor : inactiveColor;

    return Semantics(
      label: spec.label,
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: SizedBox(
          height: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? spec.activeIcon : spec.icon,
                color: color,
                size: 22,
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    spec.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: color,
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints a crisp 1.2px vertical-gradient glass rim around the capsule
/// (bright specular top rim fading softly toward the bottom edge).
class _DewdropGlassBorderPainter extends CustomPainter {
  final bool isDark;
  final double radius;

  const _DewdropGlassBorderPainter({
    required this.isDark,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.6),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.28),
                Colors.white.withValues(alpha: 0.06),
              ]
            : [
                Colors.white.withValues(alpha: 0.85),
                Colors.white.withValues(alpha: 0.25),
              ],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _DewdropGlassBorderPainter oldDelegate) =>
      oldDelegate.isDark != isDark || oldDelegate.radius != radius;
}
