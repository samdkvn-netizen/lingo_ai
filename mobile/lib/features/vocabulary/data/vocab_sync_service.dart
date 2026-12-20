import '../../../core/app_config.dart';
import '../../../data/remote/backend_api_client.dart';
import '../domain/vocab_srs.dart';
import 'vocab_repository.dart';

class VocabSyncResult {
  final int previousVersion;
  final int latestVersion;
  final int updatedCount;

  const VocabSyncResult({
    required this.previousVersion,
    required this.latestVersion,
    required this.updatedCount,
  });

  bool get hadUpdates => updatedCount > 0 || latestVersion > previousVersion;
}

/// Synchronizes vocabulary updates from `/v1/vocab/sync` into local SQLite
/// whenever `content_version` increments on Supabase, without overwriting any
/// local SRS progress.
class VocabSyncService {
  final VocabRepository repository;
  final BackendApiClient apiClient;

  const VocabSyncService({
    required this.repository,
    required this.apiClient,
  });

  /// Fetches and applies any newer vocabulary rows. Safe to call on app start;
  /// returns `null` when offline or on transient network errors so offline
  /// study is never interrupted.
  Future<VocabSyncResult?> syncIfAvailable({bool? onlyVerified}) async {
    if (!await apiClient.hasAuthenticatedSession()) return null;
    final currentVersion = await repository.getCurrentContentVersion();
    try {
      final payload = await apiClient.fetchVocabSync(
        sinceVersion: currentVersion,
        onlyVerified: onlyVerified ?? AppConfig.onlyVerifiedVocab,
      );
      final latestVersion =
          (payload['latest_content_version'] as num?)?.toInt() ?? currentVersion;
      final rawWords = payload['words'];
      final updates = <VocabItem>[];
      if (rawWords is List) {
        for (final entry in rawWords) {
          if (entry is Map<String, dynamic>) {
            updates.add(VocabItem.fromJson(entry));
          }
        }
      }
      final applied = await repository.applyRemoteVocabSync(
        latestVersion: latestVersion,
        updates: updates,
      );
      return VocabSyncResult(
        previousVersion: currentVersion,
        latestVersion: latestVersion > currentVersion ? latestVersion : currentVersion,
        updatedCount: applied,
      );
    } catch (_) {
      return null;
    }
  }
}
