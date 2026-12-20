import 'package:flutter/services.dart';

/// Zero-dependency bridge updating the native Android Home Screen Widget
/// (`LingoHomeWidgetProvider`) with latest Streak, Today XP, active character,
/// and Word of the Day.
class HomeWidgetBridge {
  static const MethodChannel _channel = MethodChannel('lingo_ai/home_widget');

  static Future<void> syncSnapshot({
    required int streakDays,
    required int todayXp,
    required String characterCode,
    required String wordEn,
    required String wordVi,
  }) async {
    try {
      await _channel.invokeMethod<bool>('updateWidget', {
        'streakDays': streakDays,
        'todayXp': todayXp,
        'characterCode': characterCode,
        'wordEn': wordEn,
        'wordVi': wordVi,
      });
    } on MissingPluginException {
      // Safe no-op on non-Android platforms or unit tests.
    } catch (_) {
      // Widget update must never interrupt the app UI.
    }
  }
}
