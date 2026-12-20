import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/app_config.dart';
import '../domain/vocab_srs.dart';

/// Local repository contract for offline-first vocabulary & SRS progress.
abstract class VocabRepository {
  /// Ensures the bundled vocabulary pack is seeded into local storage once per
  /// `content_version` without duplicating rows or overwriting SRS progress.
  Future<void> ensureSeeded();

  /// Returns all available vocabulary items (respecting [onlyVerified] or
  /// [AppConfig.onlyVerifiedVocab] by default).
  Future<List<VocabItem>> loadPack({bool? onlyVerified});

  /// Filters vocabulary items by optional [topic], [dayIndex], and [query].
  Future<List<VocabItem>> filterVocab({
    String? topic,
    int? dayIndex,
    String? query,
    bool? onlyVerified,
  });

  /// Distinct topics present in the visible vocabulary set.
  Future<List<String>> listTopics({bool? onlyVerified});

  /// Distinct sorted day indices present in the visible vocabulary set.
  Future<List<int>> listDays({bool? onlyVerified});

  /// Returns current SRS state for [vocabId] (defaults to `VocabStatus.new_`).
  Future<SrsState> stateFor(String vocabId);

  /// Persists updated SRS state for a single word.
  Future<void> saveState(SrsState state);

  /// Returns words currently due for SRS review.
  Future<List<VocabItem>> dueForReview({DateTime? now, bool? onlyVerified});

  /// User's chosen daily pace (`5`, `10`, `15`, or `20` words/day).
  Future<int> getDailyWordGoal();

  /// Persists daily pace (`5`, `10`, `15`, or `20` words/day).
  Future<void> setDailyWordGoal(int goal);

  /// Returns up to [limit] recently studied words (falling back to Day 1 words
  /// if the learner has not reviewed any word yet) for AI Learning Mode weaving.
  Future<List<VocabItem>> recentlyLearnedWords({int limit = 5});

  /// Persists an AI-suggested word explicitly confirmed by the user via `[SAVE]`
  /// into local vocabulary storage + SRS `learning` queue (NEVER `mastered`).
  Future<void> saveSuggestedWord(VocabItem item, {DateTime? now});

  /// Returns the highest vocabulary `content_version` currently stored locally.
  Future<int> getCurrentContentVersion();

  /// Hot-updates vocabulary items from remote Supabase sync when
  /// [latestVersion] is newer than local, strictly preserving all local SRS
  /// progress in `vocab_progress`. Returns number of upserted words.
  Future<int> applyRemoteVocabSync({
    required int latestVersion,
    required List<VocabItem> updates,
  });
}

/// Offline-first SQLite repository backed by `sqflite`.
///
/// - Seeds once per `content_version` from [assetPath] via [AssetBundle].
/// - Preserves `vocab_progress` across app restarts and pack upgrades.
/// - Enforces `UNIQUE(language_code, word, part_of_speech)` at the DB level.
class SqliteVocabRepository implements VocabRepository {
  static const String _dbName = 'lingo_ai_vocab.db';
  static const String _metaContentVersion = 'content_version';
  static const String _metaDailyGoal = 'daily_word_goal';

  final String assetPath;
  final AssetBundle assetBundle;
  final bool defaultOnlyVerified;
  final Future<Database> Function()? _databaseOpener;

  Database? _db;
  Future<void>? _seedFuture;

  SqliteVocabRepository({
    this.assetPath = AppConfig.vocabAssetPath,
    AssetBundle? assetBundle,
    this.defaultOnlyVerified = AppConfig.onlyVerifiedVocab,
    Future<Database> Function()? databaseOpener,
  })  : assetBundle = assetBundle ?? rootBundle,
        _databaseOpener = databaseOpener;

  Future<Database> _database() async {
    if (_db != null && _db!.isOpen) return _db!;
    final opener = _databaseOpener;
    if (opener != null) {
      _db = await opener();
      return _db!;
    }
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, _dbName);
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) => _createSchema(db),
    );
    return _db!;
  }

  static Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vocab_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vocab_items (
        id TEXT PRIMARY KEY,
        language_code TEXT NOT NULL DEFAULT 'en',
        cefr_level TEXT NOT NULL DEFAULT 'A1',
        topic TEXT NOT NULL,
        day_index INTEGER NOT NULL DEFAULT 1,
        word TEXT NOT NULL,
        phonetic_ipa TEXT NOT NULL,
        part_of_speech TEXT NOT NULL,
        meaning_vi TEXT NOT NULL,
        example_sentence TEXT NOT NULL,
        example_translation_vi TEXT NOT NULL,
        audio_url TEXT NOT NULL DEFAULT '',
        content_version INTEGER NOT NULL DEFAULT 1,
        is_verified INTEGER NOT NULL DEFAULT 0,
        UNIQUE(language_code, word, part_of_speech)
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_vocab_items_topic_day
      ON vocab_items (topic, day_index)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_vocab_items_verified_day
      ON vocab_items (is_verified, day_index)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vocab_progress (
        vocab_id TEXT PRIMARY KEY,
        status TEXT NOT NULL DEFAULT 'new_',
        ease_factor REAL NOT NULL DEFAULT 2.5,
        interval_days INTEGER NOT NULL DEFAULT 0,
        repetitions INTEGER NOT NULL DEFAULT 0,
        next_review_at TEXT NOT NULL
      )
    ''');
  }

  Future<String?> _readMeta(DatabaseExecutor db, String key) async {
    final rows = await db.query(
      'vocab_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  @override
  Future<void> ensureSeeded() {
    return _seedFuture ??= _runSeed();
  }

  Future<void> _runSeed() async {
    final db = await _database();
    final raw = await assetBundle.loadString(assetPath);
    final pack = VocabPack.fromJson(jsonDecode(raw) as Map<String, dynamic>);

    final storedVersionStr = await _readMeta(db, _metaContentVersion);
    final storedVersion = int.tryParse(storedVersionStr ?? '');
    final countResult =
        await db.rawQuery('SELECT COUNT(*) AS cnt FROM vocab_items');
    final existingCount = (countResult.first['cnt'] as int?) ?? 0;

    if (storedVersion != null &&
        storedVersion >= pack.contentVersion &&
        existingCount >= pack.words.length) {
      return;
    }

    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final item in pack.words) {
        batch.insert(
          'vocab_items',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      batch.insert(
        'vocab_meta',
        {
          'key': _metaContentVersion,
          'value': pack.contentVersion.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<int> getCurrentContentVersion() async {
    await ensureSeeded();
    final db = await _database();
    final raw = await _readMeta(db, _metaContentVersion);
    return int.tryParse(raw ?? '') ?? 1;
  }

  @override
  Future<int> applyRemoteVocabSync({
    required int latestVersion,
    required List<VocabItem> updates,
  }) async {
    await ensureSeeded();
    final currentVersion = await getCurrentContentVersion();
    if (latestVersion <= currentVersion && updates.isEmpty) {
      return 0;
    }
    final db = await _database();
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final item in updates) {
        // Only updates `vocab_items`; `vocab_progress` (SRS state) is untouched.
        batch.insert(
          'vocab_items',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      if (latestVersion > currentVersion) {
        batch.insert(
          'vocab_meta',
          {
            'key': _metaContentVersion,
            'value': latestVersion.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
    return updates.length;
  }

  bool _resolveOnlyVerified(bool? override) => override ?? defaultOnlyVerified;

  @override
  Future<List<VocabItem>> loadPack({bool? onlyVerified}) async {
    return filterVocab(onlyVerified: onlyVerified);
  }

  @override
  Future<List<VocabItem>> filterVocab({
    String? topic,
    int? dayIndex,
    String? query,
    bool? onlyVerified,
  }) async {
    await ensureSeeded();
    final db = await _database();

    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    if (_resolveOnlyVerified(onlyVerified)) {
      whereClauses.add('is_verified = 1');
    }
    if (topic != null && topic.isNotEmpty) {
      whereClauses.add('topic = ?');
      whereArgs.add(topic);
    }
    if (dayIndex != null) {
      whereClauses.add('day_index = ?');
      whereArgs.add(dayIndex);
    }
    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim().toLowerCase()}%';
      whereClauses.add('(LOWER(word) LIKE ? OR LOWER(meaning_vi) LIKE ?)');
      whereArgs.add(q);
      whereArgs.add(q);
    }

    final rows = await db.query(
      'vocab_items',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'day_index ASC, id ASC',
    );
    return rows.map(VocabItem.fromMap).toList();
  }

  @override
  Future<List<String>> listTopics({bool? onlyVerified}) async {
    await ensureSeeded();
    final db = await _database();
    final onlyVer = _resolveOnlyVerified(onlyVerified);
    final rows = await db.rawQuery(
      'SELECT topic FROM vocab_items '
      '${onlyVer ? 'WHERE is_verified = 1 ' : ''}'
      'GROUP BY topic '
      'ORDER BY MIN(day_index) ASC',
    );
    return rows.map((r) => r['topic'] as String).toList();
  }

  @override
  Future<List<int>> listDays({bool? onlyVerified}) async {
    await ensureSeeded();
    final db = await _database();
    final onlyVer = _resolveOnlyVerified(onlyVerified);
    final rows = await db.rawQuery(
      'SELECT DISTINCT day_index FROM vocab_items '
      '${onlyVer ? 'WHERE is_verified = 1 ' : ''}'
      'ORDER BY day_index ASC',
    );
    return rows.map((r) => r['day_index'] as int).toList();
  }

  @override
  Future<SrsState> stateFor(String vocabId) async {
    await ensureSeeded();
    final db = await _database();
    final rows = await db.query(
      'vocab_progress',
      where: 'vocab_id = ?',
      whereArgs: [vocabId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return SrsState(vocabId: vocabId, nextReviewAt: DateTime.now());
    }
    return SrsState.fromMap(rows.first);
  }

  @override
  Future<void> saveState(SrsState state) async {
    await ensureSeeded();
    final db = await _database();
    final columns = await db.rawQuery('PRAGMA table_info(vocab_progress)');
    final columnNames =
        columns.map((column) => column['name'] as String).toSet();
    final values = state.toMap();

    if (columnNames.contains('recall_score')) {
      values['recall_score'] = 0.0;
    }
    if (columnNames.contains('listening_score')) {
      values['listening_score'] = 0.0;
    }
    if (columnNames.contains('speaking_ok')) {
      values['speaking_ok'] = 0;
    }

    await db.insert(
      'vocab_progress',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<VocabItem>> dueForReview({
    DateTime? now,
    bool? onlyVerified,
  }) async {
    final pack = await loadPack(onlyVerified: onlyVerified);
    final result = <VocabItem>[];
    for (final item in pack) {
      final s = await stateFor(item.id);
      if (SrsEngine.isDue(s, now: now)) {
        result.add(item);
      }
    }
    return result;
  }

  @override
  Future<int> getDailyWordGoal() async {
    await ensureSeeded();
    final db = await _database();
    final raw = await _readMeta(db, _metaDailyGoal);
    final parsed = int.tryParse(raw ?? '');
    if (parsed != null && AppConfig.supportedDailyWordGoals.contains(parsed)) {
      return parsed;
    }
    return AppConfig.defaultDailyWordGoal;
  }

  @override
  Future<void> setDailyWordGoal(int goal) async {
    if (!AppConfig.supportedDailyWordGoals.contains(goal)) {
      throw ArgumentError.value(
        goal,
        'goal',
        'Daily word goal must be one of ${AppConfig.supportedDailyWordGoals}',
      );
    }
    await ensureSeeded();
    final db = await _database();
    await db.insert(
      'vocab_meta',
      {'key': _metaDailyGoal, 'value': goal.toString()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<VocabItem>> recentlyLearnedWords({int limit = 5}) async {
    await ensureSeeded();
    final db = await _database();
    final onlyVer = _resolveOnlyVerified(null);
    final rows = await db.rawQuery(
      '''
      SELECT vi.* FROM vocab_items vi
      INNER JOIN vocab_progress vp ON vp.vocab_id = vi.id
      WHERE vp.status != 'new_'
      ${onlyVer ? 'AND vi.is_verified = 1' : ''}
      ORDER BY vp.next_review_at DESC
      LIMIT ?
      ''',
      [limit],
    );
    if (rows.isNotEmpty) {
      return rows.map(VocabItem.fromMap).toList();
    }
    final fallback = await filterVocab(dayIndex: 1);
    return fallback.take(limit).toList();
  }

  @override
  Future<void> saveSuggestedWord(VocabItem item, {DateTime? now}) async {
    await ensureSeeded();
    final db = await _database();
    final t = now ?? DateTime.now();

    await db.transaction((txn) async {
      await txn.insert(
        'vocab_items',
        item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      final existing = await txn.query(
        'vocab_progress',
        where: 'vocab_id = ?',
        whereArgs: [item.id],
        limit: 1,
      );
      if (existing.isEmpty) {
        await txn.insert(
          'vocab_progress',
          SrsState(
            vocabId: item.id,
            status: VocabStatus.learning,
            nextReviewAt: t,
          ).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
    _seedFuture = null;
  }
}

/// File-backed JSON implementation kept for lightweight unit tests & CLI tools.
class LocalVocabRepository implements VocabRepository {
  final String packPath;
  final String storePath;
  final bool defaultOnlyVerified;
  final Map<String, SrsState> _cache = {};
  bool _loaded = false;
  VocabPack? _pack;
  int? _seededContentVersion;
  int _dailyWordGoal = AppConfig.defaultDailyWordGoal;

  LocalVocabRepository({
    required this.packPath,
    required this.storePath,
    this.defaultOnlyVerified = AppConfig.onlyVerifiedVocab,
  });

  int? get seededContentVersion => _seededContentVersion;

  Future<Map<String, SrsState>> _loadAll() async {
    if (_loaded) return _cache;
    final f = File(storePath);
    if (f.existsSync()) {
      final raw = f.readAsStringSync();
      if (raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        map.forEach((k, v) {
          _cache[k] = SrsState.fromMap(Map<String, dynamic>.from(v as Map));
        });
      }
    }
    _loaded = true;
    return _cache;
  }

  void _persist() {
    final map = _cache.map((k, v) => MapEntry(k, v.toMap()));
    File(storePath)
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(map));
  }

  @override
  Future<void> ensureSeeded() async {
    final raw = File(packPath).readAsStringSync();
    final parsed = VocabPack.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    if (_seededContentVersion == parsed.contentVersion && _pack != null) {
      return;
    }
    _pack = parsed;
    _seededContentVersion = parsed.contentVersion;
  }

  bool _resolveOnlyVerified(bool? override) => override ?? defaultOnlyVerified;

  @override
  Future<List<VocabItem>> loadPack({bool? onlyVerified}) async {
    return filterVocab(onlyVerified: onlyVerified);
  }

  @override
  Future<List<VocabItem>> filterVocab({
    String? topic,
    int? dayIndex,
    String? query,
    bool? onlyVerified,
  }) async {
    await ensureSeeded();
    final onlyVer = _resolveOnlyVerified(onlyVerified);
    final q = query?.trim().toLowerCase() ?? '';
    return _pack!.words.where((w) {
      if (onlyVer && !w.isVerified) return false;
      if (topic != null && topic.isNotEmpty && w.topic != topic) return false;
      if (dayIndex != null && w.dayIndex != dayIndex) return false;
      if (q.isNotEmpty &&
          !w.word.toLowerCase().contains(q) &&
          !w.meaningVi.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<List<String>> listTopics({bool? onlyVerified}) async {
    final items = await loadPack(onlyVerified: onlyVerified);
    final seen = <String>{};
    final ordered = <String>[];
    for (final w in items) {
      if (seen.add(w.topic)) ordered.add(w.topic);
    }
    return ordered;
  }

  @override
  Future<List<int>> listDays({bool? onlyVerified}) async {
    final items = await loadPack(onlyVerified: onlyVerified);
    final days = items.map((w) => w.dayIndex).toSet().toList()..sort();
    return days;
  }

  @override
  Future<SrsState> stateFor(String vocabId) async {
    final all = await _loadAll();
    return all[vocabId] ??
        SrsState(vocabId: vocabId, nextReviewAt: DateTime.now());
  }

  @override
  Future<void> saveState(SrsState state) async {
    await _loadAll();
    _cache[state.vocabId] = state;
    _persist();
  }

  @override
  Future<List<VocabItem>> dueForReview({
    DateTime? now,
    bool? onlyVerified,
  }) async {
    final pack = await loadPack(onlyVerified: onlyVerified);
    final result = <VocabItem>[];
    for (final item in pack) {
      final s = await stateFor(item.id);
      if (SrsEngine.isDue(s, now: now)) result.add(item);
    }
    return result;
  }

  @override
  Future<int> getDailyWordGoal() async => _dailyWordGoal;

  @override
  Future<void> setDailyWordGoal(int goal) async {
    if (!AppConfig.supportedDailyWordGoals.contains(goal)) {
      throw ArgumentError.value(
        goal,
        'goal',
        'Daily word goal must be one of ${AppConfig.supportedDailyWordGoals}',
      );
    }
    _dailyWordGoal = goal;
  }

  @override
  Future<List<VocabItem>> recentlyLearnedWords({int limit = 5}) async {
    await ensureSeeded();
    final all = await _loadAll();
    final studiedIds = all.values
        .where((s) => s.status != VocabStatus.new_)
        .map((s) => s.vocabId)
        .toSet();
    final pack = await loadPack();
    final studied = pack.where((w) => studiedIds.contains(w.id)).toList();
    if (studied.isNotEmpty) {
      return studied.take(limit).toList();
    }
    return pack.take(limit).toList();
  }

  @override
  Future<void> saveSuggestedWord(VocabItem item, {DateTime? now}) async {
    await ensureSeeded();
    final current = _pack!;
    final exists = current.words.any((w) => w.uniqueKey == item.uniqueKey);
    if (!exists) {
      _pack = VocabPack(
        packId: current.packId,
        languageCode: current.languageCode,
        contentVersion: current.contentVersion,
        words: [...current.words, item],
      );
    }
    final all = await _loadAll();
    if (!all.containsKey(item.id)) {
      await saveState(
        SrsState(
          vocabId: item.id,
          status: VocabStatus.learning,
          nextReviewAt: now ?? DateTime.now(),
        ),
      );
    }
  }

  @override
  Future<int> getCurrentContentVersion() async {
    await ensureSeeded();
    return _pack?.contentVersion ?? 1;
  }

  @override
  Future<int> applyRemoteVocabSync({
    required int latestVersion,
    required List<VocabItem> updates,
  }) async {
    await ensureSeeded();
    final current = _pack!;
    if (latestVersion <= current.contentVersion && updates.isEmpty) {
      return 0;
    }
    final byId = {for (final w in current.words) w.id: w};
    for (final item in updates) {
      byId[item.id] = item;
    }
    _pack = VocabPack(
      packId: current.packId,
      languageCode: current.languageCode,
      contentVersion: latestVersion > current.contentVersion
          ? latestVersion
          : current.contentVersion,
      words: byId.values.toList(),
    );
    return updates.length;
  }
}
