import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../domain/vocab_srs.dart';

/// 60-Second Rapid Review Quiz ("Ôn nhanh 60 giây") for busy adult learners.
class RapidReview60sScreen extends StatefulWidget {
  final List<VocabItem> words;
  final void Function(VocabItem item, bool isCorrect) onAnswered;
  final void Function(int correct, int total)? onCompleted;
  final VocabAudioService? audioService;

  const RapidReview60sScreen({
    super.key,
    required this.words,
    required this.onAnswered,
    this.onCompleted,
    this.audioService,
  });

  @override
  State<RapidReview60sScreen> createState() => _RapidReview60sScreenState();
}

class _RapidReview60sScreenState extends State<RapidReview60sScreen> {
  final _rng = Random();
  late List<VocabItem> _pool;
  Timer? _timer;
  int _secondsLeft = 60;
  int _index = 0;
  int _correct = 0;
  int _answered = 0;
  bool _finished = false;
  List<String> _options = const [];

  @override
  void initState() {
    super.initState();
    _pool = List<VocabItem>.of(widget.words)..shuffle(_rng);
    if (_pool.isNotEmpty) {
      _options = _buildOptions();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        if (_secondsLeft <= 1) {
          t.cancel();
          _finish();
        } else {
          setState(() => _secondsLeft--);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  VocabItem get _current => _pool[_index % _pool.length];

  List<String> _buildOptions() {
    final correct = _current.meaningVi;
    final wrongs = _pool
        .where((w) => w.meaningVi != correct)
        .map((w) => w.meaningVi)
        .toSet()
        .toList()
      ..shuffle(_rng);
    return [correct, ...wrongs.take(3)]..shuffle(_rng);
  }

  void _pick(String meaning) {
    if (_finished) return;
    final item = _current;
    final ok = meaning == item.meaningVi;
    if (ok) {
      LingoHaptics.light();
      _correct++;
    } else {
      LingoHaptics.medium();
    }
    _answered++;
    widget.onAnswered(item, ok);
    setState(() {
      _index++;
      _options = _buildOptions();
    });
  }

  void _finish() {
    if (_finished) return;
    _timer?.cancel();
    setState(() {
      _finished = true;
      _secondsLeft = 0;
    });
    widget.onCompleted?.call(_correct, _answered);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_pool.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ôn nhanh 60 giây')),
        body: const Center(child: Text('Chưa có từ vựng để ôn nhanh.')),
      );
    }

    if (_finished) {
      return Scaffold(
        appBar: AppBar(title: const Text('Hoàn thành 60 giây!')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.timer_outlined,
                  size: 68, color: LingoColors.streakAmber),
              const SizedBox(height: 14),
              Text(
                'Đúng $_correct / $_answered câu trong 60 giây!',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Toàn bộ câu trả lời đã được cập nhật vào lịch ôn SRS của bạn.',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Quay lại'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Ôn nhanh · ${_secondsLeft}s'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              label: Text(
                '$_correct đúng',
                style: const TextStyle(fontWeight: FontWeight.w800),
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
            LingoAnimatedProgressBar(
              progress: _secondsLeft / 60,
              fillColor: _secondsLeft <= 10
                  ? theme.colorScheme.error
                  : LingoColors.streakAmber,
              trackColor: theme.colorScheme.surfaceContainerHigh,
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(_current.word, style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 6),
                    Text(
                      _current.phoneticIpa,
                      style: LingoTypography.ipaStyle(context),
                    ),
                    if (widget.audioService != null) ...[
                      const SizedBox(height: 8),
                      IconButton(
                        tooltip: 'Nghe từ',
                        icon: const Icon(Icons.volume_up_rounded),
                        onPressed: () =>
                            widget.audioService!.speakWord(_current.word),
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
                child: ElevatedButton(
                  onPressed: () => _pick(opt),
                  child: Text(opt),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
