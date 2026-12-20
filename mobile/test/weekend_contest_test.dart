import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/contests/domain/weekend_contest.dart';

void main() {
  test('WeekendContestWindow is strictly locked Mon-Fri UTC+7', () {
    // Wednesday 2026-12-16 10:00 UTC+7 = 03:00 UTC
    final wedUtc = DateTime.utc(2026, 12, 16, 3, 0);
    final win = WeekendContestWindow.compute(nowUtc: wedUtc);
    expect(win.isOpen, isFalse);
    expect(win.timeUntilOpen.inHours, greaterThan(48));
    expect(win.timeUntilClose, Duration.zero);
  });

  test('WeekendContestWindow opens Saturday 00:00 UTC+7 (Fri 17:00 UTC)', () {
    final satUtc = DateTime.utc(2026, 12, 18, 17, 5);
    final win = WeekendContestWindow.compute(nowUtc: satUtc);
    expect(win.isOpen, isTrue);
    expect(win.timeUntilOpen, Duration.zero);
    expect(win.timeUntilClose.inHours, greaterThan(24));
  });
}
