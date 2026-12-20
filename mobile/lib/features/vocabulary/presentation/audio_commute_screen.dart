import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../domain/vocab_srs.dart';

enum _CommuteStep { idle, englishWord, vietnameseMeaning, exampleSentence, pauseRepeat }

/// Hands-free passive listening mode ("Nghe thụ động khi rảnh tay" — 0đ offline):
/// Loops through vocabulary in a calm 4-step cadence:
/// 1. English word (`en-US`)
/// 2. Vietnamese meaning (`vi-VN`)
/// 3. Example sentence (`en-US`)
/// 4. 2-second silent pause so the learner can shadow/repeat aloud.
class AudioCommuteScreen extends StatefulWidget {
  final List<VocabItem> words;
  final VocabAudioService? audioService;
  final String titleVi;

  const AudioCommuteScreen({
    super.key,
    required this.words,
    this.audioService,
    this.titleVi = 'Nghe thụ động rảnh tay',
  });

  @override
  State<AudioCommuteScreen> createState() => _AudioCommuteScreenState();
}

class _AudioCommuteScreenState extends State<AudioCommuteScreen> {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  late final List<VocabItem> _playlist;

  int _index = 0;
  bool _playing = false;
  bool _loop = true;
  bool _slow = false;
  _CommuteStep _step = _CommuteStep.idle;
  int _playbackToken = 0;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
    _playlist = List<VocabItem>.of(widget.words);
  }

  @override
  void dispose() {
    _playbackToken++;
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  Future<bool> _delayCancellable(int milliseconds, int token) async {
    await Future<void>.delayed(Duration(milliseconds: milliseconds));
    return mounted && _playing && _playbackToken == token;
  }

  Future<void> _startPlayback() async {
    if (_playlist.isEmpty) return;
    final token = ++_playbackToken;
    setState(() => _playing = true);

    while (mounted && _playing && _playbackToken == token) {
      final item = _playlist[_index];
      final speed = _slow ? 0.75 : 1.0;

      // Step 1: English word
      setState(() => _step = _CommuteStep.englishWord);
      await _audio.speakWithSpeed(
        item.word,
        speedMultiplier: speed,
        audioUrl: item.audioUrl,
      );
      if (!await _delayCancellable(_slow ? 1700 : 1300, token)) break;

      // Step 2: Vietnamese meaning
      setState(() => _step = _CommuteStep.vietnameseMeaning);
      await _audio.speakBilingual(
        textVi: item.meaningVi,
        textEn: null,
        isMaleVoice: false,
        speedMultiplier: speed,
      );
      if (!await _delayCancellable(_slow ? 2200 : 1700, token)) break;

      // Step 3: Example sentence
      setState(() => _step = _CommuteStep.exampleSentence);
      await _audio.speakWithSpeed(
        item.exampleSentence,
        speedMultiplier: speed,
      );
      final wordsInExample =
          item.exampleSentence.trim().split(RegExp(r'\s+')).length;
      final exampleMs =
          ((wordsInExample * 420) / speed).round().clamp(1800, 5200);
      if (!await _delayCancellable(exampleMs, token)) break;

      // Step 4: 2-second silent pause for shadowing
      setState(() => _step = _CommuteStep.pauseRepeat);
      if (!await _delayCancellable(2000, token)) break;

      // Advance to next word
      if (_index + 1 < _playlist.length) {
        setState(() => _index++);
      } else if (_loop) {
        setState(() => _index = 0);
      } else {
        _stopPlayback();
        break;
      }
    }
  }

  void _stopPlayback() {
    _playbackToken++;
    _audio.stop();
    if (!mounted) return;
    setState(() {
      _playing = false;
      _step = _CommuteStep.idle;
    });
  }

  void _jumpTo(int nextIndex) {
    if (_playlist.isEmpty) return;
    LingoHaptics.selection();
    final wasPlaying = _playing;
    _playbackToken++;
    _audio.stop();
    setState(() {
      _index = nextIndex % _playlist.length;
      if (_index < 0) _index += _playlist.length;
      _step = _CommuteStep.idle;
      _playing = false;
    });
    if (wasPlaying) {
      _startPlayback();
    }
  }

  String _stepLabel(_CommuteStep s) => switch (s) {
        _CommuteStep.idle => 'Sẵn sàng phát thụ động (0đ offline)',
        _CommuteStep.englishWord => 'Bước 1/4 · Đang đọc tiếng Anh…',
        _CommuteStep.vietnameseMeaning => 'Bước 2/4 · Nghĩa tiếng Việt…',
        _CommuteStep.exampleSentence => 'Bước 3/4 · Câu ví dụ…',
        _CommuteStep.pauseRepeat => 'Bước 4/4 · Nghỉ 2 giây — bạn nhẩm theo nhé!',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_playlist.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.titleVi)),
        body: const Center(child: Text('Chưa có từ vựng để phát.')),
      );
    }

    final item = _playlist[_index];
    final muted = theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.titleVi} (${_index + 1}/${_playlist.length})'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Step pill
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: (_playing
                          ? LingoColors.indigoBright
                          : theme.colorScheme.surfaceContainerHighest)
                      .withValues(alpha: _playing ? 0.16 : 0.7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _stepLabel(_step),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: _playing ? LingoColors.indigoBright : muted,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        item.word,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.phoneticIpa,
                        style: LingoTypography.ipaStyle(
                          context,
                          fontSize: 16,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        item.meaningVi,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: LingoColors.indigoBright,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        item.exampleSentence,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.exampleTranslationVi,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Controls: Slow & Loop toggles
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilterChip(
                  avatar: const Icon(Icons.slow_motion_video, size: 18),
                  label: Text(_slow ? 'Tốc độ: Chậm' : 'Tốc độ: Chuẩn'),
                  selected: _slow,
                  onSelected: (v) {
                    LingoHaptics.selection();
                    setState(() => _slow = v);
                  },
                ),
                const SizedBox(width: 10),
                FilterChip(
                  avatar: const Icon(Icons.repeat_rounded, size: 18),
                  label: Text(_loop ? 'Lặp vòng: Bật' : 'Lặp vòng: Tắt'),
                  selected: _loop,
                  onSelected: (v) {
                    LingoHaptics.selection();
                    setState(() => _loop = v);
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),
            // Transport controls: Prev · Big Play/Pause · Next
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton.outlined(
                  iconSize: 30,
                  tooltip: 'Từ trước',
                  onPressed: () => _jumpTo(_index - 1),
                  icon: const Icon(Icons.skip_previous_rounded),
                ),
                SizedBox(
                  width: 78,
                  height: 78,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () {
                      LingoHaptics.medium();
                      if (_playing) {
                        _stopPlayback();
                      } else {
                        _startPlayback();
                      }
                    },
                    child: Icon(
                      _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 40,
                    ),
                  ),
                ),
                IconButton.outlined(
                  iconSize: 30,
                  tooltip: 'Từ tiếp theo',
                  onPressed: () => _jumpTo(_index + 1),
                  icon: const Icon(Icons.skip_next_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
