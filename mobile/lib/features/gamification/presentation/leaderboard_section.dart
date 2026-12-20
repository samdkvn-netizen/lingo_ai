import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../../data/remote/backend_api_client.dart';
import '../data/gamification_engine.dart';
import '../data/gamification_sync_service.dart';

enum _BoardTab { daily, weekly, friends }

/// 3-Tab Leaderboard & Social Phase 1 Section for Tab Progress:
/// - Ngày (Daily)
/// - Tuần (Weekly)
/// - Bạn bè (6-char Friend Code, Real Friends Leaderboard, 1-tap Cheer/Nudge,
///   and Buddy Streaks — zero fake users, zero free-text UGC).
class LeaderboardSection extends StatefulWidget {
  final GamificationEngine engine;
  final BackendApiClient? backendApiClient;

  const LeaderboardSection({
    super.key,
    required this.engine,
    this.backendApiClient,
  });

  @override
  State<LeaderboardSection> createState() => _LeaderboardSectionState();
}

class _LeaderboardSectionState extends State<LeaderboardSection> {
  _BoardTab _tab = _BoardTab.daily;
  bool _loading = false;
  bool _optIn = true;
  String? _statusMessageVi;
  List<LeaderboardEntry> _entries = const [];
  Map<String, dynamic>? _socialOverview;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = widget.backendApiClient;
    if (api == null) {
      setState(() {
        _entries = const [];
        _socialOverview = null;
        _statusMessageVi =
            'Bảng xếp hạng & Bạn bè sẽ hiển thị khi kết nối máy chủ Closed Beta.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _statusMessageVi = null;
    });
    try {
      if (_tab == _BoardTab.friends) {
        final overview = await api.getSocialOverview();
        if (!mounted) return;
        setState(() {
          _socialOverview = overview;
          _loading = false;
        });
      } else {
        final sync = GamificationSyncService(
          engine: widget.engine,
          apiClient: api,
        );
        final list = await sync.fetchLeaderboard(weekly: _tab == _BoardTab.weekly);
        if (!mounted) return;
        setState(() {
          _entries = list;
          _loading = false;
          if (list.isEmpty) {
            _statusMessageVi = 'Chưa có học viên nào ghi điểm trong kỳ này.';
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _statusMessageVi =
            'Đang offline — hãy kết nối mạng để xem Bảng xếp hạng & Bạn bè.';
      });
    }
  }

  Future<void> _showAddFriendDialog() async {
    final api = widget.backendApiClient;
    if (api == null) return;
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kết bạn bằng mã 6 ký tự'),
        content: TextField(
          controller: ctrl,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          decoration: const InputDecoration(
            labelText: 'Nhập mã bạn bè (ví dụ: K7M9P2)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Kết bạn'),
          ),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().length < 6) return;
    try {
      await api.addFriendByCode(ctrl.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Đã kết bạn thành công!')));
      await _load();
    } on NetworkException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.messageVi)));
    }
  }

  Future<void> _sendCheer(String friendId, String presetCode) async {
    final api = widget.backendApiClient;
    if (api == null) return;
    LingoHaptics.light();
    try {
      await api.sendFriendCheer(recipientId: friendId, presetCode: presetCode);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Đã gửi lời chúc / nhắc hộ thành công 🎉')),
        );
    } on NetworkException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.messageVi)));
    }
  }

  Future<void> _toggleOptIn(bool value) async {
    LingoHaptics.selection();
    setState(() => _optIn = value);
    try {
      await widget.backendApiClient
          ?.updateGamificationPrivacy(leaderboardOptIn: value);
      await _load();
    } catch (_) {}
  }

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
              'Bảng xếp hạng & Bạn bè',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<_BoardTab>(
                segments: const [
                  ButtonSegment(value: _BoardTab.daily, label: Text('Ngày')),
                  ButtonSegment(value: _BoardTab.weekly, label: Text('Tuần')),
                  ButtonSegment(value: _BoardTab.friends, label: Text('Bạn bè')),
                ],
                selected: {_tab},
                showSelectedIcon: false,
                onSelectionChanged: (s) {
                  LingoHaptics.selection();
                  setState(() => _tab = s.first);
                  _load();
                },
              ),
            ),
            if (_tab != _BoardTab.friends) ...[
              const SizedBox(height: 6),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hiển thị tên tôi trên Bảng xếp hạng'),
                subtitle: const Text('Chỉ hiển thị biệt danh & cấp độ, không lộ email'),
                value: _optIn,
                onChanged: _toggleOptIn,
              ),
            ],
            const Divider(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_tab == _BoardTab.friends)
              _buildFriendsTab(context)
            else if (_entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _statusMessageVi ?? 'Chưa có dữ liệu bảng xếp hạng.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              for (final entry in _entries.take(10))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: entry.rank <= 3
                        ? LingoColors.streakAmber.withValues(alpha: 0.2)
                        : theme.colorScheme.surfaceContainerHigh,
                    child: Text(
                      '#${entry.rank}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: entry.rank <= 3
                            ? LingoColors.streakAmber
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  title: Text(
                    entry.nickname,
                    style: TextStyle(
                      fontWeight:
                          entry.isMe ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  subtitle: Text('Lv.${entry.level} • ${entry.cefrGroup}'),
                  trailing: Text(
                    '${entry.xp} XP',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildFriendsTab(BuildContext context) {
    final theme = Theme.of(context);
    final ov = _socialOverview;
    if (ov == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          _statusMessageVi ??
              'Kết nối máy chủ Closed Beta để lấy mã bạn bè 6 ký tự và ghép Chuỗi đôi.',
          style: theme.textTheme.bodySmall,
        ),
      );
    }

    final myCode = (ov['friend_code'] as String? ?? '------').toUpperCase();
    final friends = (ov['friends_leaderboard'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final buddies = (ov['buddy_streaks'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final cheers = (ov['received_cheers'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: myCode));
                  LingoHaptics.selection();
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(content: Text('Đã sao chép mã bạn bè: $myCode')),
                    );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.qr_code_2_rounded, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Mã của bạn: $myCode',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const Icon(Icons.copy_rounded, size: 16),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              onPressed: _showAddFriendDialog,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Kết bạn'),
            ),
          ],
        ),
        if (cheers.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final c in cheers.take(2))
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: LingoColors.streakAmber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '🎉 ${c['sender_nickname']}: ${c['message_vi']}',
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
        ],
        if (buddies.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Chuỗi đôi (Buddy Streak · +50 💎 ở mốc 7 ngày)',
            style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          for (final b in buddies)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.local_fire_department_rounded,
                  color: LingoColors.streakAmber),
              title: Text('${b['friend_nickname']}'),
              subtitle: Text('Cùng giữ ${b['joint_streak_days']}/7 ngày'),
              trailing: TextButton(
                onPressed: () => _sendCheer(
                  b['friend_id'] as String,
                  (b['friend_completed_today'] == true)
                      ? 'cheer_awesome'
                      : 'nudge_milo',
                ),
                child: Text(
                  b['friend_completed_today'] == true ? 'Chúc mừng 🎉' : 'Nhắc hộ',
                ),
              ),
            ),
        ],
        const SizedBox(height: 8),
        for (final f in friends)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              radius: 15,
              child: Text('#${f['rank']}'),
            ),
            title: Text(
              '${f['nickname']}${f['is_me'] == true ? ' (Bạn)' : ''}',
              style: TextStyle(
                fontWeight: f['is_me'] == true ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
            subtitle: Text('Lv.${f['level']} • 🔥 ${f['current_streak']} ngày'),
            trailing: f['is_me'] == true
                ? Text('${f['xp']} XP',
                    style: const TextStyle(fontWeight: FontWeight.w800))
                : IconButton(
                    tooltip: 'Chúc mừng bạn bè',
                    icon: const Icon(Icons.celebration_outlined,
                        color: LingoColors.streakAmber),
                    onPressed: () =>
                        _sendCheer(f['user_id'] as String, 'cheer_awesome'),
                  ),
          ),
      ],
    );
  }
}
