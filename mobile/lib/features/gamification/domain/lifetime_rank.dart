import 'package:flutter/material.dart';

/// 8 Non-Decaying Metallic Lifetime Rank tiers based strictly on total
/// completed study days (>= 10 valid XP/day; frozen days are NEVER counted).
class LifetimeRankTier {
  final String code;
  final String nameVi;
  final int minDays;
  final Color color;
  final IconData icon;

  const LifetimeRankTier({
    required this.code,
    required this.nameVi,
    required this.minDays,
    required this.color,
    required this.icon,
  });
}

class LifetimeRankInfo {
  final LifetimeRankTier current;
  final LifetimeRankTier? next;
  final int totalCompletedDays;

  const LifetimeRankInfo({
    required this.current,
    required this.next,
    required this.totalCompletedDays,
  });

  int get daysToNext =>
      next == null ? 0 : (next!.minDays - totalCompletedDays).clamp(0, 99999);

  double get progressToNext {
    if (next == null) return 1.0;
    final span = next!.minDays - current.minDays;
    if (span <= 0) return 1.0;
    return ((totalCompletedDays - current.minDays) / span).clamp(0.0, 1.0);
  }
}

class LifetimeRankEngine {
  const LifetimeRankEngine._();

  static const List<LifetimeRankTier> tiers = [
    LifetimeRankTier(
      code: 'khoi_hanh',
      nameVi: 'Khởi Hành',
      minDays: 0,
      color: Color(0xFF94A3B8),
      icon: Icons.explore_outlined,
    ),
    LifetimeRankTier(
      code: 'dong',
      nameVi: 'Đồng',
      minDays: 7,
      color: Color(0xFFCD7F32),
      icon: Icons.workspace_premium_outlined,
    ),
    LifetimeRankTier(
      code: 'bac',
      nameVi: 'Bạc',
      minDays: 30,
      color: Color(0xFFCBD5E1),
      icon: Icons.workspace_premium,
    ),
    LifetimeRankTier(
      code: 'vang',
      nameVi: 'Vàng',
      minDays: 90,
      color: Color(0xFFF59E0B),
      icon: Icons.military_tech_rounded,
    ),
    LifetimeRankTier(
      code: 'bach_kim',
      nameVi: 'Bạch Kim',
      minDays: 180,
      color: Color(0xFF38BDF8),
      icon: Icons.diamond_outlined,
    ),
    LifetimeRankTier(
      code: 'kim_cuong',
      nameVi: 'Kim Cương',
      minDays: 365,
      color: Color(0xFF818CF8),
      icon: Icons.diamond_rounded,
    ),
    LifetimeRankTier(
      code: 'cao_thu',
      nameVi: 'Cao Thủ',
      minDays: 730,
      color: Color(0xFFC084FC),
      icon: Icons.auto_awesome_rounded,
    ),
    LifetimeRankTier(
      code: 'huyen_thoai',
      nameVi: 'Huyền Thoại',
      minDays: 1000,
      color: Color(0xFFFACC15),
      icon: Icons.emoji_events_rounded,
    ),
  ];

  static LifetimeRankInfo compute(int totalCompletedDays) {
    final days = totalCompletedDays < 0 ? 0 : totalCompletedDays;
    var current = tiers.first;
    LifetimeRankTier? next;
    for (var i = 0; i < tiers.length; i++) {
      if (days >= tiers[i].minDays) {
        current = tiers[i];
        next = i + 1 < tiers.length ? tiers[i + 1] : null;
      } else {
        break;
      }
    }
    return LifetimeRankInfo(
      current: current,
      next: next,
      totalCompletedDays: days,
    );
  }
}

/// Compact metallic Lifetime Rank pill for Profile Hero, Progress & Leaderboard.
class LifetimeRankBadge extends StatelessWidget {
  final LifetimeRankInfo info;
  final bool onDarkBackground;

  const LifetimeRankBadge({
    super.key,
    required this.info,
    this.onDarkBackground = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = info.current.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: onDarkBackground
            ? Colors.white.withValues(alpha: 0.14)
            : c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: 0.75), width: 1.1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(info.current.icon, size: 15, color: c),
          const SizedBox(width: 5),
          Text(
            'Hạng ${info.current.nameVi}',
            style: TextStyle(
              color: onDarkBackground ? Colors.white : c,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
