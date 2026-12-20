import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Result of a vocabulary audio playback attempt.
class AudioPlaybackResult {
  final bool ok;
  final String? errorMessageVi;

  const AudioPlaybackResult._({required this.ok, this.errorMessageVi});

  const AudioPlaybackResult.success() : this._(ok: true);

  const AudioPlaybackResult.failure(String messageVi)
      : this._(ok: false, errorMessageVi: messageVi);
}

/// Abstract audio service for offline-first vocabulary pronunciation.
///
/// Decoupled from `flutter_tts` so widget/unit tests can inject a fake
/// implementation and future releases can hook in pre-recorded MP3 files
/// via `audioUrl`.
abstract class VocabAudioService {
  Future<AudioPlaybackResult> speakWord(String word, {String? audioUrl});
  Future<AudioPlaybackResult> speakSlow(String word, {String? audioUrl});
  Future<AudioPlaybackResult> speakSentence(String sentence, {String? audioUrl});
  Future<AudioPlaybackResult> speakWithSpeed(
    String text, {
    double speedMultiplier = 1.0,
    String? audioUrl,
  });
  Future<void> stop();
  Future<void> dispose();
}

/// Optional callback hook for playing a pre-recorded `audio_url` MP3 in future
/// releases. Return `true` if handled, `false` to fall back to offline TTS.
typedef AudioUrlPlayerHook = Future<bool> Function(
  String audioUrl, {
  required bool slow,
});

/// Zero-cost offline English pronunciation service backed by `flutter_tts`.
///
/// - Default locale: `en-US` with fallback to `en-GB` then `en`.
/// - Two learner-friendly speeds for A1–A2 adults:
///   - Normal (~0.9x): `0.48` on `flutter_tts`
///   - Slow (~0.6x): `0.30` on `flutter_tts`
/// - Calls `stop()` before every new utterance so audio never overlaps.
class FlutterTtsVocabAudioService implements VocabAudioService {
  static const double defaultNormalRate = 0.48;
  static const double defaultSlowRate = 0.30;
  static const List<String> defaultLocaleFallbacks = ['en-US', 'en-GB', 'en'];

  static const String _missingVoiceHintVi =
      'Thiết bị chưa hỗ trợ hoặc chưa cài giọng đọc tiếng Anh (TTS). '
      'Vào Cài đặt > Hỗ trợ tiếp cận > Chuyển văn bản thành giọng nói để bật tiếng Anh.';

  final FlutterTts _tts;
  final double normalRate;
  final double slowRate;
  final List<String> localeFallbacks;
  final AudioUrlPlayerHook? onPlayAudioUrl;

  bool _initialized = false;
  bool _disposed = false;

  FlutterTtsVocabAudioService({
    FlutterTts? tts,
    this.normalRate = defaultNormalRate,
    this.slowRate = defaultSlowRate,
    this.localeFallbacks = defaultLocaleFallbacks,
    this.onPlayAudioUrl,
  }) : _tts = tts ?? FlutterTts();

  Future<bool> _ensureInitialized() async {
    if (_initialized) return true;
    if (_disposed) return false;
    try {
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(false);

      String? selectedLocale;
      for (final locale in localeFallbacks) {
        final available = await _tts.isLanguageAvailable(locale);
        if (available == true || available == 1) {
          selectedLocale = locale;
          break;
        }
      }
      await _tts.setLanguage(selectedLocale ?? localeFallbacks.first);
      _initialized = true;
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<AudioPlaybackResult> _speak({
    required String text,
    required double rate,
    required bool slow,
    String? audioUrl,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty || _disposed) {
      return const AudioPlaybackResult.success();
    }

    // Hook for future pre-recorded reference MP3s when `audio_url` is present.
    final url = audioUrl?.trim() ?? '';
    if (url.isNotEmpty && onPlayAudioUrl != null) {
      try {
        await stop();
        final handled = await onPlayAudioUrl!(url, slow: slow);
        if (handled) return const AudioPlaybackResult.success();
      } catch (_) {
        // Fall through to offline TTS if pre-recorded audio fails.
      }
    }

    final ready = await _ensureInitialized();
    if (!ready) {
      return const AudioPlaybackResult.failure(_missingVoiceHintVi);
    }

    try {
      await _tts.stop();
      await _tts.setSpeechRate(rate);
      final result = await _tts.speak(cleaned);
      if (result == 0) {
        return const AudioPlaybackResult.failure(_missingVoiceHintVi);
      }
      return const AudioPlaybackResult.success();
    } on MissingPluginException {
      return const AudioPlaybackResult.failure(_missingVoiceHintVi);
    } on PlatformException {
      return const AudioPlaybackResult.failure(_missingVoiceHintVi);
    } catch (_) {
      return const AudioPlaybackResult.failure(_missingVoiceHintVi);
    }
  }

  @override
  Future<AudioPlaybackResult> speakWord(String word, {String? audioUrl}) {
    return _speak(
      text: word,
      rate: normalRate,
      slow: false,
      audioUrl: audioUrl,
    );
  }

  @override
  Future<AudioPlaybackResult> speakSlow(String word, {String? audioUrl}) {
    return _speak(
      text: word,
      rate: slowRate,
      slow: true,
      audioUrl: audioUrl,
    );
  }

  @override
  Future<AudioPlaybackResult> speakSentence(
    String sentence, {
    String? audioUrl,
  }) {
    return _speak(
      text: sentence,
      rate: normalRate,
      slow: false,
      audioUrl: audioUrl,
    );
  }

  @override
  Future<AudioPlaybackResult> speakWithSpeed(
    String text, {
    double speedMultiplier = 1.0,
    String? audioUrl,
  }) {
    final mappedRate = (normalRate * speedMultiplier).clamp(0.25, 0.75);
    return _speak(
      text: text,
      rate: mappedRate,
      slow: speedMultiplier < 0.9,
      audioUrl: audioUrl,
    );
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    try {
      await _tts.stop();
    } catch (_) {
      // Safe no-op on platforms/tests without TTS plugin.
    }
  }

  bool _lastRexUsedFallbackVoice = false;

  /// True when Rex spoke on a device that had no dedicated male `vi-VN` voice
  /// installed (`vid`/`vie`), so we automatically dropped pitch to `0.65` on
  /// the default Vietnamese voice.
  bool get lastRexUsedFallbackVoice => _lastRexUsedFallbackVoice;

  Future<bool> _selectVietnameseGenderVoice({required bool isMaleVoice}) async {
    try {
      final rawVoices = await _tts.getVoices;
      if (rawVoices is! List) return false;
      final viVoices = <Map<String, String>>[];
      for (final entry in rawVoices) {
        if (entry is Map) {
          final name = (entry['name'] ?? '').toString();
          final locale = (entry['locale'] ?? '').toString();
          if (locale.toLowerCase().startsWith('vi') ||
              name.toLowerCase().contains('vi-vn')) {
            viVoices.add({'name': name, 'locale': locale});
          }
        }
      }
      if (viVoices.isEmpty) return false;

      // Exact Android Google TTS internal voice codes:
      // - Male (Rex): `vid`, `vie` (e.g. vi-vn-x-vid-local / network, vi-vn-x-vie-local / network)
      // - Female (Milo): `gft`, `vic`, `vif` (e.g. vi-vn-x-gft-local, vi-vn-x-vic-local, vi-vn-x-vif-local)
      const malePriorityCodes = [
        'vi-vn-x-vid-local',
        'vi-vn-x-vid-network',
        'vi-vn-x-vie-local',
        'vi-vn-x-vie-network',
        'vid',
        'vie',
        'neural2-d',
        'wavenet-d',
        'wavenet-b',
        'standard-d',
        'male',
        'nam',
      ];
      const femalePriorityCodes = [
        'vi-vn-x-gft-local',
        'vi-vn-x-vic-local',
        'vi-vn-x-vif-local',
        'gft',
        'vic',
        'vif',
        'neural2-a',
        'wavenet-a',
        'standard-a',
        'female',
        'nu',
      ];

      final priorityList = isMaleVoice ? malePriorityCodes : femalePriorityCodes;
      final excludedList = isMaleVoice ? const ['gft', 'vic', 'vif', 'female'] : const ['vid', 'vie', 'male'];

      for (final code in priorityList) {
        for (final v in viVoices) {
          final lower = v['name']!.toLowerCase();
          if (lower.contains(code) && !excludedList.any(lower.contains)) {
            await _tts.setVoice({'name': v['name']!, 'locale': v['locale']!});
            return true;
          }
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Speaks a bilingual Vietnamese + English turn with distinct character
  /// voice tuning on offline `flutter_tts`:
  /// - Rex (Male): selects Android Google TTS `vid`/`vie` male voice with
  ///   `pitch = 0.80`, `rate = 0.48`. If device only has a female voice, drops
  ///   `pitch = 0.65` and sets [lastRexUsedFallbackVoice] = true.
  /// - Milo (Female): selects Android Google TTS `gft`/`vic`/`vif` female
  ///   voice with `pitch = 1.08`, `rate = 0.44`.
  Future<AudioPlaybackResult> speakBilingualCharacter({
    String? textVi,
    String? textEn,
    required bool isMaleVoice,
    double speedMultiplier = 1.0,
  }) async {
    if (_disposed) return const AudioPlaybackResult.success();
    final vi = (textVi ?? '').trim();
    final en = (textEn ?? '').trim();
    if (vi.isEmpty && en.isEmpty) return const AudioPlaybackResult.success();

    final baseRate = isMaleVoice ? 0.48 : 0.44;
    final mappedRate = (baseRate * speedMultiplier).clamp(0.25, 0.72);
    double resolvedPitch = isMaleVoice ? 0.80 : 1.08;

    try {
      await _tts.stop();
      await _tts.setVolume(1.0);
      await _tts.setSpeechRate(mappedRate);

      if (vi.isNotEmpty) {
        final hasVi = await _tts.isLanguageAvailable('vi-VN');
        if (hasVi == true || hasVi == 1) {
          await _tts.setLanguage('vi-VN');
          final matchedVoice =
              await _selectVietnameseGenderVoice(isMaleVoice: isMaleVoice);
          if (isMaleVoice) {
            _lastRexUsedFallbackVoice = !matchedVoice;
            // Drop pitch to 0.65 only when device lacks a male vi-VN voice.
            resolvedPitch = matchedVoice ? 0.80 : 0.65;
          }
          await _tts.setPitch(resolvedPitch);
          await _tts.awaitSpeakCompletion(en.isNotEmpty);
          await _tts.speak(vi);
        }
      }

      if (en.isNotEmpty && !_disposed) {
        await _tts.setLanguage('en-US');
        await _tts.setPitch(resolvedPitch);
        await _tts.awaitSpeakCompletion(false);
        await _tts.speak(en);
      }

      // Restore defaults for normal single-word English playback.
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(false);
      return const AudioPlaybackResult.success();
    } on PlatformException {
      return const AudioPlaybackResult.failure(_missingVoiceHintVi);
    } on MissingPluginException {
      return const AudioPlaybackResult.failure(_missingVoiceHintVi);
    } catch (_) {
      return const AudioPlaybackResult.failure(_missingVoiceHintVi);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await stop();
    _disposed = true;
  }
}

/// Safe bilingual helper extension on [VocabAudioService] that uses true
/// `vi-VN -> en-US` female/male pitch tuning on [FlutterTtsVocabAudioService]
/// and falls back cleanly to `speakWithSpeed` on fake/test implementations.
extension BilingualVocabAudioX on VocabAudioService {
  Future<AudioPlaybackResult> speakBilingual({
    String? textVi,
    String? textEn,
    required bool isMaleVoice,
    double speedMultiplier = 1.0,
  }) {
    final self = this;
    if (self is FlutterTtsVocabAudioService) {
      return self.speakBilingualCharacter(
        textVi: textVi,
        textEn: textEn,
        isMaleVoice: isMaleVoice,
        speedMultiplier: speedMultiplier,
      );
    }
    final fallback = (textEn != null && textEn.trim().isNotEmpty)
        ? textEn.trim()
        : (textVi ?? '').trim();
    return speakWithSpeed(fallback, speedMultiplier: speedMultiplier);
  }
}
