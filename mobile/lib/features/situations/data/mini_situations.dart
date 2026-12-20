import 'package:flutter/material.dart';

import '../../vocabulary/domain/vocab_srs.dart';

/// One turn inside a bilingual `Mini Situation` sample dialogue.
class SituationLine {
  final String speaker;
  final bool isLearner;
  final String en;
  final String vi;
  final String? tipVi;

  const SituationLine({
    required this.speaker,
    required this.isLearner,
    required this.en,
    required this.vi,
    this.tipVi,
  });
}

/// Offline A1–A2 everyday situation dialogue tailored for Vietnamese adults.
class MiniSituation {
  final String id;
  final String titleVi;
  final String subtitleVi;
  final IconData icon;
  final List<String> keyWords;
  final List<SituationLine> lines;

  const MiniSituation({
    required this.id,
    required this.titleVi,
    required this.subtitleVi,
    required this.icon,
    required this.keyWords,
    required this.lines,
  });

  /// Converts [keyWords] into lightweight [VocabItem] seeds so `AiCallScreen`
  /// weaves this scenario's vocabulary into `Learning Mode`.
  List<VocabItem> toSeedWords() => [
        for (var i = 0; i < keyWords.length; i++)
          VocabItem(
            id: 'sit_${id}_$i',
            word: keyWords[i],
            phoneticIpa: '',
            partOfSpeech: 'phrase',
            meaningVi: titleVi,
            exampleSentence: lines.isNotEmpty ? lines.first.en : keyWords[i],
            exampleTranslationVi:
                lines.isNotEmpty ? lines.first.vi : titleVi,
            topic: id,
            dayIndex: 1,
          ),
      ];
}

/// 6 core offline A1–A2 situations for Vietnamese adult learners.
const List<MiniSituation> kMiniSituations = [
  MiniSituation(
    id: 'coffee_order',
    titleVi: 'Gọi cà phê',
    subtitleVi: 'Gọi đồ uống, ít đường/ít đá và thanh toán nhanh',
    icon: Icons.coffee_rounded,
    keyWords: ['iced coffee', 'less sugar', 'take away'],
    lines: [
      SituationLine(
        speaker: 'Nhân viên',
        isLearner: false,
        en: 'Good morning! What can I get for you today?',
        vi: 'Chào buổi sáng! Hôm nay bạn muốn gọi món gì ạ?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Hi! Can I have one iced milk coffee, please?',
        vi: 'Chào bạn! Cho mình một ly cà phê sữa đá nhé.',
        tipVi: 'Mẹo: "Can I have ... please?" lịch sự và dùng được mọi quán.',
      ),
      SituationLine(
        speaker: 'Nhân viên',
        isLearner: false,
        en: 'Sure! Would you like normal sugar or less sugar?',
        vi: 'Dạ được! Bạn muốn đường bình thường hay ít đường ạ?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Less sugar and less ice, please. For take away.',
        vi: 'Ít đường và ít đá nhé. Mình mang đi.',
      ),
      SituationLine(
        speaker: 'Nhân viên',
        isLearner: false,
        en: 'That is thirty-five thousand dong. Please wait a minute.',
        vi: 'Của bạn hết 35 nghìn đồng. Vui lòng đợi một phút nhé.',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Here you go. Thank you very much!',
        vi: 'Của bạn đây. Cảm ơn bạn rất nhiều!',
      ),
    ],
  ),
  MiniSituation(
    id: 'self_intro',
    titleVi: 'Giới thiệu bản thân',
    subtitleVi: 'Chào hỏi, tên, nơi sống và công việc hàng ngày',
    icon: Icons.waving_hand_rounded,
    keyWords: ['nice to meet you', 'live in', 'work as'],
    lines: [
      SituationLine(
        speaker: 'Bạn mới',
        isLearner: false,
        en: 'Hello! I am David. Nice to meet you.',
        vi: 'Xin chào! Mình là David. Rất vui được gặp bạn.',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Hi David! My name is Minh. Nice to meet you too.',
        vi: 'Chào David! Mình tên là Minh. Rất vui được gặp bạn.',
      ),
      SituationLine(
        speaker: 'Bạn mới',
        isLearner: false,
        en: 'Where are you from, Minh?',
        vi: 'Minh đến từ đâu vậy?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'I am from Vietnam. I live in Ho Chi Minh City.',
        vi: 'Mình đến từ Việt Nam. Mình sống ở TP. Hồ Chí Minh.',
        tipVi: 'Mẹo: Dùng "I am from..." (quê quán) và "I live in..." (nơi ở).',
      ),
      SituationLine(
        speaker: 'Bạn mới',
        isLearner: false,
        en: 'What do you do for work?',
        vi: 'Bạn đang làm công việc gì?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'I work in an office. I am learning English every day.',
        vi: 'Mình làm việc văn phòng. Mình đang học tiếng Anh mỗi ngày.',
      ),
    ],
  ),
  MiniSituation(
    id: 'asking_directions',
    titleVi: 'Hỏi đường',
    subtitleVi: 'Hỏi đường đi bộ, rẽ trái/phải và khoảng cách',
    icon: Icons.directions_walk_rounded,
    keyWords: ['excuse me', 'go straight', 'turn left'],
    lines: [
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Excuse me, where is the nearest bus stop?',
        vi: 'Xin lỗi, trạm xe buýt gần nhất ở đâu ạ?',
        tipVi: 'Mẹo: Luôn mở đầu lịch sự bằng "Excuse me".',
      ),
      SituationLine(
        speaker: 'Người địa phương',
        isLearner: false,
        en: 'Go straight for two minutes, then turn left.',
        vi: 'Bạn đi thẳng 2 phút rồi rẽ trái nhé.',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Is it next to the pharmacy?',
        vi: 'Nó ở cạnh hiệu thuốc phải không ạ?',
      ),
      SituationLine(
        speaker: 'Người địa phương',
        isLearner: false,
        en: 'Yes, right across from the bank. You cannot miss it.',
        vi: 'Đúng rồi, ngay đối diện ngân hàng. Bạn sẽ thấy ngay.',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Thank you so much for your help!',
        vi: 'Cảm ơn bạn rất nhiều vì đã giúp đỡ!',
      ),
    ],
  ),
  MiniSituation(
    id: 'shopping_bargain',
    titleVi: 'Mua sắm trả giá',
    subtitleVi: 'Hỏi giá, thử cỡ và hỏi giảm giá nhẹ nhàng',
    icon: Icons.shopping_bag_rounded,
    keyWords: ['how much', 'discount', 'medium size'],
    lines: [
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Excuse me, how much is this jacket?',
        vi: 'Xin lỗi, chiếc áo khoác này giá bao nhiêu ạ?',
      ),
      SituationLine(
        speaker: 'Người bán',
        isLearner: false,
        en: 'It is four hundred thousand dong. Would you like to try it?',
        vi: 'Áo này 400 nghìn đồng ạ. Bạn có muốn thử không?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Yes, do you have a medium size in blue?',
        vi: 'Có ạ, bạn có cỡ M màu xanh dương không?',
      ),
      SituationLine(
        speaker: 'Người bán',
        isLearner: false,
        en: 'Here is a medium. It looks very good on you!',
        vi: 'Cỡ M đây ạ. Bạn mặc trông rất hợp luôn!',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Can you give me a small discount, please?',
        vi: 'Bạn giảm giá một chút cho mình được không?',
        tipVi: 'Mẹo: "a small discount" nhẹ nhàng và thân thiện hơn nói thẳng "too expensive".',
      ),
      SituationLine(
        speaker: 'Người bán',
        isLearner: false,
        en: 'Okay, three hundred fifty thousand for you!',
        vi: 'Được rồi, để bạn 350 nghìn nhé!',
      ),
    ],
  ),
  MiniSituation(
    id: 'restaurant_order',
    titleVi: 'Gọi món nhà hàng',
    subtitleVi: 'Chọn bàn, gọi món chính, nước uống và tính tiền',
    icon: Icons.restaurant_rounded,
    keyWords: ['menu', 'recommend', 'the bill'],
    lines: [
      SituationLine(
        speaker: 'Phục vụ',
        isLearner: false,
        en: 'Welcome! A table for two?',
        vi: 'Chào mừng quý khách! Bàn cho hai người phải không ạ?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Yes, please. Could we see the menu?',
        vi: 'Vâng ạ. Cho chúng tôi xem thực đơn nhé.',
      ),
      SituationLine(
        speaker: 'Phục vụ',
        isLearner: false,
        en: 'Here you are. Are you ready to order?',
        vi: 'Thực đơn đây ạ. Quý khách đã sẵn sàng gọi món chưa?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'What do you recommend? We want something light.',
        vi: 'Bạn gợi ý món nào ngon? Chúng tôi muốn ăn món nhẹ nhàng.',
      ),
      SituationLine(
        speaker: 'Phục vụ',
        isLearner: false,
        en: 'Our grilled chicken salad is very popular today.',
        vi: 'Món salad gà nướng hôm nay rất được ưa chuộng ạ.',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Great! We will have that and two glasses of water.',
        vi: 'Tuyệt vời! Cho chúng tôi món đó và hai ly nước lọc nhé.',
        tipVi: 'Mẹo: Khi tính tiền, chỉ cần nói ngắn gọn: "Can I have the bill, please?"',
      ),
    ],
  ),
  MiniSituation(
    id: 'basic_interview',
    titleVi: 'Phỏng vấn xin việc cơ bản',
    subtitleVi: 'Giới thiệu kinh nghiệm, điểm mạnh và lý do ứng tuyển',
    icon: Icons.work_outline_rounded,
    keyWords: ['experience', 'teamwork', 'learn fast'],
    lines: [
      SituationLine(
        speaker: 'Nhà tuyển dụng',
        isLearner: false,
        en: 'Good afternoon! Please tell me a little about yourself.',
        vi: 'Chào buổi chiều! Bạn hãy giới thiệu ngắn về bản thân nhé.',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'Thank you for having me. I have three years of work experience.',
        vi: 'Cảm ơn anh/chị đã mời phỏng vấn. Tôi có 3 năm kinh nghiệm làm việc.',
      ),
      SituationLine(
        speaker: 'Nhà tuyển dụng',
        isLearner: false,
        en: 'What is your biggest strength at work?',
        vi: 'Điểm mạnh lớn nhất của bạn trong công việc là gì?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'I am careful, patient, and good at teamwork.',
        vi: 'Tôi cẩn thận, kiên nhẫn và làm việc nhóm tốt.',
        tipVi: 'Mẹo: Chọn 2–3 tính từ đơn giản, dễ nhớ (careful, patient, reliable).',
      ),
      SituationLine(
        speaker: 'Nhà tuyển dụng',
        isLearner: false,
        en: 'Why do you want to join our company?',
        vi: 'Tại sao bạn muốn gia nhập công ty chúng tôi?',
      ),
      SituationLine(
        speaker: 'Bạn',
        isLearner: true,
        en: 'I like your team culture and I learn fast.',
        vi: 'Tôi thích văn hóa đội nhóm ở đây và tôi học hỏi nhanh.',
      ),
    ],
  ),
];
