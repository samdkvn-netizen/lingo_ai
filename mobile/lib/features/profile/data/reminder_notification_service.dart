import 'package:flutter/services.dart';

/// Lightweight MethodChannel bridge for opt-in daily study reminders on Android.
/// Requests `POST_NOTIFICATIONS` ONLY when the learner explicitly enables the
/// daily reminder switch in Profile (zero spam on install).
class ReminderNotificationService {
  static const MethodChannel _channel = MethodChannel('lingo_ai/daily_reminder');

  Future<bool> scheduleDailyReminder({
    required int hour,
    required int minute,
    String title = 'LINGO AI — Giữ chuỗi học 🔥',
    String body = 'Chỉ cần 10 XP (khoảng 3 phút) để giữ chuỗi ngày học hôm nay nhé!',
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('scheduleDaily', {
        'hour': hour,
        'minute': minute,
        'title': title,
        'body': body,
      });
      return ok ?? true;
    } on MissingPluginException {
      // Gracefully succeeds in pure-Dart / widget-test environments.
      return true;
    }
  }

  Future<void> cancelDailyReminder() async {
    try {
      await _channel.invokeMethod<void>('cancelDaily');
    } on MissingPluginException {
      // No-op when native channel is absent.
    }
  }
}
