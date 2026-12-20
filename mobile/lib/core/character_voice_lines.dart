import '../features/ai_call/presentation/avatar_2d_widget.dart';

/// Rex's 2-level wit/roast intensity (both strictly safe, zero profanity).
enum RexRoastLevel {
  moderate('moderate', 'Khó tính vừa'),
  maxRoast('max_roast', 'Cà khịa tối đa');

  final String code;
  final String labelVi;
  const RexRoastLevel(this.code, this.labelVi);

  static RexRoastLevel fromCode(String? raw) =>
      raw == 'max_roast' ? RexRoastLevel.maxRoast : RexRoastLevel.moderate;
}

/// Zero-cost local personality dialogue lines contrasting Milo (soothing,
/// respectful 18+) vs Rex (witty tough-love / tasteful roast).
class CharacterVoiceLines {
  const CharacterVoiceLines._();

  static String streakReminder({
    required LingoCharacter character,
    required int streakDays,
    required bool completedToday,
    RexRoastLevel rexLevel = RexRoastLevel.moderate,
  }) {
    if (character == LingoCharacter.milo) {
      if (completedToday) {
        return 'Hôm nay bạn đã hoàn thành mục tiêu rồi đấy! Nghỉ ngơi nhẹ nhàng hoặc ôn thêm nếu còn hứng nhé.';
      }
      if (streakDays > 0) {
        return 'Chuỗi $streakDays ngày của bạn đang chờ một phiên học nhẹ 3 phút hôm nay — mình học cùng nhau nhé!';
      }
      return 'Bắt đầu thật nhẹ nhàng với 5 phút hôm nay nhé, bước đầu tiên luôn là bước đáng quý nhất!';
    }

    // Rex
    if (completedToday) {
      return rexLevel == RexRoastLevel.maxRoast
          ? 'Cuối cùng cũng xong mục tiêu hôm nay. Đừng vội tự mãn, mới là mức khởi động thôi.'
          : 'Khá lắm, hôm nay giữ chuỗi gọn gàng rồi. Muốn thử thêm 5 câu nữa không?';
    }
    if (streakDays > 0) {
      return rexLevel == RexRoastLevel.maxRoast
          ? 'Chuỗi $streakDays ngày sắp bay màu rồi. Cũng dễ hiểu thôi, nằm lướt điện thoại lúc nào chẳng dễ hơn học 5 phút.'
          : 'Chuỗi $streakDays ngày đang chờ bạn đấy — vào làm nhanh 1 bài 3 phút trước khi đứt mạch nào.';
    }
    return rexLevel == RexRoastLevel.maxRoast
        ? 'Chuỗi 0 ngày nhìn trống trải ghê. Đứng dậy học 10 XP cho tôi xem bạn có làm được không nào.'
        : 'Chưa có chuỗi ngày học nào. Làm nhanh 1 phiên 3 phút để mở màn ngay thôi!';
  }

  static String answerFeedback({
    required LingoCharacter character,
    required bool isCorrect,
    required String correctAnswer,
    RexRoastLevel rexLevel = RexRoastLevel.moderate,
  }) {
    if (character == LingoCharacter.milo) {
      if (isCorrect) {
        return 'Rất tốt! Bạn nhớ chắc từ này rồi đấy, tiếp tục giữ nhịp nhé.';
      }
      return 'Không sao hết nhé, từ này ai mới học cũng dễ nhầm. Đáp án đúng là "$correctAnswer" — mình nhớ lại một nhịp nha!';
    }
    if (isCorrect) {
      return rexLevel == RexRoastLevel.maxRoast
          ? 'Cuối cùng cũng đúng được một câu. Đừng vội mừng, mới là mức khởi động thôi.'
          : 'Chuẩn rồi! Giữ phong độ này cho câu tiếp theo nhé.';
    }
    return rexLevel == RexRoastLevel.maxRoast
        ? 'Chọn ấn tượng đấy... ấn tượng vì lệch hoàn toàn. Đáp án tử tế là "$correctAnswer", nhớ kỹ vào!'
        : 'Chưa chuẩn rồi — đáp án đúng là "$correctAnswer". Lát nữa tôi hỏi lại câu này đấy.';
  }

  static String testOutFail({
    required LingoCharacter character,
    required String missedWord,
    RexRoastLevel rexLevel = RexRoastLevel.moderate,
  }) {
    if (character == LingoCharacter.milo) {
      return 'Tiếc quá, chỉ vấp nhẹ ở từ "$missedWord" thôi. Mình đã đưa từ này vào mục Từ hay sai để bạn ôn lại rồi thử lại nhé!';
    }
    return rexLevel == RexRoastLevel.maxRoast
        ? 'Định học vượt mà vấp ngay từ "$missedWord" à? Ôn lại từ này tử tế đi rồi quay lại đấu tiếp với tôi.'
        : 'Vấp ở từ "$missedWord" nên bài thi vượt tạm dừng nhé. Ôn nhanh từ này xong là thi lại được ngay!';
  }
}
