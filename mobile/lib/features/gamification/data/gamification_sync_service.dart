import '../../../data/remote/backend_api_client.dart';
import '../domain/gamification_config.dart';
import '../domain/streak_snapshot.dart';
import 'gamification_engine.dart';

class LeaderboardEntry {
  final int rank;
  final String userId;
  final String nickname;
  final String cefrGroup;
  final int xp;
  final int level;
  final bool isMe;

  const LeaderboardEntry({
    required this.rank,
    required this.userId,
    required this.nickname,
    required this.cefrGroup,
    required this.xp,
    required this.level,
    this.isMe = false,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json, {String? myUserId}) {
    final uid = (json['user_id'] as String? ?? '').trim();
    return LeaderboardEntry(
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      userId: uid,
      nickname: (json['nickname'] as String? ?? 'Người học LINGO').trim(),
      cefrGroup: (json['cefr_group'] as String? ?? 'A1').trim(),
      xp: (json['xp'] as num?)?.toInt() ?? (json['period_xp'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      isMe: myUserId != null && uid == myUserId,
    );
  }
}

class RemoteGamificationSyncResult {
  final int syncedCount;
  final int xpAwardedTotal;
  final int gemsAwardedTotal;
  final StreakSnapshot? streakInfo;
  final Map<String, dynamic>? serverProfile;

  const RemoteGamificationSyncResult({
    required this.syncedCount,
    required this.xpAwardedTotal,
    required this.gemsAwardedTotal,
    this.streakInfo,
    this.serverProfile,
  });
}

/// Bridges offline-first [GamificationEngine] SQLite queue with authoritative
/// FastAPI `/v1/gamification/*` endpoints (Stage C).
class GamificationSyncService {
  final GamificationEngine engine;
  final BackendApiClient apiClient;

  const GamificationSyncService({
    required this.engine,
    required this.apiClient,
  });

  /// Pushes unsynced offline learning events to `POST /v1/gamification/events/sync`
  /// and marks accepted/duplicate events as synced. Safe to call on app open or
  /// after any lesson; returns `null` when offline.
  Future<RemoteGamificationSyncResult?> flushOfflineQueue({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    if (!await apiClient.hasAuthenticatedSession()) return null;
    final pending = await engine.listPendingSyncEvents(userId: userId);
    if (pending.isEmpty) {
      try {
        final profile = await apiClient.getGamificationProfile();
        final rawStreak = profile['streak_info'];
        return RemoteGamificationSyncResult(
          syncedCount: 0,
          xpAwardedTotal: 0,
          gemsAwardedTotal: 0,
          streakInfo: rawStreak is Map<String, dynamic>
              ? StreakSnapshot.fromJson(rawStreak)
              : null,
          serverProfile: profile,
        );
      } catch (_) {
        return null;
      }
    }

    try {
      final resp = await apiClient.syncGamificationEvents(pending);
      final rawResults = resp['results'];
      final doneIds = <String>[];
      if (rawResults is List) {
        for (final entry in rawResults) {
          if (entry is Map<String, dynamic>) {
            final status = entry['status'] as String?;
            final eid = entry['event_id'] as String?;
            if (eid != null &&
                (status == 'accepted' || status == 'duplicate' || status == 'rejected')) {
              doneIds.add(eid);
            }
          }
        }
      }
      await engine.markSyncEventsCompleted(doneIds);
      final rawStreak = resp['streak_info'];
      return RemoteGamificationSyncResult(
        syncedCount: doneIds.length,
        xpAwardedTotal: (resp['xp_awarded_total'] as num?)?.toInt() ?? 0,
        gemsAwardedTotal: (resp['gems_awarded_total'] as num?)?.toInt() ?? 0,
        streakInfo: rawStreak is Map<String, dynamic>
            ? StreakSnapshot.fromJson(rawStreak)
            : null,
        serverProfile: resp['profile'] is Map<String, dynamic>
            ? resp['profile'] as Map<String, dynamic>
            : null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<LeaderboardEntry>> fetchLeaderboard({
    required bool weekly,
    String? cefrGroup,
    String? myUserId,
  }) async {
    final resp = weekly
        ? await apiClient.getWeeklyLeaderboard(cefrGroup: cefrGroup)
        : await apiClient.getDailyLeaderboard(cefrGroup: cefrGroup);
    final raw = resp['entries'] ?? resp['items'] ?? const [];
    final entries = <LeaderboardEntry>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          entries.add(LeaderboardEntry.fromJson(item, myUserId: myUserId));
        }
      }
    }
    return entries;
  }
}
