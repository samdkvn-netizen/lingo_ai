import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/gamification/domain/lifetime_rank.dart';

void main() {
  test('LifetimeRankEngine maps all 8 tiers accurately without decay', () {
    expect(LifetimeRankEngine.compute(0).current.nameVi, 'Khởi Hành');
    expect(LifetimeRankEngine.compute(6).current.nameVi, 'Khởi Hành');
    expect(LifetimeRankEngine.compute(7).current.nameVi, 'Đồng');
    expect(LifetimeRankEngine.compute(30).current.nameVi, 'Bạc');
    expect(LifetimeRankEngine.compute(90).current.nameVi, 'Vàng');
    expect(LifetimeRankEngine.compute(180).current.nameVi, 'Bạch Kim');
    expect(LifetimeRankEngine.compute(365).current.nameVi, 'Kim Cương');
    expect(LifetimeRankEngine.compute(730).current.nameVi, 'Cao Thủ');
    final legend = LifetimeRankEngine.compute(1000);
    expect(legend.current.nameVi, 'Huyền Thoại');
    expect(legend.next, isNull);
    expect(legend.daysToNext, 0);
  });
}
