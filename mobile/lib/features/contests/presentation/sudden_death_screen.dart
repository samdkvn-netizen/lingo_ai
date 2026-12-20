import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../../ai_call/presentation/avatar_2d_widget.dart';
import '../../gamification/domain/lifetime_rank.dart';
import '../../gamification/presentation/victory_card_sheet.dart';
import '../../vocabulary/domain/vocab_srs.dart';

/// Sudden Death ("Thử Thách Sinh Tồn — không sai 1 từ"):
/// Endless streak of learned vocabulary; 1 wrong answer ends the run immediately
/// and marks the missed word weak so it surfaces in "Từ hay sai".
class SuddenDeathScreen extends StatefulWidget {
  final String cefrTier;
  final List<VocabItem> words;
  final VocabAudioService? audioService;
  final String learnerName;
  final LingoCharacter character;
  final int masteredWords;
  final int streakDays;
  final LifetimeRankTier lifetimeRank;
  final String? profileThemeCode;
  final String? friendCode;
  final Future<void> Function(VocabItem missed)? onMissedWord;
  final Future<int?> Function(int streakScore, int durationMs)? onSubmit;

  const SuddenDeathScreen({
    super.key,
    required this.cefrTier,
    required this.words,
    this.audioService,
    required this.learnerName,
    required this.character,
    required this.masteredWords,
    required this.streakDays,
    required this.lifetimeRank,
    this.profileThemeCode,
    this.friendCode,
    this.onMissedWord,
    this.onSubmit,
  });

  @override
  State<SuddenDeathScreen> createState() => _SuddenDeathScreenState();
}

class _SuddenDeathScreenState extends State<SuddenDeathScreen> {
  final _rng = Random();
  final Stopwatch _stopwatch = Stopwatch();
  late List<VocabItem> _pool;
  int _streak = 0;
  bool _ended = false;
  VocabItem? _missedWord;
  int? _submittedRank;
  late VocabItem _current;
  List<String> _options = const [];

  @override
  void initState() {
    super.initState();
    _pool = List<VocabItem>.of(widget.words)..shuffle(_rng);
    _stopwatch.start();
    if (_pool.isNotEmpty) {
      _prepareNext();
    }
  }

  @override
  void dispose() {
    _stopwatch.stop();
    super.dispose();
  }

  void _prepareNext() {
    if (_streak > 0 && _streak % _pool.length == 0) {
      _pool.shuffle(_rng);
    }
    _current = _pool[_streak % _pool.length];
    final wrongs = _pool
        .where((w) => w.id != _current.id)
        .map((w) => w.meaningVi)
        .toList()
      ..shuffle(_rng);
    _options = [_current.meaningVi, ...wrongs.take(3)]..shuffle(_rng);
  }

  Future<void> _pick(String opt) async {
    if (_ended) return;
    if (opt == _current.meaningVi) {
      LingoHaptics.light();
      setState(() {
        _streak++;
        _prepareNext();
      });
      return;
    }

    // 1 mistake -> immediate Sudden Death stop.
    LingoHaptics.medium();
    _stopwatch.stop();
    setState(() {
      _ended = true;
      _missedWord = _current;
    });
    if (widget.onMissedWord != null) {
      await widget.onMissedWord!(_current);
    }
    if (widget.onSubmit != null) {
      final rank = await widget.onSubmit!(
        _streak,
        _stopwatch.elapsedMilliseconds,
      );
      if (mounted) setState(() => _submittedRank = rank);
    }
  }

  void _openVictoryCard() {
    showVictoryCardSheet(
      context,
      data: VictoryCardData(
        badgeTitle: 'Thử Thách Sinh Tồn · ${widget.cefrTier}',
        achievementHeadline: 'Chuỗi Sinh Tồn $_streak từ liên tiếp',
        learnerName: widget.learnerName,
        character: widget.character,
        customQuote: widget.character == LingoCharacter.rex
            ? '“$_streak từ không sai 1 chữ — bản lĩnh phết đấy.”'
            : '“$_streak từ liên tiếp không lỗi nào! Trí nhớ của bạn thật đáng nể!”',
        masteredWords: widget.masteredWords,
        streakDays: widget.streakDays,
        lifetimeRank: widget.lifetimeRank,
        profileThemeCode: widget.profileThemeCode,
        friendCode: widget.friendCode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_pool.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Chưa đủ từ vựng để bắt đầu Sinh Tồn.')),
      );
    }

    if (_ended) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kết thúc Sinh Tồn')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                size: 72,
                color: LingoColors.streakAmber,
              ),
              const SizedBox(height: 14),
              Text(
                'Chuỗi Sinh Tồn: $_streak từ liên tiếp',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_submittedRank != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Hạng hiện tại: #$_submittedRank (Bảng ${widget.cefrTier})',
                  textAlign: TextAlign.center,
                ),
              ],
              if (_missedWord != null) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      'Từ dừng chuỗi: "${_missedWord!.word}" (${_missedWord!.meaningVi})\n'
                      'Đã tự động đưa vào mục Từ hay sai để bạn ôn lại.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: _openVictoryCard,
                icon: const Icon(Icons.share_rounded),
                label: const Text('Lưu & Chia sẻ Thẻ Chiến Thắng'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Quay lại Đấu Trường'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Sinh Tồn ${widget.cefrTier} · 0 lỗi'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Chip(
                avatar: const Icon(
                  Icons.local_fire_department_rounded,
                  size: 16,
                  color: LingoColors.streakAmber,
                ),
                label: Text(
                  '$_streak',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      _current.word,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _current.phoneticIpa,
                      style: LingoTypography.ipaStyle(
                        context,
                        fontSize: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (widget.audioService != null) ...[
                      const SizedBox(height: 10),
                      IconButton(
                        tooltip: 'Nghe phát âm',
                        onPressed: () => widget.audioService!.speakWord(
                          _current.word,
                          audioUrl: _current.audioUrl,
                        ),
                        icon: const Icon(Icons.volume_up_rounded),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            for (final opt in _options)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _pick(opt),
                  child: Text(opt, style: const TextStyle(fontSize: 16)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
