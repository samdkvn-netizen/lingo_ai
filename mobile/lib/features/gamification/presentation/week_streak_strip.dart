import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../domain/streak_snapshot.dart';

/// Fixed Mon..Sun (T2..CN, UTC+7) 7-day Streak calendar strip used on Home &
/// Progress screens.
class WeekStreakStrip extends StatelessWidget {
  final StreakSnapshot snapshot;
  final bool showHeader;

  const WeekStreakStrip({
    super.key,
    required this.snapshot,
    this.showHeader = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showHeader) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        color: snapshot.completedToday
                            ? LingoColors.streakAmber
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Chuỗi ${snapshot.currentStreak} ngày',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: LingoColors.freezeIce.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.ac_unit_rounded,
                          size: 14,
                          color: LingoColors.freezeIce,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${snapshot.streakFreezeCount}/${StreakSnapshot.maxFreezeStack}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: LingoColors.freezeIce,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                snapshot.completedToday
                    ? 'Hôm nay đã đạt ${snapshot.todayXp} XP — Chuỗi đã được giữ vững!'
                    : 'Còn thiếu ${snapshot.remainingXpForToday} XP để giữ chuỗi hôm nay (${snapshot.todayXp}/${StreakSnapshot.dailyMinXp} XP)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: snapshot.completedToday
                      ? LingoColors.successDark
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final day in snapshot.weekDays) _DayDot(entry: day),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  final WeekDayEntry entry;
  const _DayDot({required this.entry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (bg, icon, iconColor) = switch (entry.status) {
      WeekDayStatus.completed => (
          LingoColors.streakAmber.withValues(alpha: 0.18),
          Icons.local_fire_department_rounded,
          LingoColors.streakAmber,
        ),
      WeekDayStatus.frozen => (
          LingoColors.freezeIce.withValues(alpha: 0.18),
          Icons.ac_unit_rounded,
          LingoColors.freezeIce,
        ),
      WeekDayStatus.pending => (
          theme.colorScheme.primaryContainer,
          Icons.radio_button_unchecked_rounded,
          theme.colorScheme.primary,
        ),
      WeekDayStatus.missed => (
          theme.colorScheme.surfaceContainerHigh,
          Icons.remove_rounded,
          theme.colorScheme.onSurfaceVariant,
        ),
      WeekDayStatus.future => (
          theme.colorScheme.surfaceContainerLow,
          Icons.circle_outlined,
          theme.colorScheme.outline,
        ),
    };

    return Semantics(
      label: '${entry.labelVi}: ${entry.status.name}',
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: entry.status == WeekDayStatus.pending
                  ? Border.all(color: theme.colorScheme.primary, width: 1.5)
                  : null,
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(height: 6),
          Text(
            entry.labelVi,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              fontWeight: entry.status == WeekDayStatus.pending
                  ? FontWeight.w800
                  : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
