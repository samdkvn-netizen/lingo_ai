import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../data/gamification_database.dart';
import '../data/gamification_engine.dart';
import '../data/reward_shop_service.dart';
import '../domain/gamification_config.dart';
import '../domain/streak_snapshot.dart';

/// 2-Tab Reward Shop & Inventory screen (Milestone 2D):
/// - Tab 1: Cửa hàng (Avatar Frames, Profile Themes, Streak Freeze)
/// - Tab 2: Kho đồ (Equip owned Avatar Frames & Profile Themes + Freeze stock)
///
/// Online-only purchase enforcement when `backendApiClient` is active so Gem
/// balances never diverge or go negative across devices.
class RewardShopInventoryScreen extends StatefulWidget {
  final GamificationDatabase database;
  final GamificationEngine engine;
  final BackendApiClient? backendApiClient;
  final int initialTabIndex;
  final VoidCallback? onChanged;

  const RewardShopInventoryScreen({
    super.key,
    required this.database,
    required this.engine,
    this.backendApiClient,
    this.initialTabIndex = 0,
    this.onChanged,
  });

  @override
  State<RewardShopInventoryScreen> createState() =>
      _RewardShopInventoryScreenState();
}

class _RewardShopInventoryScreenState extends State<RewardShopInventoryScreen> {
  late final RewardShopService _localShop;
  bool _loading = true;
  bool _busy = false;
  int _gems = 0;
  int _freezeCount = 0;
  List<RewardCatalogItem> _catalog = const [];
  List<UserInventoryItem> _inventory = const [];

  @override
  void initState() {
    super.initState();
    _localShop = RewardShopService(database: widget.database);
    _refresh();
  }

  Future<void> _refresh() async {
    final gems = await widget.engine.recomputeTotalGemsFromLedger();
    final catalog = await _localShop.listCatalog();
    final inventory = await _localShop.listInventory();

    int freezeCount = _freezeCount;
    final api = widget.backendApiClient;
    if (api != null) {
      try {
        final remoteProfile = await api.getGamificationProfile();
        final streakMap = remoteProfile['streak_info'];
        if (streakMap is Map<String, dynamic>) {
          freezeCount = (streakMap['streak_freeze_count'] as num?)?.toInt() ?? freezeCount;
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _gems = gems;
      _catalog = catalog;
      _inventory = inventory;
      _freezeCount = freezeCount;
      _loading = false;
    });
  }

  bool _isOwned(String itemId) => _inventory.any((i) => i.itemId == itemId);
  bool _isEquipped(String itemId) =>
      _inventory.any((i) => i.itemId == itemId && i.isEquipped);

  Future<void> _buy(RewardCatalogItem item) async {
    setState(() => _busy = true);
    LingoHaptics.medium();
    final eventId =
        'shop_${item.itemId}_${DateTime.now().microsecondsSinceEpoch}';
    try {
      final api = widget.backendApiClient;
      if (api != null) {
        final resp = await api.purchaseGamificationItem(
          itemId: item.itemId,
          eventId: eventId,
        );
        final nextFreeze = (resp['streak_freeze_count'] as num?)?.toInt();
        if (nextFreeze != null) _freezeCount = nextFreeze;
        // Mirror cosmetic ownership locally so offline rendering works immediately.
        if (item.category != RewardCategory.consumable) {
          await _localShop.purchaseItem(itemId: item.itemId, eventId: eventId);
        }
        _showSnack('Đã mua "${item.nameVi}" thành công!');
      } else {
        if (item.category == RewardCategory.consumable) {
          if (_freezeCount >= StreakSnapshot.maxFreezeStack) {
            _showSnack('Bạn đã giữ tối đa ${StreakSnapshot.maxFreezeStack} thẻ Đóng băng chuỗi.');
            return;
          }
          if (_gems < item.priceGems) {
            _showSnack('Bạn chưa đủ Gem để mua "${item.nameVi}".');
            return;
          }
          _freezeCount++;
          _showSnack('Đã mua 1 Thẻ Đóng băng chuỗi ($_freezeCount/2 thẻ).');
        } else {
          final res = await _localShop.purchaseItem(
            itemId: item.itemId,
            eventId: eventId,
            userId: GamificationConfig.defaultLocalUserId,
          );
          if (!res.ok) {
            _showSnack('Không thể mua vật phẩm (${res.failureReason?.name ?? 'lỗi'}).');
            return;
          }
          _showSnack('Đã mở khóa "${item.nameVi}"!');
        }
      }
      widget.onChanged?.call();
      await _refresh();
    } on NetworkException catch (e) {
      _showSnack(e.messageVi);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _equip(RewardCatalogItem item) async {
    setState(() => _busy = true);
    LingoHaptics.selection();
    try {
      final api = widget.backendApiClient;
      if (api != null) {
        try {
          await api.equipGamificationItem(itemId: item.itemId);
        } catch (_) {}
      }
      await _localShop.equipItem(itemId: item.itemId);
      widget.onChanged?.call();
      _showSnack('Đã trang bị "${item.nameVi}"!');
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ownedItems =
        _catalog.where((c) => _isOwned(c.itemId)).toList(growable: false);

    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Cửa hàng & Kho đồ'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Chip(
                avatar: const Icon(
                  Icons.diamond_rounded,
                  size: 18,
                  color: LingoColors.gemCyan,
                ),
                label: Text(
                  '$_gems Gem',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Cửa hàng'),
              Tab(text: 'Kho đồ'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  // ── Tab 1: Cửa hàng ────────────────────────────────────
                  ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _catalog.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, idx) {
                      final item = _catalog[idx];
                      final owned = _isOwned(item.itemId);
                      final isFreeze = item.category == RewardCategory.consumable;
                      final canBuy = !_busy &&
                          _gems >= item.priceGems &&
                          (isFreeze
                              ? _freezeCount < StreakSnapshot.maxFreezeStack
                              : !owned);

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              _ItemPreviewIcon(item: item),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.nameVi,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.descriptionVi,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                    if (isFreeze) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Đang có: $_freezeCount/${StreakSnapshot.maxFreezeStack} thẻ',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: LingoColors.freezeIce,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              FilledButton(
                                onPressed: canBuy ? () => _buy(item) : null,
                                child: Text(
                                  owned && !isFreeze
                                      ? 'Đã có'
                                      : '${item.priceGems} 💎',
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  // ── Tab 2: Kho đồ ──────────────────────────────────────
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0x2238BDF8),
                            child: Icon(
                              Icons.ac_unit_rounded,
                              color: LingoColors.freezeIce,
                            ),
                          ),
                          title: const Text(
                            'Thẻ Đóng băng chuỗi',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: const Text(
                            'Tự động kích hoạt khi bạn bỏ lỡ 1–2 ngày học',
                          ),
                          trailing: Text(
                            '$_freezeCount/${StreakSnapshot.maxFreezeStack}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: LingoColors.freezeIce,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (ownedItems.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Center(
                            child: Text(
                              'Chưa có Avatar Frame hoặc Profile Theme nào.\nHãy học để kiếm Gem và mở khóa ở tab Cửa hàng!',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else
                        for (final item in ownedItems) ...[
                          Card(
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              leading: _ItemPreviewIcon(item: item),
                              title: Text(
                                item.nameVi,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                item.category == RewardCategory.profileTheme
                                    ? 'Chủ đề Hero & Hồ sơ'
                                    : 'Khung viền Milo / Rex',
                              ),
                              trailing: _isEquipped(item.itemId)
                                  ? Chip(
                                      label: const Text('Đang dùng'),
                                      backgroundColor:
                                          LingoColors.successDark.withValues(alpha: 0.18),
                                    )
                                  : OutlinedButton(
                                      onPressed: _busy ? null : () => _equip(item),
                                      child: const Text('Trang bị'),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _ItemPreviewIcon extends StatelessWidget {
  final RewardCatalogItem item;
  const _ItemPreviewIcon({required this.item});

  @override
  Widget build(BuildContext context) {
    if (item.category == RewardCategory.consumable) {
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: LingoColors.freezeIce.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.ac_unit_rounded, color: LingoColors.freezeIce),
      );
    }
    if (item.category == RewardCategory.profileTheme) {
      final style = LingoProfileThemeStyle.resolve(item.itemId);
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          gradient: style.gradient,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.palette_outlined, color: Colors.white),
      );
    }
    final frame = LingoAvatarFrameStyle.resolve(item.itemId);
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: frame?.borderColor ?? LingoColors.indigoBright,
          width: 3,
        ),
      ),
      child: const Icon(Icons.auto_awesome_rounded, size: 20),
    );
  }
}
