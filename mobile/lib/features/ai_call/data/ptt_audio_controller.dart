import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lifecycle state for Tap-to-Toggle Push-to-Talk voice turns.
enum PttState {
  idle,
  recording,
  processing,
  playing,
}

/// Abstract microphone capture boundary so native Android MethodChannel
/// (`AudioRecord` WAV 16kHz mono in RAM) or unit-test fakes plug in cleanly.
abstract class MicRecorder {
  Future<bool> hasPermission();
  Future<bool> requestPermission();
  Future<void> start();
  Future<Uint8List?> stop();
  Future<void> cancel();
  Future<double> getAmplitude();
}

/// Default Android MethodChannel recorder (`lingo_ai/ptt_recorder`) backed by
/// native `AudioRecord` (16kHz mono PCM -> WAV in RAM, zero disk writes) with
/// graceful fallback when native audio capture isn't registered (e.g. tests).
class PlatformMicRecorder implements MicRecorder {
  static const MethodChannel _channel = MethodChannel('lingo_ai/ptt_recorder');

  @override
  Future<bool> hasPermission() async {
    try {
      final ok = await _channel.invokeMethod<bool>('hasPermission');
      return ok ?? false;
    } on MissingPluginException {
      return true;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      final ok = await _channel.invokeMethod<bool>('requestPermission');
      return ok ?? false;
    } on MissingPluginException {
      return true;
    }
  }

  @override
  Future<void> start() async {
    try {
      await _channel.invokeMethod<bool>('start');
    } on MissingPluginException {
      // Handled gracefully by caller (simulated/mock fallback).
    }
  }

  @override
  Future<Uint8List?> stop() async {
    try {
      final bytes = await _channel.invokeMethod<Uint8List>('stop');
      return bytes;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> cancel() async {
    try {
      await _channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // No-op when native channel is absent.
    }
  }

  @override
  Future<double> getAmplitude() async {
    try {
      final amp = await _channel.invokeMethod<double>('getAmplitude');
      return (amp ?? 0.0).clamp(0.0, 1.0);
    } on MissingPluginException {
      return 0.0;
    }
  }

  /// Opens Android Text-to-Speech settings so learners on Redmi/Xiaomi can
  /// optionally install a Vietnamese male voice pack for Rex.
  static Future<bool> openAndroidTtsSettings() async {
    try {
      final ok = await _channel.invokeMethod<bool>('openTtsSettings');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// Tap-to-toggle Push-to-Talk state machine:
/// - Tap once to start recording (requests RECORD_AUDIO if needed, counts down
///   from [maxSeconds] = 30s, polls live microphone amplitude every 120ms).
/// - Tap again (or reach 30s) to stop and hand WAV bytes to caller.
/// - Tap Cancel at any time during recording to discard audio immediately.
class PttController extends ChangeNotifier {
  static const int maxSeconds = 30;

  final MicRecorder recorder;
  final Future<void> Function(Uint8List? audioBytes)? onAutoStop;

  PttState _state = PttState.idle;
  int _elapsedSeconds = 0;
  double _amplitude = 0.0;
  Timer? _timer;
  Timer? _ampTimer;

  PttController({
    MicRecorder? recorder,
    this.onAutoStop,
  }) : recorder = recorder ?? PlatformMicRecorder();

  PttState get state => _state;
  int get elapsedSeconds => _elapsedSeconds;
  int get remainingSeconds =>
      (maxSeconds - _elapsedSeconds).clamp(0, maxSeconds);
  bool get isRecording => _state == PttState.recording;
  double get amplitude => _amplitude;

  /// Returns `false` if microphone permission was explicitly denied.
  Future<bool> startRecording() async {
    if (_state != PttState.idle) return false;
    var permitted = await recorder.hasPermission();
    if (!permitted) {
      permitted = await recorder.requestPermission();
    }
    if (!permitted) return false;

    _elapsedSeconds = 0;
    _amplitude = 0.08;
    _state = PttState.recording;
    notifyListeners();
    await recorder.start();

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      _elapsedSeconds++;
      notifyListeners();
      if (_elapsedSeconds >= maxSeconds) {
        final bytes = await stopAndCollect();
        if (onAutoStop != null) {
          await onAutoStop!(bytes);
        }
      }
    });

    _ampTimer?.cancel();
    _ampTimer = Timer.periodic(const Duration(milliseconds: 120), (_) async {
      if (_state != PttState.recording) return;
      final level = await recorder.getAmplitude();
      if (_state == PttState.recording) {
        _amplitude = level;
        notifyListeners();
      }
    });
    return true;
  }

  Future<Uint8List?> stopAndCollect() async {
    _timer?.cancel();
    _timer = null;
    _ampTimer?.cancel();
    _ampTimer = null;
    _amplitude = 0.0;
    if (_state != PttState.recording) return null;
    _state = PttState.processing;
    notifyListeners();
    return recorder.stop();
  }

  /// Immediately discards recording and returns to idle without sending.
  Future<void> cancelRecording() async {
    _timer?.cancel();
    _timer = null;
    _ampTimer?.cancel();
    _ampTimer = null;
    _elapsedSeconds = 0;
    _amplitude = 0.0;
    await recorder.cancel();
    _state = PttState.idle;
    notifyListeners();
  }

  void setPlaying(bool playing) {
    _state = playing ? PttState.playing : PttState.idle;
    notifyListeners();
  }

  void setIdle() {
    _timer?.cancel();
    _timer = null;
    _ampTimer?.cancel();
    _ampTimer = null;
    _amplitude = 0.0;
    _state = PttState.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ampTimer?.cancel();
    super.dispose();
  }
}
