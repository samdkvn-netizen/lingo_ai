/// Canonical UTC+7 Streak & 7-Day Mon–Sun Calendar model for Mobile UI.
/// Mirrors `backend/app/services/gamification_service.py::_compute_streak_state`.
enum WeekDayStatus {
  completed,
  frozen,
  missed,
  pending,
  future;

  static WeekDayStatus fromCode(String? raw) {
    return switch (raw) {
      'completed' => WeekDayStatus.completed,
      'frozen' => WeekDayStatus.frozen,
      'missed' => WeekDayStatus.missed,
      'pending' => WeekDayStatus.pending,
      _ => WeekDayStatus.future,
    };
  }
}

class WeekDayEntry {
  final String dateIso;
  final String labelVi;
  final WeekDayStatus status;
  final int xpEarned;

  const WeekDayEntry({
    required this.dateIso,
    required this.labelVi,
    required this.status,
    required this.xpEarned,
  });

  factory WeekDayEntry.fromJson(Map<String, dynamic> json) => WeekDayEntry(
        dateIso: (json['date'] as String? ?? '').trim(),
        labelVi: (json['label_vi'] as String? ?? '').trim(),
        status: WeekDayStatus.fromCode(json['status'] as String?),
        xpEarned: (json['xp_earned'] as num?)?.toInt() ?? 0,
      );
}

class StreakSnapshot {
  static const int dailyMinXp = 10;
  static const int maxFreezeStack = 2;

  final int currentStreak;
  final int longestStreak;
  final int streakFreezeCount;
  final int freezesAutoUsed;
  final int todayXp;
  final List<WeekDayEntry> weekDays;

  const StreakSnapshot({
    required this.currentStreak,
    required this.longestStreak,
    required this.streakFreezeCount,
    this.freezesAutoUsed = 0,
    required this.todayXp,
    required this.weekDays,
  });

  bool get completedToday => todayXp >= dailyMinXp;
  int get remainingXpForToday =>
      completedToday ? 0 : (dailyMinXp - todayXp).clamp(0, dailyMinXp);

  factory StreakSnapshot.fromJson(Map<String, dynamic> json) {
    final rawDays = json['week_days'];
    final days = <WeekDayEntry>[];
    if (rawDays is List) {
      for (final d in rawDays) {
        if (d is Map<String, dynamic>) {
          days.add(WeekDayEntry.fromJson(d));
        }
      }
    }
    return StreakSnapshot(
      currentStreak: (json['current_streak'] as num?)?.toInt() ?? 0,
      longestStreak: (json['longest_streak'] as num?)?.toInt() ?? 0,
      streakFreezeCount: (json['streak_freeze_count'] as num?)?.toInt() ?? 0,
      freezesAutoUsed: (json['freezes_auto_used'] as num?)?.toInt() ?? 0,
      todayXp: (json['today_xp'] as num?)?.toInt() ?? 0,
      weekDays: days,
    );
  }

  /// Computes a local offline UTC+7 streak snapshot directly from local XP-by-day
  /// map and frozen dates so Home / Learn / Progress always show real numbers
  /// even with zero internet connectivity.
  factory StreakSnapshot.computeLocal({
    required Map<String, int> xpByDayIso,
    Set<String> frozenDatesIso = const {},
    int streakFreezeCount = 0,
    DateTime? nowUtc,
  }) {
    final vnNow = (nowUtc ?? DateTime.now().toUtc()).add(const Duration(hours: 7));
    final today = DateTime.utc(vnNow.year, vnNow.month, vnNow.day);

    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final completedSet = <String>{
      for (final e in xpByDayIso.entries)
        if (e.value >= dailyMinXp) e.key,
    };

    // Walk backwards from today (or yesterday if today not yet completed).
    var cursor = completedSet.contains(fmt(today))
        ? today
        : today.subtract(const Duration(days: 1));
    var current = 0;
    while (true) {
      final key = fmt(cursor);
      if (completedSet.contains(key)) {
        current++;
        cursor = cursor.subtract(const Duration(days: 1));
      } else if (frozenDatesIso.contains(key)) {
        cursor = cursor.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }

    // Build fixed Mon..Sun (T2..CN) week strip.
    final monday = today.subtract(Duration(days: today.weekday - 1));
    const labels = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
    final weekDays = <WeekDayEntry>[];
    for (var i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      final key = fmt(d);
      final xp = xpByDayIso[key] ?? 0;
      WeekDayStatus status;
      if (completedSet.contains(key)) {
        status = WeekDayStatus.completed;
      } else if (frozenDatesIso.contains(key)) {
        status = WeekDayStatus.frozen;
      } else if (d == today) {
        status = WeekDayStatus.pending;
      } else if (d.isBefore(today)) {
        status = WeekDayStatus.missed;
      } else {
        status = WeekDayStatus.future;
      }
      weekDays.add(
        WeekDayEntry(
          dateIso: key,
          labelVi: labels[i],
          status: status,
          xpEarned: xp,
        ),
      );
    }

    return StreakSnapshot(
      currentStreak: current,
      longestStreak: current,
      streakFreezeCount: streakFreezeCount.clamp(0, maxFreezeStack),
      todayXp: xpByDayIso[fmt(today)] ?? 0,
      weekDays: weekDays,
    );
  }
}
