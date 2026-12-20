import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local-only 1-Sentence Daily Journal entry (NEVER uploaded to cloud DB).
class DailyJournalEntry {
  final int? id;
  final String entryDate; // YYYY-MM-DD (UTC+7)
  final String originalEn;
  final String correctedEn;
  final String explanationVi;
  final String characterCode;
  final DateTime createdAt;

  const DailyJournalEntry({
    this.id,
    required this.entryDate,
    required this.originalEn,
    required this.correctedEn,
    required this.explanationVi,
    required this.characterCode,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'entry_date': entryDate,
        'original_en': originalEn,
        'corrected_en': correctedEn,
        'explanation_vi': explanationVi,
        'character_code': characterCode,
        'created_at': createdAt.toIso8601String(),
      };

  factory DailyJournalEntry.fromMap(Map<String, dynamic> m) =>
      DailyJournalEntry(
        id: m['id'] as int?,
        entryDate: m['entry_date'] as String? ?? '',
        originalEn: m['original_en'] as String? ?? '',
        correctedEn: m['corrected_en'] as String? ?? '',
        explanationVi: m['explanation_vi'] as String? ?? '',
        characterCode: m['character_code'] as String? ?? 'bunny_gentle',
        createdAt: DateTime.tryParse(m['created_at'] as String? ?? '') ??
            DateTime.now(),
      );
}

/// Strictly local SQLite storage for 1-Sentence Journal (`daily_journal_local`).
/// Automatically wiped during 2-step Account Deletion.
class LocalJournalRepository {
  static const String _dbName = 'lingo_ai_journal.db';
  final Future<Database> Function()? _opener;
  Database? _db;

  LocalJournalRepository({Future<Database> Function()? opener})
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
          CREATE TABLE IF NOT EXISTS daily_journal_local (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            entry_date TEXT NOT NULL,
            original_en TEXT NOT NULL,
            corrected_en TEXT NOT NULL,
            explanation_vi TEXT NOT NULL,
            character_code TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE INDEX IF NOT EXISTS idx_journal_created
          ON daily_journal_local (created_at DESC)
        ''');
      },
    );
    return _db!;
  }

  Future<void> saveEntry(DailyJournalEntry entry) async {
    final db = await _database();
    await db.insert('daily_journal_local', entry.toMap());
  }

  Future<List<DailyJournalEntry>> listRecent({int limit = 30}) async {
    final db = await _database();
    final rows = await db.query(
      'daily_journal_local',
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(DailyJournalEntry.fromMap).toList();
  }

  Future<void> wipeAll() async {
    final db = await _database();
    await db.delete('daily_journal_local');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
