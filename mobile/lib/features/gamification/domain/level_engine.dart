/// Computed level snapshot derived purely from total XP.
class LevelInfo {
  final int level;
  final String title;
  final int totalXp;

  /// Surplus XP carried into the current level (always preserved on level-up).
  final int xpIntoCurrentLevel;

  /// XP required to advance from [level] to `level + 1` (`0` at max Level 50).
  final int xpRequiredForNextLevel;

  const LevelInfo({
    required this.level,
    required this.title,
    required this.totalXp,
    required this.xpIntoCurrentLevel,
    required this.xpRequiredForNextLevel,
  });

  bool get isMaxLevel => level >= LevelEngine.maxLevel;

  double get progress {
    if (isMaxLevel || xpRequiredForNextLevel <= 0) return 1.0;
    return (xpIntoCurrentLevel / xpRequiredForNextLevel).clamp(0.0, 1.0);
  }
}

/// Deterministic Level Engine (Level 1–50).
///
/// Formula for XP required to advance from `level` to `level + 1`:
/// `100 + 50 * (level - 1)`.
class LevelEngine {
  const LevelEngine._();

  static const int minLevel = 1;
  static const int maxLevel = 50;

  /// XP required to move from [level] to `level + 1`.
  /// Returns `0` when [level] is already at [maxLevel] (50).
  static int xpRequiredForNextLevel(int level) {
    if (level < minLevel) return 100;
    if (level >= maxLevel) return 0;
    return 100 + 50 * (level - 1);
  }

  /// Standardized learner title for [level] (1–50).
  static String titleForLevel(int level) {
    final clamped = level.clamp(minLevel, maxLevel);
    if (clamped <= 5) return 'Beginner';
    if (clamped <= 10) return 'Explorer';
    if (clamped <= 20) return 'Learner';
    if (clamped <= 30) return 'Achiever';
    if (clamped <= 40) return 'Advanced Learner';
    return 'Language Master';
  }

  /// Computes [LevelInfo] from [totalXp], preserving surplus XP across
  /// level-ups and capping cleanly at Level 50.
  static LevelInfo fromTotalXp(int totalXp) {
    final safeXp = totalXp < 0 ? 0 : totalXp;
    var level = minLevel;
    var remaining = safeXp;

    while (level < maxLevel) {
      final needed = xpRequiredForNextLevel(level);
      if (remaining < needed) break;
      remaining -= needed;
      level++;
    }

    return LevelInfo(
      level: level,
      title: titleForLevel(level),
      totalXp: safeXp,
      xpIntoCurrentLevel: level >= maxLevel ? remaining : remaining,
      xpRequiredForNextLevel: xpRequiredForNextLevel(level),
    );
  }
}
