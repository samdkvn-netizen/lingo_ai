import 'package:flutter/material.dart';

import '../../../core/share/victory_card_exporter.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../domain/lifetime_rank.dart';

enum VictoryCardAspect { story9x16, square1x1 }

/// Data model for the shareable LINGO AI Victory Card poster.
class VictoryCardData {
  final String badgeTitle;
  final String achievementHeadline;
  final String learnerName;
  final LingoCharacter character;
  final String? customQuote;
  final int masteredWords;
  final int totalWords;
  final int streakDays;
  final LifetimeRankTier lifetimeRank;
  final String? profileThemeCode;
  final String? friendCode;

  const VictoryCardData({
    required this.badgeTitle,
    required this.achievementHeadline,
    required this.learnerName,
    required this.character,
    this.customQuote,
    required this.masteredWords,
    this.totalWords = 300,
    required this.streakDays,
    required this.lifetimeRank,
    this.profileThemeCode,
    this.friendCode,
  });

  String get resolvedQuote {
    if (customQuote != null && customQuote!.trim().isNotEmpty) {
      return customQuote!.trim();
    }
    return character == LingoCharacter.rex
        ? '“Không ngờ cũng làm được đến mức này đấy. Tạm công nhận.”'
        : '“Mình rất tự hào về sự kiên trì của bạn hôm nay!”';
  }
}

/// Opens the Victory Card preview sheet with 9:16 Story & 1:1 Square switcher,
/// PNG 3.0x capture, Save to Gallery (`Pictures/LINGO AI`), and 1-tap Share.
Future<void> showVictoryCardSheet(
  BuildContext context, {
  required VictoryCardData data,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _VictoryCardSheet(data: data),
  );
}

class _VictoryCardSheet extends StatefulWidget {
  final VictoryCardData data;

  const _VictoryCardSheet({required this.data});

  @override
  State<_VictoryCardSheet> createState() => _VictoryCardSheetState();
}

class _VictoryCardSheetState extends State<_VictoryCardSheet> {
  final GlobalKey _posterKey = GlobalKey();
  VictoryCardAspect _aspect = VictoryCardAspect.story9x16;
  bool _exporting = false;

  List<Color> _themeGradient() {
    final style = LingoProfileThemeStyle.resolve(widget.data.profileThemeCode);
    return style.gradient.colors;
  }

  Future<void> _saveToGallery() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    LingoHaptics.medium();
    try {
      final png = await VictoryCardExporter.capturePng(
        _posterKey,
        pixelRatio: 3.0,
      );
      if (png == null) {
        _showSnack('Chưa thể tạo ảnh lúc này, bạn thử lại nhé.');
        return;
      }
      final ts = DateTime.now().millisecondsSinceEpoch;
      final ok = await VictoryCardExporter.saveToGallery(
        pngBytes: png,
        fileName: 'LINGO_AI_$ts.png',
      );
      _showSnack(
        ok
            ? 'Đã lưu Thẻ Chiến Thắng vào Thư viện ảnh (Pictures/LINGO AI)!'
            : 'Không thể lưu ảnh trên thiết bị này.',
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _shareCard() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    LingoHaptics.medium();
    try {
      final png = await VictoryCardExporter.capturePng(
        _posterKey,
        pixelRatio: 3.0,
      );
      if (png == null) {
        _showSnack('Chưa thể tạo ảnh lúc này, bạn thử lại nhé.');
        return;
      }
      final ts = DateTime.now().millisecondsSinceEpoch;
      final codeHint = (widget.data.friendCode ?? '').isNotEmpty
          ? ' Kết bạn với mình trên LINGO AI bằng mã ${widget.data.friendCode} nhé!'
          : '';
      final ok = await VictoryCardExporter.shareImage(
        pngBytes: png,
        fileName: 'LINGO_AI_SHARE_$ts.png',
        shareText: '${widget.data.achievementHeadline} — LINGO AI.$codeHint',
      );
      if (!ok) {
        _showSnack('Không mở được bảng chia sẻ trên thiết bị này.');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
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
    final isStory = _aspect == VictoryCardAspect.story9x16;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Thẻ Chiến Thắng',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SegmentedButton<VictoryCardAspect>(
              segments: const [
                ButtonSegment(
                  value: VictoryCardAspect.story9x16,
                  icon: Icon(Icons.stay_current_portrait_rounded, size: 18),
                  label: Text('9:16 Story'),
                ),
                ButtonSegment(
                  value: VictoryCardAspect.square1x1,
                  icon: Icon(Icons.crop_square_rounded, size: 18),
                  label: Text('1:1 Vuông'),
                ),
              ],
              selected: {_aspect},
              onSelectionChanged: (set) {
                LingoHaptics.selection();
                setState(() => _aspect = set.first);
              },
            ),
            const SizedBox(height: 16),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: RepaintBoundary(
                  key: _posterKey,
                  child: _VictoryPosterCanvas(
                    data: widget.data,
                    gradientColors: _themeGradient(),
                    width: 320,
                    height: isStory ? 540 : 340,
                    compact: !isStory,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _exporting ? null : _saveToGallery,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Lưu ảnh'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _exporting ? null : _shareCard,
                    icon: const Icon(Icons.share_rounded),
                    label: Text(
                      _exporting ? 'Đang xuất PNG…' : 'Chia sẻ Zalo / FB',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VictoryPosterCanvas extends StatelessWidget {
  final VictoryCardData data;
  final List<Color> gradientColors;
  final double width;
  final double height;
  final bool compact;

  const _VictoryPosterCanvas({
    required this.data,
    required this.gradientColors,
    required this.width,
    required this.height,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    const gold = LingoColors.streakAmber;
    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(compact ? 16 : 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        border: Border.all(
          color: gold.withValues(alpha: 0.55),
          width: 1.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Top metallic ribbon
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: gold.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: gold.withValues(alpha: 0.65)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.emoji_events_rounded, size: 15, color: gold),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    data.badgeTitle.toUpperCase(),
                    style: TextStyle(
                      color: gold,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 8 : 14),
          Text(
            data.achievementHeadline,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 18 : 22,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            data.learnerName,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          // Character + signature quote
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: gold.withValues(alpha: 0.7), width: 2),
                ),
                child: Avatar2DWidget(
                  character: data.character,
                  emotion: data.character == LingoCharacter.rex
                      ? AvatarEmotion.playfulTease
                      : AvatarEmotion.happy,
                  mouthOpen: false,
                  size: compact ? 64 : 84,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.character.displayName,
                        style: TextStyle(
                          color: gold,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.resolvedQuote,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          // 3 Prestige Stats
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Row(
              children: [
                _PosterStat(
                  value: '${data.masteredWords}/${data.totalWords}',
                  label: 'Từ đã thuộc',
                ),
                _PosterStat(
                  value: '🔥 ${data.streakDays}',
                  label: 'Chuỗi ngày',
                ),
                _PosterStat(
                  value: data.lifetimeRank.nameVi,
                  label: 'Thâm niên',
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 10 : 14),
          // Footer: Logo + Friend code
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 15),
                  SizedBox(width: 5),
                  Text(
                    'LINGO AI',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
              if ((data.friendCode ?? '').isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Mã bạn bè: ${data.friendCode}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PosterStat extends StatelessWidget {
  final String value;
  final String label;

  const _PosterStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}
