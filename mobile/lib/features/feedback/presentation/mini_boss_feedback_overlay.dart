import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../data/feedback_queue_repository.dart';

enum MiniBossCategory { bug, feature, uiContent }

extension MiniBossCategoryX on MiniBossCategory {
  String get apiCode => switch (this) {
        MiniBossCategory.bug => 'bug',
        MiniBossCategory.feature => 'feature',
        MiniBossCategory.uiContent => 'ui_content',
      };

  String get labelVi => switch (this) {
        MiniBossCategory.bug => 'Báo lỗi / Chưa mượt',
        MiniBossCategory.feature => 'Đề xuất tính năng mới',
        MiniBossCategory.uiContent => 'Cải thiện giao diện / nội dung',
      };

  String get assetPath => switch (this) {
        MiniBossCategory.bug => 'assets/images/mini_boss/mini_boss_dizzy.png',
        MiniBossCategory.feature => 'assets/images/mini_boss/mini_boss_happy.png',
        MiniBossCategory.uiContent =>
          'assets/images/mini_boss/mini_boss_serious.png',
      };
}

/// Draggable, Edge-Snapping floating Mini Boss feedback mascot:
/// - Free drag along left/right edges (avoids SafeArea & bottom Dewdrop Dock).
/// - After 3s idle, gently dims (0.62) and tucks half-way into the edge.
/// - Auto-hidden when [visible] is false (e.g. AI Call focus mode or user toggle).
/// - Wrapped in [RepaintBoundary] + bounded `cacheWidth: 160` for 60fps.
class MiniBossFloatingMascot extends StatefulWidget {
  final bool visible;
  final String screenName;
  final String appVersion;
  final BackendApiClient? backendApiClient;

  const MiniBossFloatingMascot({
    super.key,
    required this.visible,
    required this.screenName,
    this.appVersion = '0.1.0',
    this.backendApiClient,
  });

  @override
  State<MiniBossFloatingMascot> createState() => _MiniBossFloatingMascotState();
}

class _MiniBossFloatingMascotState extends State<MiniBossFloatingMascot> {
  static const double _size = 56;
  bool _dockRight = true;
  double _topFraction = 0.68;
  bool _tucked = false;
  bool _dragging = false;
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    _scheduleTuck();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  void _scheduleTuck() {
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && !_dragging) {
        setState(() => _tucked = true);
      }
    });
  }

  void _wakeUp() {
    if (_tucked) setState(() => _tucked = false);
    _scheduleTuck();
  }

  Future<void> _openSheet() async {
    _wakeUp();
    LingoHaptics.medium();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MiniBossFeedbackSheet(
        screenName: widget.screenName,
        appVersion: widget.appVersion,
        themeMode: isDark ? 'dark' : 'light',
        backendApiClient: widget.backendApiClient,
      ),
    );
    _scheduleTuck();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();

    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    final screenH = mq.size.height;
    final minTop = mq.padding.top + 68.0;
    final maxTop = (screenH - mq.padding.bottom - 130.0 - _size)
        .clamp(minTop + 20, screenH);
    final topPx = (minTop + (maxTop - minTop) * _topFraction)
        .clamp(minTop, maxTop);
    final edgeOffset = _tucked ? -(_size * 0.38) : 10.0;

    return AnimatedPositioned(
      duration: _dragging ? Duration.zero : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      top: topPx,
      left: _dockRight ? null : edgeOffset,
      right: _dockRight ? edgeOffset : null,
      child: RepaintBoundary(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 260),
          opacity: _tucked ? 0.62 : 1.0,
          child: GestureDetector(
            key: const ValueKey('mini_boss_floating_button'),
            onTap: _openSheet,
            onPanStart: (_) {
              _idleTimer?.cancel();
              setState(() {
                _dragging = true;
                _tucked = false;
              });
            },
            onPanUpdate: (details) {
              final nextTop = (topPx + details.delta.dy).clamp(minTop, maxTop);
              final denom = (maxTop - minTop) <= 0 ? 1.0 : (maxTop - minTop);
              setState(() {
                _topFraction = ((nextTop - minTop) / denom).clamp(0.0, 1.0);
                _dockRight = details.globalPosition.dx >= screenW / 2;
              });
            },
            onPanEnd: (_) {
              LingoHaptics.selection();
              setState(() => _dragging = false);
              _scheduleTuck();
            },
            child: Semantics(
              button: true,
              label: 'Mini Boss góp ý nhanh',
              child: Container(
                width: _size,
                height: _size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: LingoColors.streakAmber,
                    width: 2.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Image.asset(
                    'assets/images/mini_boss/mini_boss_idle.png',
                    width: _size,
                    height: _size,
                    cacheWidth: 160,
                    gaplessPlayback: true,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const CircleAvatar(
                      backgroundColor: LingoColors.indigoDeep,
                      child: Icon(Icons.feedback_rounded, color: Colors.amber),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniBossFeedbackSheet extends StatefulWidget {
  final String screenName;
  final String appVersion;
  final String themeMode;
  final BackendApiClient? backendApiClient;

  const _MiniBossFeedbackSheet({
    required this.screenName,
    required this.appVersion,
    required this.themeMode,
    this.backendApiClient,
  });

  @override
  State<_MiniBossFeedbackSheet> createState() => _MiniBossFeedbackSheetState();
}

class _MiniBossFeedbackSheetState extends State<_MiniBossFeedbackSheet> {
  MiniBossCategory _category = MiniBossCategory.bug;
  final TextEditingController _message = TextEditingController();
  bool _sending = false;
  bool _sent = false;
  bool _queuedOffline = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _message.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    LingoHaptics.medium();

    var offline = false;
    final api = widget.backendApiClient;
    if (api != null) {
      try {
        await api.submitFeedback(
          category: _category.apiCode,
          message: text,
          screenName: widget.screenName,
          appVersion: widget.appVersion,
          themeMode: widget.themeMode,
        );
      } catch (_) {
        offline = true;
      }
    } else {
      offline = true;
    }

    if (offline) {
      final queue = FeedbackQueueRepository();
      try {
        await queue.enqueue(QueuedFeedbackItem(
          category: _category.apiCode,
          message: text,
          screenName: widget.screenName,
          appVersion: widget.appVersion,
          themeMode: widget.themeMode,
          createdAt: DateTime.now(),
        ));
      } finally {
        await queue.close();
      }
    }

    if (!mounted) return;
    setState(() {
      _sending = false;
      _sent = true;
      _queuedOffline = offline;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    if (_sent) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/mini_boss/mini_boss_run.png',
                width: 96,
                height: 96,
                cacheWidth: 200,
                gaplessPlayback: true,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Mini Boss đang chạy vù đi báo cáo ngay!',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _queuedOffline
                  ? 'Đã lưu vào hàng đợi offline — sẽ tự gửi ngay khi kết nối máy chủ.'
                  : 'Cảm ơn góp ý quý giá của bạn cho LINGO AI Closed Beta!',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: LingoColors.streakAmber,
                      width: 2,
                    ),
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      _category.assetPath,
                      width: 64,
                      height: 64,
                      cacheWidth: 160,
                      gaplessPlayback: true,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Góp ý nhanh cho Mini Boss',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Màn hình: ${widget.screenName} · v${widget.appVersion} · ${widget.themeMode == "dark" ? "Tối" : "Sáng"}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in MiniBossCategory.values)
                  ChoiceChip(
                    label: Text(cat.labelVi),
                    selected: _category == cat,
                    onSelected: (_) {
                      LingoHaptics.selection();
                      setState(() => _category = cat);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                hintText: 'Nhập vài dòng góp ý của bạn (không cần thông tin cá nhân)…',
                filled: true,
                fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.4),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _sending ? null : _submit,
              icon: const Icon(Icons.send_rounded),
              label: Text(_sending ? 'Đang gửi…' : 'Gửi cho Mini Boss'),
            ),
          ],
        ),
      ),
    );
  }
}
