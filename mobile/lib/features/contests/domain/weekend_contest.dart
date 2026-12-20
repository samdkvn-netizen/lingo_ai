/// Domain models & UTC+7 Weekend Contest window calculations.
///
/// Strictly open Saturday 00:00 .. Sunday 23:59:59 (UTC+7).
/// Monday .. Friday (UTC+7) are locked with an exact countdown.
class WeekendContestWindow {
  final bool isOpen;
  final String weekendId;
  final Duration timeUntilOpen;
  final Duration timeUntilClose;

  const WeekendContestWindow({
    required this.isOpen,
    required this.weekendId,
    required this.timeUntilOpen,
    required this.timeUntilClose,
  });

  /// Computes the weekend status in UTC+7 (`Asia/Ho_Chi_Minh`).
  static WeekendContestWindow compute({DateTime? nowUtc}) {
    final utc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final local = utc.add(const Duration(hours: 7));
    // DateTime.weekday: 1=Mon .. 5=Fri, 6=Sat, 7=Sun
    final wd = local.weekday;
    final dayOfYear =
        local.difference(DateTime.utc(local.year, 1, 1)).inDays + 1;
    final weekNum = ((dayOfYear - wd + 10) / 7).floor().clamp(1, 53);
    final weekendId = '${local.year}-W${weekNum.toString().padLeft(2, '0')}';

    if (wd == DateTime.saturday || wd == DateTime.sunday) {
      final daysToMonday = 8 - wd;
      final nextMonday = DateTime.utc(
        local.year,
        local.month,
        local.day + daysToMonday,
      );
      final remaining = nextMonday.difference(local);
      return WeekendContestWindow(
        isOpen: true,
        weekendId: weekendId,
        timeUntilOpen: Duration.zero,
        timeUntilClose: remaining.isNegative ? Duration.zero : remaining,
      );
    }

    final daysToSat = DateTime.saturday - wd;
    final nextSat = DateTime.utc(
      local.year,
      local.month,
      local.day + daysToSat,
    );
    final untilOpen = nextSat.difference(local);
    return WeekendContestWindow(
      isOpen: false,
      weekendId: weekendId,
      timeUntilOpen: untilOpen.isNegative ? Duration.zero : untilOpen,
      timeUntilClose: Duration.zero,
    );
  }

  static String formatCountdown(Duration d) {
    final totalSec = d.inSeconds < 0 ? 0 : d.inSeconds;
    final days = totalSec ~/ 86400;
    final hours = (totalSec % 86400) ~/ 3600;
    final mins = (totalSec % 3600) ~/ 60;
    final secs = totalSec % 60;
    if (days > 0) {
      return '$days ngày ${hours.toString().padLeft(2, '0')}g ${mins.toString().padLeft(2, '0')}p';
    }
    return '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}

class ContestRankEntry {
  final int rank;
  final String userId;
  final String displayName;
  final int score;
  final int totalQuestions;
  final double accuracyPct;
  final int durationMs;

  const ContestRankEntry({
    required this.rank,
    required this.userId,
    required this.displayName,
    required this.score,
    required this.totalQuestions,
    required this.accuracyPct,
    required this.durationMs,
  });

  factory ContestRankEntry.fromJson(Map<String, dynamic> json) =>
      ContestRankEntry(
        rank: (json['rank'] as num?)?.toInt() ?? 0,
        userId: json['user_id']?.toString() ?? '',
        displayName: json['display_name']?.toString() ?? 'Học viên',
        score: (json['score'] as num?)?.toInt() ?? 0,
        totalQuestions: (json['total_questions'] as num?)?.toInt() ?? 20,
        accuracyPct: (json['accuracy_pct'] as num?)?.toDouble() ?? 0,
        durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
      );
}
