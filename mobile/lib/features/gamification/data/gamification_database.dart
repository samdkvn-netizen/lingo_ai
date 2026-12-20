import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Safe, additive SQLite migration for Stage A inside the existing
/// `lingo_ai_vocab.db` database (NEVER creates a second DB and NEVER drops or
/// alters existing vocabulary/profile/report tables).
class GamificationDatabase {
  static const String dbName = 'lingo_ai_vocab.db';

  static const String xpTransactionsTable = 'xp_transactions';
  static const String gemTransactionsTable = 'gem_transactions';
  static const String userAchievementsTable = 'user_achievements';
  static const String rewardCatalogTable = 'reward_catalog';
  static const String userInventoryTable = 'user_inventory';
  static const String syncQueueTable = 'gamification_sync_queue';
  static const String userStateTable = 'gamification_user_state';

  final Future<Database> Function()? _databaseOpener;
  Database? _db;
  bool _schemaReady = false;

  GamificationDatabase({Future<Database> Function()? databaseOpener})
      : _databaseOpener = databaseOpener;

  Future<Database> database() async {
    if (_db != null && _db!.isOpen) {
      if (!_schemaReady) {
        await ensureSchema(_db!);
        _schemaReady = true;
      }
      return _db!;
    }
    final opener = _databaseOpener;
    if (opener != null) {
      _db = await opener();
    } else {
      final dbDir = await getDatabasesPath();
      _db = await openDatabase(
        p.join(dbDir, dbName),
        version: 1,
        onCreate: (db, version) async {
          await ensureSchema(db);
        },
      );
    }
    await ensureSchema(_db!);
    _schemaReady = true;
    return _db!;
  }

  /// Idempotently creates all Stage A tables & indexes and seeds
  /// `reward_catalog` (ONLY Flutter-rendered Avatar Frames & Profile Themes).
  static Future<void> ensureSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $xpTransactionsTable (
        transaction_id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        event_id TEXT NOT NULL UNIQUE,
        activity_type TEXT NOT NULL,
        xp_delta INTEGER NOT NULL,
        source_id TEXT,
        created_at TEXT NOT NULL,
        metadata_json TEXT NOT NULL DEFAULT '{}'
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_xp_tx_user_created
      ON $xpTransactionsTable (user_id, created_at)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $gemTransactionsTable (
        transaction_id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        event_id TEXT NOT NULL UNIQUE,
        transaction_type TEXT NOT NULL CHECK (
          transaction_type IN (
            'EARN',
            'SPEND',
            'WEEKLY_REWARD',
            'SEASON_REWARD',
            'ACHIEVEMENT_REWARD'
          )
        ),
        amount INTEGER NOT NULL,
        reference_id TEXT,
        description TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_gem_tx_user_created
      ON $gemTransactionsTable (user_id, created_at)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $userAchievementsTable (
        user_id TEXT NOT NULL,
        achievement_id TEXT NOT NULL,
        progress INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'locked' CHECK (
          status IN ('locked', 'in_progress', 'unlocked')
        ),
        reward_claimed INTEGER NOT NULL DEFAULT 0,
        unlocked_at TEXT,
        PRIMARY KEY (user_id, achievement_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $rewardCatalogTable (
        item_id TEXT PRIMARY KEY,
        category TEXT NOT NULL CHECK (
          category IN ('avatar_frame', 'profile_theme', 'consumable')
        ),
        name_vi TEXT NOT NULL,
        description_vi TEXT NOT NULL,
        price_gems INTEGER NOT NULL CHECK (price_gems > 0),
        is_unique INTEGER NOT NULL DEFAULT 1,
        style_json TEXT NOT NULL DEFAULT '{}'
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $userInventoryTable (
        user_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        acquired_at TEXT NOT NULL,
        source TEXT NOT NULL DEFAULT 'shop',
        is_equipped INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (user_id, item_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $syncQueueTable (
        queue_id INTEGER PRIMARY KEY AUTOINCREMENT,
        event_id TEXT NOT NULL UNIQUE,
        user_id TEXT NOT NULL,
        event_type TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // Remove legacy/pay-to-win catalog rows from databases created before
    // the catalog was restricted to avatar frames and profile themes.
    await db.delete(
      rewardCatalogTable,
      where: 'category NOT IN (?, ?)',
      whereArgs: const ['avatar_frame', 'profile_theme'],
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $userStateTable (
        user_id TEXT PRIMARY KEY,
        last_celebrated_level INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL
      )
    ''');

    await _seedRewardCatalog(db);
  }

  /// Seeds ONLY real Flutter-code-renderable items:
  /// - Basic Avatar Frames: 150 Gem
  /// - Special Avatar Frames: 300 Gem
  /// - Profile Themes: 300 Gem
  ///
  /// Strictly excludes Milo/Rex Outfits & Character Expressions.
  static Future<void> _seedRewardCatalog(Database db) async {
    const items = <Map<String, Object?>>[
      {
        'item_id': 'frame_emerald_ring',
        'category': 'avatar_frame',
        'name_vi': 'Khung Ngọc Bích',
        'description_vi': 'Viền tròn xanh ngọc thanh lịch quanh ảnh đại diện',
        'price_gems': 150,
        'is_unique': 1,
        'style_json':
            '{"tier":"basic","borderHex":"#0F766E","glowHex":"#2DD4BF"}',
      },
      {
        'item_id': 'frame_amber_glow',
        'category': 'avatar_frame',
        'name_vi': 'Khung Hổ Phách Ấm',
        'description_vi': 'Viền cam ấm năng động lấy cảm hứng từ Rex',
        'price_gems': 150,
        'is_unique': 1,
        'style_json':
            '{"tier":"basic","borderHex":"#D97706","glowHex":"#F59E0B"}',
      },
      {
        'item_id': 'frame_royal_gold',
        'category': 'avatar_frame',
        'name_vi': 'Khung Vàng Hoàng Gia',
        'description_vi': 'Khung ánh kim đặc biệt nổi bật khi học tập',
        'price_gems': 300,
        'is_unique': 1,
        'style_json':
            '{"tier":"special","borderHex":"#CA8A04","glowHex":"#FACC15"}',
      },
      {
        'item_id': 'frame_aurora_teal',
        'category': 'avatar_frame',
        'name_vi': 'Khung Cực Quang',
        'description_vi': 'Khung chuyển sắc xanh ngọc – lam hiện đại',
        'price_gems': 300,
        'is_unique': 1,
        'style_json':
            '{"tier":"special","borderHex":"#0284C7","glowHex":"#2DD4BF"}',
      },
      {
        'item_id': 'theme_warm_espresso',
        'category': 'profile_theme',
        'name_vi': 'Warm Espresso',
        'description_vi':
            'Tông nâu cà phê trầm ấm, sang trọng trên cả nền Sáng và Tối',
        'price_gems': 300,
        'is_unique': 1,
        'style_json':
            '{"startHex":"#2C1B18","endHex":"#7C4A33","glowHex":"#F59E0B"}',
      },
      {
        'item_id': 'theme_nordic_sage',
        'category': 'profile_theme',
        'name_vi': 'Nordic Sage',
        'description_vi':
            'Tông xanh rừng Bắc Âu sâu lắng, dịu mắt khi học buổi tối',
        'price_gems': 300,
        'is_unique': 1,
        'style_json':
            '{"startHex":"#102A26","endHex":"#2D6A5E","glowHex":"#34D399"}',
      },
      {
        'item_id': 'theme_royal_plum',
        'category': 'profile_theme',
        'name_vi': 'Royal Plum',
        'description_vi':
            'Tông tím mận hoàng gia hiện đại, nổi bật cùng khung vàng',
        'price_gems': 350,
        'is_unique': 1,
        'style_json':
            '{"startHex":"#2B133A","endHex":"#6D28D9","glowHex":"#C084FC"}',
      },
    ];

    for (final item in items) {
      try {
        await db.insert(
          rewardCatalogTable,
          item,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      } catch (_) {
        // Ignore legacy CHECK constraint on already-created DBs until migrated.
      }
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS streak_daily_logs (
        user_id TEXT NOT NULL,
        activity_date TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('completed', 'frozen')),
        xp_earned INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (user_id, activity_date)
      )
    ''');
  }

  Future<void> closeInternal() async {
    if (_databaseOpener == null) {
      await _db?.close();
    }
    _db = null;
    _schemaReady = false;
  }
}
