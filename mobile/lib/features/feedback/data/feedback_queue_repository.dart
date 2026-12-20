import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../data/remote/backend_api_client.dart';

class QueuedFeedbackItem {
  final int? id;
  final String category;
  final String message;
  final String screenName;
  final String appVersion;
  final String themeMode;
  final DateTime createdAt;

  const QueuedFeedbackItem({
    this.id,
    required this.category,
    required this.message,
    required this.screenName,
    required this.appVersion,
    required this.themeMode,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'category': category,
        'message': message,
        'screen_name': screenName,
        'app_version': appVersion,
        'theme_mode': themeMode,
        'created_at': createdAt.toIso8601String(),
      };

  factory QueuedFeedbackItem.fromMap(Map<String, dynamic> m) =>
      QueuedFeedbackItem(
        id: m['id'] as int?,
        category: m['category'] as String? ?? 'bug',
        message: m['message'] as String? ?? '',
        screenName: m['screen_name'] as String? ?? 'unknown',
        appVersion: m['app_version'] as String? ?? '0.1.0',
        themeMode: m['theme_mode'] as String? ?? 'system',
        createdAt: DateTime.tryParse(m['created_at'] as String? ?? '') ??
            DateTime.now(),
      );
}

/// Offline-first SQLite queue for Mini Boss feedback (`app_feedback_queue`).
/// Automatically flushes to `POST /v1/feedback` when network & backend are ready.
class FeedbackQueueRepository {
  static const String _dbName = 'lingo_ai_feedback.db';
  final Future<Database> Function()? _opener;
  Database? _db;

  FeedbackQueueRepository({Future<Database> Function()? opener})
      : _opener = opener;

  Future<Database> _database() async {
    if (_db != null && _db!.isOpen) return _db!;
    final opener = _opener;
    if (opener != null) {
      _db = await opener();
      return _db!;
    }
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, _dbName),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS app_feedback_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            category TEXT NOT NULL,
            message TEXT NOT NULL,
            screen_name TEXT NOT NULL,
            app_version TEXT NOT NULL,
            theme_mode TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  Future<void> enqueue(QueuedFeedbackItem item) async {
    final db = await _database();
    await db.insert('app_feedback_queue', item.toMap());
  }

  Future<int> flushPending(BackendApiClient apiClient) async {
    if (!await apiClient.hasAuthenticatedSession()) return 0;
    final db = await _database();
    final rows = await db.query('app_feedback_queue', orderBy: 'id ASC');
    var sent = 0;
    for (final row in rows) {
      final item = QueuedFeedbackItem.fromMap(row);
      try {
        await apiClient.submitFeedback(
          category: item.category,
          message: item.message,
          screenName: item.screenName,
          appVersion: item.appVersion,
          themeMode: item.themeMode,
        );
        if (item.id != null) {
          await db.delete(
            'app_feedback_queue',
            where: 'id = ?',
            whereArgs: [item.id],
          );
        }
        sent++;
      } catch (_) {
        // Stop flushing on first network error; retry on next app open.
        break;
      }
    }
    return sent;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
