import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../data/user_profile_repository.dart';

/// Transparent Free vs Premium comparison screen for Closed Beta.
/// Does NOT pretend to process payments; records genuine Premium interest both
/// locally and via `POST /v1/beta/premium-interest`.
class PremiumPreviewScreen extends StatefulWidget {
  final SqliteUserProfileRepository profileRepository;
  final BackendApiClient? backendApiClient;
  final bool initialInterestRecorded;
  final VoidCallback? onInterestRecorded;

  const PremiumPreviewScreen({
    super.key,
    required this.profileRepository,
    this.backendApiClient,
    this.initialInterestRecorded = false,
    this.onInterestRecorded,
  });

  @override
  State<PremiumPreviewScreen> createState() => _PremiumPreviewScreenState();
}

class _PremiumPreviewScreenState extends State<PremiumPreviewScreen> {
  late bool _recorded;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _recorded = widget.initialInterestRecorded;
  }

  Future<void> _recordInterest() async {
    if (_recorded || _busy) return;
    LingoHaptics.medium();
    setState(() => _busy = true);
    try {
      await widget.profileRepository.writeValues({
        'premium_interest_recorded': '1',
      });
      if (widget.backendApiClient != null) {
        try {
          await widget.backendApiClient!.postPremiumInterest(
            source: 'profile_preview',
          );
        } catch (_) {
          // Offline-safe: local flag already persisted.
        }
      }
      if (!mounted) return;
      setState(() {
        _recorded = true;
        _busy = false;
      });
      widget.onInterestRecorded?.call();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Cảm ơn bạn! Chúng tôi đã ghi nhận quan tâm gói Premium.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Gói Free & Premium')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LingoColors.defaultHeroGradient,
              borderRadius: BorderRadius.circular(LingoSpacing.radiusHero),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LINGO AI PREMIUM',
                  style: TextStyle(
                    color: Color(0xFFC7D2FE),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.8,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Luyện nói tiếng Anh không giới hạn cùng Milo & Rex',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 21,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Minh bạch quyền lợi — không quảng cáo, không bán Gem bằng tiền thật.',
                  style: TextStyle(color: Color(0xFFE0E7FF), fontSize: 13.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _TierCard(
            title: 'Gói Miễn Phí (Đang dùng · Closed Beta)',
            accentColor: LingoColors.successDark,
            bullets: [
              'Học toàn bộ kho từ vựng offline + Flashcard + SRS + 4 dạng bài tập',
              '1 nhân vật AI mặc định (Closed Beta mở thử cả Milo & Rex)',
              'Hạn mức gọi AI hằng ngày: 10 phút / 3 cuộc gọi mỗi ngày',
              'Đầy đủ Chuỗi ngày học, Danh hiệu & Cửa hàng thưởng bằng Gem học tập',
            ],
          ),
          const SizedBox(height: 12),
          const _TierCard(
            title: 'Gói Premium (Ra mắt v1.0 trên Google Play)',
            accentColor: LingoColors.streakAmber,
            bullets: [
              'Mở rộng kho từ vựng lên 600–1.000 từ đã kiểm duyệt',
              'Mở khóa đầy đủ cả Milo (hiền lành) & Rex (ngầu, trêu duyên)',
              'Thời lượng gọi AI Voice mở rộng + chấm độ rõ từng từ theo chuẩn IPA',
              'Thanh toán an toàn qua Google Play Billing, hủy bất cứ lúc nào',
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Sắp ra mắt trên Google Play — Đang mở thử nghiệm Closed Beta',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: LingoSpacing.primaryCtaHeight,
            child: FilledButton.icon(
              key: const ValueKey('premium_interest_button'),
              onPressed: (_recorded || _busy) ? null : _recordInterest,
              icon: Icon(
                _recorded ? Icons.check_circle_rounded : Icons.star_rounded,
              ),
              label: Text(
                _recorded
                    ? 'Đã ghi nhận quan tâm ✓'
                    : 'Quan tâm gói Premium',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TierCard extends StatelessWidget {
  final String title;
  final Color accentColor;
  final List<String> bullets;

  const _TierCard({
    required this.title,
    required this.accentColor,
    required this.bullets,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            for (final line in bullets)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check_circle_outline, size: 18, color: accentColor),
                    const SizedBox(width: 8),
                    Expanded(child: Text(line, style: theme.textTheme.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
