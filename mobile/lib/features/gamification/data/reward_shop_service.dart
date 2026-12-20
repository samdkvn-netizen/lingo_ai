import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/gamification_config.dart';
import 'gamification_database.dart';

/// Allowed non-pay-to-win shop item categories (Flutter-rendered only).
enum RewardCategory {
  avatarFrame('avatar_frame'),
  profileTheme('profile_theme'),
  consumable('consumable');

  final String code;
  const RewardCategory(this.code);

  static RewardCategory fromCode(String raw) => switch (raw) {
        'profile_theme' => RewardCategory.profileTheme,
        'consumable' => RewardCategory.consumable,
        _ => RewardCategory.avatarFrame,
      };
}

class RewardCatalogItem {
  final String itemId;
  final RewardCategory category;
  final String nameVi;
  final String descriptionVi;
  final int priceGems;
  final bool isUnique;
  final Map<String, dynamic> style;

  const RewardCatalogItem({
    required this.itemId,
    required this.category,
    required this.nameVi,
    required this.descriptionVi,
    required this.priceGems,
    required this.isUnique,
    this.style = const {},
  });

  factory RewardCatalogItem.fromMap(Map<String, Object?> map) {
    Map<String, dynamic> parsedStyle = const {};
    final rawStyle = map['style_json'] as String?;
    if (rawStyle != null && rawStyle.isNotEmpty) {
      final decoded = jsonDecode(rawStyle);
      if (decoded is Map<String, dynamic>) parsedStyle = decoded;
    }
    return RewardCatalogItem(
      itemId: map['item_id'] as String,
      category: RewardCategory.fromCode(map['category'] as String? ?? ''),
      nameVi: map['name_vi'] as String? ?? '',
      descriptionVi: map['description_vi'] as String? ?? '',
      priceGems: (map['price_gems'] as num?)?.toInt() ?? 0,
      isUnique: ((map['is_unique'] as num?)?.toInt() ?? 1) == 1,
      style: parsedStyle,
    );
  }
}

class UserInventoryItem {
  final String userId;
  final String itemId;
  final DateTime acquiredAt;
  final String source;
  final bool isEquipped;

  const UserInventoryItem({
    required this.userId,
    required this.itemId,
    required this.acquiredAt,
    required this.source,
    required this.isEquipped,
  });

  factory UserInventoryItem.fromMap(Map<String, Object?> map) =>
      UserInventoryItem(
        userId: map['user_id'] as String,
        itemId: map['item_id'] as String,
        acquiredAt: DateTime.tryParse(map['acquired_at'] as String? ?? '') ??
            DateTime.now(),
        source: map['source'] as String? ?? 'shop',
        isEquipped: ((map['is_equipped'] as num?)?.toInt() ?? 0) == 1,
      );
}

enum PurchaseFailureReason {
  itemNotFound,
  alreadyOwned,
  insufficientGems,
  invalidEventId,
}

class PurchaseResult {
  final bool ok;
  final bool wasDuplicate;
  final PurchaseFailureReason? failureReason;
  final int remainingGems;
  final RewardCatalogItem? item;

  const PurchaseResult.success({
    required this.item,
    required this.remainingGems,
    this.wasDuplicate = false,
  })  : ok = true,
        failureReason = null;

  const PurchaseResult.failure({
    required this.failureReason,
    required this.remainingGems,
  })  : ok = false,
        wasDuplicate = false,
        item = null;
}

/// Atomic SQLite-backed Gem Ledger, Reward Shop & Inventory service.
///
/// Guarantees:
/// - Gem balance is always derived from `SUM(amount)` in `gem_transactions`.
/// - Purchases run in a single SQLite transaction (all-or-nothing rollback).
/// - Blocks negative Gem balance, duplicate unique purchases, and non-catalog items.
/// - Never sells XP or pay-to-win advantages.
class RewardShopService {
  final GamificationDatabase _dbProvider;

  RewardShopService({required GamificationDatabase database})
      : _dbProvider = database;

  Future<List<RewardCatalogItem>> listCatalog() async {
    final db = await _dbProvider.database();
    final rows = await db.query(
      GamificationDatabase.rewardCatalogTable,
      orderBy: 'category ASC, price_gems ASC, item_id ASC',
    );
    return rows.map(RewardCatalogItem.fromMap).toList(growable: false);
  }

  Future<List<UserInventoryItem>> listInventory({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final db = await _dbProvider.database();
    final rows = await db.query(
      GamificationDatabase.userInventoryTable,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'acquired_at DESC',
    );
    return rows.map(UserInventoryItem.fromMap).toList(growable: false);
  }

  /// Recomputes live Gem balance strictly from `gem_transactions` ledger.
  Future<int> getGemBalance({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final db = await _dbProvider.database();
    return _gemBalanceInTxn(db, userId);
  }

  static Future<int> _gemBalanceInTxn(DatabaseExecutor txn, String userId) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS total '
      'FROM ${GamificationDatabase.gemTransactionsTable} '
      'WHERE user_id = ?',
      [userId],
    );
    if (rows.isEmpty) return 0;
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  /// Grants positive Gems idempotently via `gem_transactions` (`event_id UNIQUE`).
  Future<int> grantGems({
    String userId = GamificationConfig.defaultLocalUserId,
    required String eventId,
    required String transactionType,
    required int amount,
    String? referenceId,
    String description = '',
    DateTime? now,
  }) async {
    if (eventId.trim().isEmpty || amount <= 0) {
      return getGemBalance(userId: userId);
    }
    const allowedGrantTypes = {
      'EARN',
      'WEEKLY_REWARD',
      'SEASON_REWARD',
      'ACHIEVEMENT_REWARD',
    };
    if (!allowedGrantTypes.contains(transactionType)) {
      throw ArgumentError('Invalid gem grant transactionType: $transactionType');
    }

    final db = await _dbProvider.database();
    final ts = (now ?? DateTime.now()).toIso8601String();
    return db.transaction((txn) async {
      final existing = await txn.query(
        GamificationDatabase.gemTransactionsTable,
        columns: ['transaction_id'],
        where: 'event_id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return _gemBalanceInTxn(txn, userId);
      }

      await txn.insert(GamificationDatabase.gemTransactionsTable, {
        'transaction_id': 'gem_$eventId',
        'user_id': userId,
        'event_id': eventId,
        'transaction_type': transactionType,
        'amount': amount,
        'reference_id': referenceId,
        'description': description,
        'created_at': ts,
      });

      await txn.insert(
        GamificationDatabase.syncQueueTable,
        {
          'event_id': eventId,
          'user_id': userId,
          'event_type': 'gem_$transactionType',
          'payload_json': jsonEncode({
            'event_id': eventId,
            'transaction_type': transactionType,
            'amount': amount,
            'reference_id': referenceId,
          }),
          'created_at': ts,
          'synced': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );

      return _gemBalanceInTxn(txn, userId);
    });
  }

  /// Atomically purchases a catalog item with Gems inside a SQLite transaction.
  ///
  /// [beforeCommitHook] is an optional test hook invoked after deducting Gems
  /// and inserting inventory; throwing inside it proves full SQLite rollback.
  Future<PurchaseResult> purchaseItem({
    String userId = GamificationConfig.defaultLocalUserId,
    required String itemId,
    required String eventId,
    DateTime? now,
    Future<void> Function(Transaction txn)? beforeCommitHook,
  }) async {
    final db = await _dbProvider.database();
    if (eventId.trim().isEmpty) {
      return PurchaseResult.failure(
        failureReason: PurchaseFailureReason.invalidEventId,
        remainingGems: await getGemBalance(userId: userId),
      );
    }

    final ts = (now ?? DateTime.now()).toIso8601String();
    return db.transaction((txn) async {
      final catalogRows = await txn.query(
        GamificationDatabase.rewardCatalogTable,
        where: 'item_id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (catalogRows.isEmpty) {
        return PurchaseResult.failure(
          failureReason: PurchaseFailureReason.itemNotFound,
          remainingGems: await _gemBalanceInTxn(txn, userId),
        );
      }
      final item = RewardCatalogItem.fromMap(catalogRows.first);

      // Idempotency check on event_id.
      final dupRows = await txn.query(
        GamificationDatabase.gemTransactionsTable,
        columns: ['transaction_id'],
        where: 'event_id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (dupRows.isNotEmpty) {
        return PurchaseResult.success(
          item: item,
          remainingGems: await _gemBalanceInTxn(txn, userId),
          wasDuplicate: true,
        );
      }

      // Unique item ownership check.
      if (item.isUnique) {
        final ownedRows = await txn.query(
          GamificationDatabase.userInventoryTable,
          columns: ['item_id'],
          where: 'user_id = ? AND item_id = ?',
          whereArgs: [userId, itemId],
          limit: 1,
        );
        if (ownedRows.isNotEmpty) {
          return PurchaseResult.failure(
            failureReason: PurchaseFailureReason.alreadyOwned,
            remainingGems: await _gemBalanceInTxn(txn, userId),
          );
        }
      }

      final balance = await _gemBalanceInTxn(txn, userId);
      if (balance < item.priceGems) {
        return PurchaseResult.failure(
          failureReason: PurchaseFailureReason.insufficientGems,
          remainingGems: balance,
        );
      }

      // Atomic ledger debit + inventory grant + sync queue entry.
      await txn.insert(GamificationDatabase.gemTransactionsTable, {
        'transaction_id': 'gem_$eventId',
        'user_id': userId,
        'event_id': eventId,
        'transaction_type': 'SPEND',
        'amount': -item.priceGems,
        'reference_id': item.itemId,
        'description': 'Mua ${item.nameVi}',
        'created_at': ts,
      });

      await txn.insert(GamificationDatabase.userInventoryTable, {
        'user_id': userId,
        'item_id': item.itemId,
        'acquired_at': ts,
        'source': 'shop',
        'is_equipped': 0,
      });

      await txn.insert(
        GamificationDatabase.syncQueueTable,
        {
          'event_id': eventId,
          'user_id': userId,
          'event_type': 'shop_purchase',
          'payload_json': jsonEncode({
            'event_id': eventId,
            'item_id': item.itemId,
            'price_gems': item.priceGems,
          }),
          'created_at': ts,
          'synced': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );

      if (beforeCommitHook != null) {
        await beforeCommitHook(txn);
      }

      final remaining = await _gemBalanceInTxn(txn, userId);
      return PurchaseResult.success(item: item, remainingGems: remaining);
    });
  }

  /// Equips an owned item and unequips any other item in the same category.
  Future<bool> equipItem({
    String userId = GamificationConfig.defaultLocalUserId,
    required String itemId,
  }) async {
    final db = await _dbProvider.database();
    return db.transaction((txn) async {
      final owned = await txn.query(
        GamificationDatabase.userInventoryTable,
        where: 'user_id = ? AND item_id = ?',
        whereArgs: [userId, itemId],
        limit: 1,
      );
      if (owned.isEmpty) return false;

      final catRows = await txn.query(
        GamificationDatabase.rewardCatalogTable,
        columns: ['category'],
        where: 'item_id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (catRows.isEmpty) return false;
      final category = catRows.first['category'] as String;

      // Unequip other items of the same category.
      await txn.rawUpdate(
        '''
        UPDATE ${GamificationDatabase.userInventoryTable}
        SET is_equipped = 0
        WHERE user_id = ?
          AND item_id IN (
            SELECT item_id FROM ${GamificationDatabase.rewardCatalogTable}
            WHERE category = ?
          )
        ''',
        [userId, category],
      );

      await txn.update(
        GamificationDatabase.userInventoryTable,
        {'is_equipped': 1},
        where: 'user_id = ? AND item_id = ?',
        whereArgs: [userId, itemId],
      );
      return true;
    });
  }

  /// Returns a map of currently equipped cosmetic items keyed by [RewardCategory].
  Future<Map<RewardCategory, RewardCatalogItem>> getEquippedItems({
    String userId = GamificationConfig.defaultLocalUserId,
  }) async {
    final catalog = {for (final c in await listCatalog()) c.itemId: c};
    final inv = await listInventory(userId: userId);
    final equipped = <RewardCategory, RewardCatalogItem>{};
    for (final entry in inv) {
      if (!entry.isEquipped) continue;
      final item = catalog[entry.itemId];
      if (item != null && item.category != RewardCategory.consumable) {
        equipped[item.category] = item;
      }
    }
    return equipped;
  }
}
