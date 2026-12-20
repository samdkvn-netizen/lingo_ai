import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/gamification/data/gamification_database.dart';
import 'package:lingo_ai/features/gamification/data/gamification_engine.dart';
import 'package:lingo_ai/features/gamification/data/reward_shop_service.dart';
import 'package:lingo_ai/features/gamification/domain/achievement_engine.dart';
import 'package:lingo_ai/features/gamification/domain/gamification_config.dart';
import 'package:lingo_ai/features/gamification/domain/level_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _openInMemoryWithLegacyTables() async {
  return databaseFactory.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, version) async {
        await db.execute(
            'CREATE TABLE vocab_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        await db.execute('''
          CREATE TABLE vocab_items (
            id TEXT PRIMARY KEY,
            word TEXT NOT NULL,
            meaning_vi TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE vocab_progress (
            vocab_id TEXT PRIMARY KEY,
            status TEXT NOT NULL DEFAULT 'new_',
            ease_factor REAL NOT NULL DEFAULT 2.5,
            interval_days INTEGER NOT NULL DEFAULT 0,
            repetitions INTEGER NOT NULL DEFAULT 0,
            next_review_at TEXT NOT NULL
          )
        ''');
        await db.execute(
            'CREATE TABLE user_profile_local (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        await db.execute('''
          CREATE TABLE local_post_call_reports (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            character_code TEXT NOT NULL,
            duration_seconds INTEGER NOT NULL DEFAULT 0,
            suggestions_json TEXT NOT NULL DEFAULT '{}',
            saved_words_json TEXT NOT NULL DEFAULT '[]',
            created_at TEXT NOT NULL,
            expires_at TEXT NOT NULL
          )
        ''');
      },
    ),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('LevelEngine (Level 1–50)', () {
    test('uses 100 + 50*(level-1), preserves surplus XP, titles & caps at 50',
        () {
      expect(LevelEngine.xpRequiredForNextLevel(1), 100);
      expect(LevelEngine.xpRequiredForNextLevel(2), 150);
      expect(LevelEngine.xpRequiredForNextLevel(3), 200);
      expect(LevelEngine.xpRequiredForNextLevel(50), 0);

      expect(LevelEngine.titleForLevel(1), 'Beginner');
      expect(LevelEngine.titleForLevel(5), 'Beginner');
      expect(LevelEngine.titleForLevel(6), 'Explorer');
      expect(LevelEngine.titleForLevel(10), 'Explorer');
      expect(LevelEngine.titleForLevel(11), 'Learner');
      expect(LevelEngine.titleForLevel(20), 'Learner');
      expect(LevelEngine.titleForLevel(21), 'Achiever');
      expect(LevelEngine.titleForLevel(30), 'Achiever');
      expect(LevelEngine.titleForLevel(31), 'Advanced Learner');
      expect(LevelEngine.titleForLevel(40), 'Advanced Learner');
      expect(LevelEngine.titleForLevel(41), 'Language Master');
      expect(LevelEngine.titleForLevel(50), 'Language Master');

      // 125 XP -> Level 2 with 25 surplus XP carried over (needs 150 for Lv 3).
      final lv2 = LevelEngine.fromTotalXp(125);
      expect(lv2.level, 2);
      expect(lv2.xpIntoCurrentLevel, 25);
      expect(lv2.xpRequiredForNextLevel, 150);
      expect(lv2.title, 'Beginner');

      // Huge XP caps cleanly at Level 50.
      final maxLv = LevelEngine.fromTotalXp(999999);
      expect(maxLv.level, 50);
      expect(maxLv.isMaxLevel, isTrue);
      expect(maxLv.title, 'Language Master');
      expect(maxLv.xpRequiredForNextLevel, 0);
    });
  });

  group('GamificationEngine — XP table, Idempotency, Wrong answers & Daily Caps',
      () {
    late Database db;
    late GamificationDatabase gDb;
    late GamificationEngine engine;

    setUp(() async {
      db = await _openInMemoryWithLegacyTables();
      gDb = GamificationDatabase(databaseOpener: () async => db);
      engine = GamificationEngine(database: gDb);
    });

    tearDown(() => db.close());

    test('awards exact XP table, never deducts on wrong answer, enforces idempotency',
        () async {
      final day = DateTime(2026, 12, 18, 9, 0);

      final r1 = await engine.processEvent(LearningEvent(
        eventId: 'ev_match_1',
        activityType: GamificationActivityType.matchingPairs,
        timestamp: day,
      ));
      expect(r1.xpAwarded, 10);
      expect(r1.wasDuplicate, isFalse);

      // Duplicate event_id must NOT award XP twice.
      final dup = await engine.processEvent(LearningEvent(
        eventId: 'ev_match_1',
        activityType: GamificationActivityType.matchingPairs,
        timestamp: day,
      ));
      expect(dup.wasDuplicate, isTrue);
      expect(dup.xpAwarded, 0);
      expect(dup.totalXp, 10);

      // Wrong answer never deducts XP.
      final wrong = await engine.processEvent(LearningEvent(
        eventId: 'ev_wrong_1',
        activityType: GamificationActivityType.firstTryCorrect,
        isCorrect: false,
        timestamp: day,
      ));
      expect(wrong.xpAwarded, 0);
      expect(wrong.totalXp, 10);

      // Verify remaining authoritative XP values.
      final scramble = await engine.processEvent(LearningEvent(
        eventId: 'ev_scramble_1',
        activityType: GamificationActivityType.wordScramble,
        timestamp: day,
      ));
      expect(scramble.xpAwarded, 8);

      final sentence = await engine.processEvent(LearningEvent(
        eventId: 'ev_sentence_1',
        activityType: GamificationActivityType.sentenceBuilder,
        timestamp: day,
      ));
      expect(sentence.xpAwarded, 12);

      final toBe = await engine.processEvent(LearningEvent(
        eventId: 'ev_tobe_1',
        activityType: GamificationActivityType.toBePractice,
        timestamp: day,
      ));
      expect(toBe.xpAwarded, 15);

      final srs = await engine.processEvent(LearningEvent(
        eventId: 'ev_srs_1',
        activityType: GamificationActivityType.srsReview,
        timestamp: day,
      ));
      expect(srs.xpAwarded, 1);

      final firstTry = await engine.processEvent(LearningEvent(
        eventId: 'ev_first_1',
        activityType: GamificationActivityType.firstTryCorrect,
        timestamp: day,
      ));
      expect(firstTry.xpAwarded, 2);

      // Ledger recomputation matches totalXp (10+8+12+15+1+2 = 48).
      expect(await engine.recomputeTotalXpFromLedger(), 48);
      final profileRows = await db.query(
        'user_profile_local',
        where: 'key = ?',
        whereArgs: ['xp_total'],
      );
      expect(profileRows.first['value'], '48');
    });

    test('enforces per-activity daily caps and 120 XP/day total cap', () async {
      final day1 = DateTime(2026, 12, 18, 10, 0);

      // Matching Pairs cap: 3 rounds/day = 30 XP; 4th round = 0 XP.
      for (var i = 1; i <= 4; i++) {
        final r = await engine.processEvent(LearningEvent(
          eventId: 'mp_$i',
          activityType: GamificationActivityType.matchingPairs,
          timestamp: day1,
        ));
        expect(r.xpAwarded, i <= 3 ? 10 : 0);
      }

      // To Be cap: 2 lessons/day = 30 XP; 3rd lesson = 0 XP. (Total so far: 60)
      for (var i = 1; i <= 3; i++) {
        final r = await engine.processEvent(LearningEvent(
          eventId: 'tb_$i',
          activityType: GamificationActivityType.toBePractice,
          timestamp: day1,
        ));
        expect(r.xpAwarded, i <= 2 ? 15 : 0);
      }

      // Sentence Builder cap: 5 rounds/day = 60 XP -> hits 120 XP total cap!
      for (var i = 1; i <= 6; i++) {
        final r = await engine.processEvent(LearningEvent(
          eventId: 'sb_$i',
          activityType: GamificationActivityType.sentenceBuilder,
          timestamp: day1,
        ));
        expect(r.xpAwarded, i <= 5 ? 12 : 0);
      }
      expect(await engine.recomputeTotalXpFromLedger(), 120);

      // Any further activity on day1 gets 0 XP because 120 XP/day cap reached.
      final capped = await engine.processEvent(LearningEvent(
        eventId: 'ws_capped',
        activityType: GamificationActivityType.wordScramble,
        timestamp: day1,
      ));
      expect(capped.xpAwarded, 0);
      expect(capped.capReason, 'daily_total_cap');

      // Next day resets daily caps!
      final day2 = DateTime(2026, 12, 19, 10, 0);
      final nextDay = await engine.processEvent(LearningEvent(
        eventId: 'ws_day2',
        activityType: GamificationActivityType.wordScramble,
        timestamp: day2,
      ));
      expect(nextDay.xpAwarded, 8);
      expect(nextDay.totalXp, 128);
      expect(nextDay.leveledUp, isFalse); // already reached Lv 2 on day1
    });

    test('tracks last_celebrated_level so level-up notification does not repeat',
        () async {
      final day = DateTime(2026, 12, 18, 10, 0);
      GamificationEventResult? last;
      // Earn 100 XP (10 lessons * 10 XP) -> Level 2.
      for (var i = 1; i <= 10; i++) {
        last = await engine.processEvent(LearningEvent(
          eventId: 'lv_lesson_$i',
          activityType: GamificationActivityType.lessonComplete,
          timestamp: day,
        ));
      }
      expect(last!.levelAfter.level, 2);
      expect(last.shouldCelebrateLevelUp, isTrue);

      await engine.markLevelCelebrated(level: 2);

      final afterMark = await engine.processEvent(LearningEvent(
        eventId: 'lv_lesson_11',
        activityType: GamificationActivityType.lessonComplete,
        timestamp: day,
      ));
      expect(afterMark.levelAfter.level, 2);
      expect(afterMark.shouldCelebrateLevelUp, isFalse);
    });
  });

  group('AchievementEngine — 5 Groups, Mastered-only Vocab & One-time Gems',
      () {
    late Database db;
    late GamificationDatabase gDb;
    late GamificationEngine engine;

    setUp(() async {
      db = await _openInMemoryWithLegacyTables();
      gDb = GamificationDatabase(databaseOpener: () async => db);
      engine = GamificationEngine(database: gDb);
    });

    tearDown(() => db.close());

    test(
        'Vocab Master only counts status==mastered (not learning) and Gems grant strictly once',
        () async {
      final day = DateTime(2026, 12, 18, 10, 0);

      // Seed 25 `learning` words — must NOT unlock `vocab_master_25`.
      for (var i = 0; i < 25; i++) {
        await db.insert('vocab_progress', {
          'vocab_id': 'w_$i',
          'status': 'learning',
          'next_review_at': day.toIso8601String(),
        });
      }

      // First To Be completion -> unlocks `journey_first_lesson` (20 Gem)
      // AND `grammar_to_be_done` (50 Gem) = 70 Gem total; NOT vocab_master_25.
      final r1 = await engine.processEvent(LearningEvent(
        eventId: 'ach_tobe_1',
        activityType: GamificationActivityType.toBePractice,
        timestamp: day,
      ));
      final unlockedIds1 =
          r1.newlyUnlockedAchievements.map((e) => e.id).toSet();
      expect(unlockedIds1.contains('journey_first_lesson'), isTrue);
      expect(unlockedIds1.contains('grammar_to_be_done'), isTrue);
      expect(unlockedIds1.contains('vocab_master_25'), isFalse);
      expect(r1.gemsAwarded, 70);
      expect(await engine.recomputeTotalGemsFromLedger(), 70);

      // Second To Be completion -> must NOT grant those Gems a second time.
      final r2 = await engine.processEvent(LearningEvent(
        eventId: 'ach_tobe_2',
        activityType: GamificationActivityType.toBePractice,
        timestamp: day,
      ));
      expect(r2.gemsAwarded, 0);
      expect(await engine.recomputeTotalGemsFromLedger(), 70);

      // Now upgrade those 25 words to `mastered` -> unlocks `vocab_master_25` (+25 Gem).
      await db.execute("UPDATE vocab_progress SET status = 'mastered'");
      final r3 = await engine.processEvent(LearningEvent(
        eventId: 'ach_srs_trigger',
        activityType: GamificationActivityType.srsReview,
        timestamp: day,
      ));
      expect(
        r3.newlyUnlockedAchievements.any((a) => a.id == 'vocab_master_25'),
        isTrue,
      );
      expect(r3.gemsAwarded, 25);
      expect(await engine.recomputeTotalGemsFromLedger(), 95);
    });

    test('covers all 5 groups and marks Pronunciation Explorer TTS note', () {
      final groups = kAchievementDefinitions.map((a) => a.group).toSet();
      expect(groups, AchievementGroup.values.toSet());

      final pronDefs = kAchievementDefinitions
          .where((a) => a.group == AchievementGroup.pronunciationExplorer);
      expect(pronDefs.length, 3);
      for (final d in pronDefs) {
        expect(d.noteVi, contains('TTS'));
      }
    });
  });

  group('RewardShopService — Atomic Purchase, Rollback & Catalog Integrity', () {
    late Database db;
    late GamificationDatabase gDb;
    late RewardShopService shop;

    setUp(() async {
      db = await _openInMemoryWithLegacyTables();
      gDb = GamificationDatabase(databaseOpener: () async => db);
      shop = RewardShopService(database: gDb);
    });

    tearDown(() => db.close());

    test('catalog sells ONLY avatar_frame & profile_theme (no outfits/XP)',
        () async {
      final catalog = await shop.listCatalog();
      expect(catalog, isNotEmpty);
      for (final item in catalog) {
        expect(
          item.category == RewardCategory.avatarFrame ||
              item.category == RewardCategory.profileTheme,
          isTrue,
        );
        expect(item.itemId.contains('outfit'), isFalse);
        expect(item.itemId.contains('xp'), isFalse);
      }
    });

    test(
        'blocks negative balance, rolls back atomically on error, prevents duplicate unique purchase',
        () async {
      // Insufficient balance (0 Gems < 150 Gems).
      final failPoor = await shop.purchaseItem(
        itemId: 'frame_emerald_ring',
        eventId: 'buy_1',
      );
      expect(failPoor.ok, isFalse);
      expect(failPoor.failureReason, PurchaseFailureReason.insufficientGems);
      expect(await shop.getGemBalance(), 0);

      // Grant 200 Gems.
      await shop.grantGems(
        eventId: 'grant_200',
        transactionType: 'EARN',
        amount: 200,
      );
      expect(await shop.getGemBalance(), 200);

      // Simulate mid-transaction crash -> MUST roll back Gem debit & inventory.
      await expectLater(
        () => shop.purchaseItem(
          itemId: 'frame_emerald_ring',
          eventId: 'buy_crash',
          beforeCommitHook: (_) async {
            throw StateError('Simulated SQLite write failure');
          },
        ),
        throwsStateError,
      );
      expect(await shop.getGemBalance(), 200);
      expect(await shop.listInventory(), isEmpty);

      // Successful purchase of 150-Gem basic frame -> 50 Gems remaining.
      final ok = await shop.purchaseItem(
        itemId: 'frame_emerald_ring',
        eventId: 'buy_ok',
      );
      expect(ok.ok, isTrue);
      expect(ok.remainingGems, 50);
      expect(await shop.getGemBalance(), 50);

      // Duplicate purchase of same unique item with a new eventId is blocked.
      await shop.grantGems(
        eventId: 'grant_extra_200',
        transactionType: 'EARN',
        amount: 200,
      );
      final dupUnique = await shop.purchaseItem(
        itemId: 'frame_emerald_ring',
        eventId: 'buy_again',
      );
      expect(dupUnique.ok, isFalse);
      expect(dupUnique.failureReason, PurchaseFailureReason.alreadyOwned);
      expect(await shop.getGemBalance(), 250);

      // Equip owned item.
      expect(await shop.equipItem(itemId: 'frame_emerald_ring'), isTrue);
      final inv = await shop.listInventory();
      expect(inv.single.isEquipped, isTrue);
    });
  });

  group('SQLite Migration & Offline Resilience', () {
    test('migrating legacy schema preserves all existing vocab/profile/report rows',
        () async {
      final db = await _openInMemoryWithLegacyTables();
      addTearDown(db.close);

      // Seed legacy data BEFORE running Stage A migration.
      await db.insert('vocab_meta', {'key': 'content_version', 'value': '1.0'});
      await db.insert(
          'vocab_items', {'id': 'v1', 'word': 'coffee', 'meaning_vi': 'cà phê'});
      await db.insert('vocab_progress', {
        'vocab_id': 'v1',
        'status': 'mastered',
        'next_review_at': '2026-12-20T00:00:00Z',
      });
      await db.insert(
          'user_profile_local', {'key': 'display_name', 'value': 'Minh'});
      await db.insert('local_post_call_reports', {
        'character_code': 'bunny_gentle',
        'duration_seconds': 90,
        'created_at': '2026-12-18T00:00:00Z',
        'expires_at': '2027-01-01T00:00:00Z',
      });

      // Run Stage A migration.
      await GamificationDatabase.ensureSchema(db);

      // Legacy rows remain 100% intact.
      expect(await db.query('vocab_meta'), hasLength(1));
      expect(await db.query('vocab_items'), hasLength(1));
      expect(await db.query('vocab_progress'), hasLength(1));
      expect(await db.query('user_profile_local'), hasLength(1));
      expect(await db.query('local_post_call_reports'), hasLength(1));

      // Offline gamification works immediately and queues sync events.
      final gDb = GamificationDatabase(databaseOpener: () async => db);
      final engine = GamificationEngine(database: gDb);
      final res = await engine.processEvent(LearningEvent(
        eventId: 'offline_ev_1',
        activityType: GamificationActivityType.lessonComplete,
      ));
      expect(res.xpAwarded, 10);
      expect(await engine.getPendingSyncQueue(), hasLength(1));
    });
  });
}
