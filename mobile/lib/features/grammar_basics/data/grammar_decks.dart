/// Single offline A1 fill-in-the-blank grammar practice item.
class GrammarLessonItem {
  final String id;
  final String promptEn;
  final String fullSentenceEn;
  final String meaningVi;
  final String correctOption;
  final String explanationVi;

  const GrammarLessonItem({
    required this.id,
    required this.promptEn,
    required this.fullSentenceEn,
    required this.meaningVi,
    required this.correctOption,
    required this.explanationVi,
  });
}

/// Curated offline A1 grammar deck (reusable across `a/an/the`, `do/does`, `have/has`).
class GrammarDeck {
  final String id;
  final String title;
  final String shortLabel;
  final String cheatSheetTitle;
  final String cheatSheetBody;
  final List<String> options;
  final List<GrammarLessonItem> lessons;

  const GrammarDeck({
    required this.id,
    required this.title,
    required this.shortLabel,
    required this.cheatSheetTitle,
    required this.cheatSheetBody,
    required this.options,
    required this.lessons,
  });
}

/// 14 curated A1 sentences for **`a / an / the`**.
const GrammarDeck kArticlesDeck = GrammarDeck(
  id: 'articles_a_an_the',
  title: 'Mạo từ a / an / the',
  shortLabel: 'a / an / the',
  cheatSheetTitle: 'Mẹo nhớ nhanh "a / an / the" (A1)',
  cheatSheetBody:
      '• a + phụ âm (a book, a coffee)\n'
      '• an + nguyên âm a, e, i, o, u (an apple, an umbrella)\n'
      '• the + vật đã xác định hoặc duy nhất (the sun, the airport)',
  options: ['a', 'an', 'the'],
  lessons: [
    GrammarLessonItem(
      id: 'art_01',
      promptEn: 'I want ___ cup of tea.',
      fullSentenceEn: 'I want a cup of tea.',
      meaningVi: 'Tôi muốn một tách trà.',
      correctOption: 'a',
      explanationVi: '"cup" bắt đầu bằng phụ âm nên dùng "a".',
    ),
    GrammarLessonItem(
      id: 'art_02',
      promptEn: 'She eats ___ apple every morning.',
      fullSentenceEn: 'She eats an apple every morning.',
      meaningVi: 'Cô ấy ăn một quả táo mỗi sáng.',
      correctOption: 'an',
      explanationVi: '"apple" bắt đầu bằng nguyên âm "a" nên dùng "an".',
    ),
    GrammarLessonItem(
      id: 'art_03',
      promptEn: '___ sun is very bright today.',
      fullSentenceEn: 'The sun is very bright today.',
      meaningVi: 'Mặt trời hôm nay rất sáng.',
      correctOption: 'the',
      explanationVi: 'Mặt trời là duy nhất nên luôn dùng "the".',
    ),
    GrammarLessonItem(
      id: 'art_04',
      promptEn: 'He is ___ office worker.',
      fullSentenceEn: 'He is an office worker.',
      meaningVi: 'Anh ấy là một nhân viên văn phòng.',
      correctOption: 'an',
      explanationVi: '"office" bắt đầu bằng nguyên âm "o" nên dùng "an".',
    ),
    GrammarLessonItem(
      id: 'art_05',
      promptEn: 'Please close ___ door.',
      fullSentenceEn: 'Please close the door.',
      meaningVi: 'Làm ơn đóng cánh cửa lại nhé.',
      correctOption: 'the',
      explanationVi: 'Cánh cửa cả hai người đều biết rõ nên dùng "the".',
    ),
    GrammarLessonItem(
      id: 'art_06',
      promptEn: 'We need ___ taxi to the station.',
      fullSentenceEn: 'We need a taxi to the station.',
      meaningVi: 'Chúng tôi cần một chiếc taxi ra ga.',
      correctOption: 'a',
      explanationVi: '"taxi" bắt đầu bằng phụ âm và chưa xác định nên dùng "a".',
    ),
    GrammarLessonItem(
      id: 'art_07',
      promptEn: 'Take ___ umbrella, it may rain.',
      fullSentenceEn: 'Take an umbrella, it may rain.',
      meaningVi: 'Mang theo một chiếc ô nhé, trời có thể mưa.',
      correctOption: 'an',
      explanationVi: '"umbrella" bắt đầu bằng âm nguyên âm nên dùng "an".',
    ),
    GrammarLessonItem(
      id: 'art_08',
      promptEn: 'Where is ___ nearest pharmacy?',
      fullSentenceEn: 'Where is the nearest pharmacy?',
      meaningVi: 'Hiệu thuốc gần nhất ở đâu vậy?',
      correctOption: 'the',
      explanationVi: 'So sánh nhất ("nearest") luôn đi với "the".',
    ),
    GrammarLessonItem(
      id: 'art_09',
      promptEn: 'I have ___ new notebook.',
      fullSentenceEn: 'I have a new notebook.',
      meaningVi: 'Tôi có một quyển sổ mới.',
      correctOption: 'a',
      explanationVi: '"new" bắt đầu bằng phụ âm nên dùng "a".',
    ),
    GrammarLessonItem(
      id: 'art_10',
      promptEn: 'Wait ___ hour for the bus.',
      fullSentenceEn: 'Wait an hour for the bus.',
      meaningVi: 'Đợi một tiếng để bắt xe buýt.',
      correctOption: 'an',
      explanationVi: '"hour" có chữ "h" câm, đọc như nguyên âm nên dùng "an".',
    ),
    GrammarLessonItem(
      id: 'art_11',
      promptEn: '___ coffee on the table is mine.',
      fullSentenceEn: 'The coffee on the table is mine.',
      meaningVi: 'Ly cà phê trên bàn là của tôi.',
      correctOption: 'the',
      explanationVi: 'Ly cà phê đã được xác định rõ ("trên bàn") nên dùng "the".',
    ),
    GrammarLessonItem(
      id: 'art_12',
      promptEn: 'My sister bought ___ orange.',
      fullSentenceEn: 'My sister bought an orange.',
      meaningVi: 'Chị gái tôi mua một quả cam.',
      correctOption: 'an',
      explanationVi: '"orange" bắt đầu bằng nguyên âm "o" nên dùng "an".',
    ),
    GrammarLessonItem(
      id: 'art_13',
      promptEn: 'There is ___ bank near here.',
      fullSentenceEn: 'There is a bank near here.',
      meaningVi: 'Có một ngân hàng ở gần đây.',
      correctOption: 'a',
      explanationVi: 'Nhắc lần đầu với danh từ số ít bắt đầu bằng phụ âm -> "a".',
    ),
    GrammarLessonItem(
      id: 'art_14',
      promptEn: 'Let us meet at ___ airport.',
      fullSentenceEn: 'Let us meet at the airport.',
      meaningVi: 'Chúng ta gặp nhau ở sân bay nhé.',
      correctOption: 'the',
      explanationVi: 'Địa điểm cụ thể hai bên đều biết -> dùng "the".',
    ),
  ],
);

/// 14 curated A1 sentences for **`do / does`**.
const GrammarDeck kDoDoesDeck = GrammarDeck(
  id: 'aux_do_does',
  title: 'Trợ động từ do / does',
  shortLabel: 'do / does',
  cheatSheetTitle: 'Mẹo nhớ nhanh "do / does" (A1)',
  cheatSheetBody:
      '• I / You / We / They → do (phủ định: do not / don\'t)\n'
      '• He / She / It / 1 người → does (phủ định: does not / doesn\'t)\n'
      '• Sau do / does, động từ chính giữ nguyên mẫu!',
  options: ['do', 'does'],
  lessons: [
    GrammarLessonItem(
      id: 'dd_01',
      promptEn: '___ you like Vietnamese coffee?',
      fullSentenceEn: 'Do you like Vietnamese coffee?',
      meaningVi: 'Bạn có thích cà phê Việt Nam không?',
      correctOption: 'do',
      explanationVi: 'Chủ ngữ "you" luôn đi với "do".',
    ),
    GrammarLessonItem(
      id: 'dd_02',
      promptEn: '___ she work near here?',
      fullSentenceEn: 'Does she work near here?',
      meaningVi: 'Cô ấy có làm việc gần đây không?',
      correctOption: 'does',
      explanationVi: 'Chủ ngữ số ít "she" luôn đi với "does".',
    ),
    GrammarLessonItem(
      id: 'dd_03',
      promptEn: 'I ___ not eat spicy food.',
      fullSentenceEn: 'I do not eat spicy food.',
      meaningVi: 'Tôi không ăn đồ cay.',
      correctOption: 'do',
      explanationVi: 'Chủ ngữ "I" dùng "do not".',
    ),
    GrammarLessonItem(
      id: 'dd_04',
      promptEn: 'He ___ not drink milk.',
      fullSentenceEn: 'He does not drink milk.',
      meaningVi: 'Anh ấy không uống sữa.',
      correctOption: 'does',
      explanationVi: 'Chủ ngữ số ít "He" dùng "does not".',
    ),
    GrammarLessonItem(
      id: 'dd_05',
      promptEn: '___ they live in Da Nang?',
      fullSentenceEn: 'Do they live in Da Nang?',
      meaningVi: 'Họ có sống ở Đà Nẵng không?',
      correctOption: 'do',
      explanationVi: 'Chủ ngữ số nhiều "they" dùng "do".',
    ),
    GrammarLessonItem(
      id: 'dd_06',
      promptEn: 'What time ___ the shop open?',
      fullSentenceEn: 'What time does the shop open?',
      meaningVi: 'Cửa hàng mở cửa lúc mấy giờ?',
      correctOption: 'does',
      explanationVi: '"the shop" là số ít nên dùng "does".',
    ),
    GrammarLessonItem(
      id: 'dd_07',
      promptEn: 'We ___ not have class today.',
      fullSentenceEn: 'We do not have class today.',
      meaningVi: 'Hôm nay chúng tôi không có lớp học.',
      correctOption: 'do',
      explanationVi: 'Chủ ngữ "We" đi với "do".',
    ),
    GrammarLessonItem(
      id: 'dd_08',
      promptEn: '___ your brother speak English?',
      fullSentenceEn: 'Does your brother speak English?',
      meaningVi: 'Anh trai bạn có nói tiếng Anh không?',
      correctOption: 'does',
      explanationVi: '"your brother" là 1 người nên dùng "does".',
    ),
    GrammarLessonItem(
      id: 'dd_09',
      promptEn: 'Where ___ you buy fresh fruit?',
      fullSentenceEn: 'Where do you buy fresh fruit?',
      meaningVi: 'Bạn mua trái cây tươi ở đâu?',
      correctOption: 'do',
      explanationVi: 'Câu hỏi với "you" dùng "do".',
    ),
    GrammarLessonItem(
      id: 'dd_10',
      promptEn: 'It ___ not rain much in winter.',
      fullSentenceEn: 'It does not rain much in winter.',
      meaningVi: 'Mùa đông trời không mưa nhiều.',
      correctOption: 'does',
      explanationVi: 'Chủ ngữ "It" luôn đi với "does".',
    ),
    GrammarLessonItem(
      id: 'dd_11',
      promptEn: '___ we need a reservation?',
      fullSentenceEn: 'Do we need a reservation?',
      meaningVi: 'Chúng ta có cần đặt bàn trước không?',
      correctOption: 'do',
      explanationVi: 'Chủ ngữ "we" luôn đi với "do".',
    ),
    GrammarLessonItem(
      id: 'dd_12',
      promptEn: 'How much ___ this shirt cost?',
      fullSentenceEn: 'How much does this shirt cost?',
      meaningVi: 'Chiếc áo này giá bao nhiêu?',
      correctOption: 'does',
      explanationVi: '"this shirt" là số ít nên dùng "does".',
    ),
    GrammarLessonItem(
      id: 'dd_13',
      promptEn: 'My friends ___ not work on Sunday.',
      fullSentenceEn: 'My friends do not work on Sunday.',
      meaningVi: 'Bạn bè tôi không làm việc vào Chủ nhật.',
      correctOption: 'do',
      explanationVi: '"My friends" là số nhiều nên dùng "do".',
    ),
    GrammarLessonItem(
      id: 'dd_14',
      promptEn: '___ Lan enjoy morning walks?',
      fullSentenceEn: 'Does Lan enjoy morning walks?',
      meaningVi: 'Lan có thích đi bộ buổi sáng không?',
      correctOption: 'does',
      explanationVi: 'Tên riêng 1 người ("Lan") dùng "does".',
    ),
  ],
);

/// 14 curated A1 sentences for **`have / has`**.
const GrammarDeck kHaveHasDeck = GrammarDeck(
  id: 'verb_have_has',
  title: 'Động từ have / has',
  shortLabel: 'have / has',
  cheatSheetTitle: 'Mẹo nhớ nhanh "have / has" (A1)',
  cheatSheetBody:
      '• I / You / We / They → have (có)\n'
      '• He / She / It / 1 người → has (có)\n'
      '• Lưu ý: sau "do/does" luôn dùng "have" nguyên mẫu.',
  options: ['have', 'has'],
  lessons: [
    GrammarLessonItem(
      id: 'hh_01',
      promptEn: 'I ___ two younger sisters.',
      fullSentenceEn: 'I have two younger sisters.',
      meaningVi: 'Tôi có hai người em gái.',
      correctOption: 'have',
      explanationVi: 'Chủ ngữ "I" luôn đi với "have".',
    ),
    GrammarLessonItem(
      id: 'hh_02',
      promptEn: 'She ___ a warm smile.',
      fullSentenceEn: 'She has a warm smile.',
      meaningVi: 'Cô ấy có nụ cười ấm áp.',
      correctOption: 'has',
      explanationVi: 'Chủ ngữ số ít "She" đi với "has".',
    ),
    GrammarLessonItem(
      id: 'hh_03',
      promptEn: 'We ___ a meeting at nine.',
      fullSentenceEn: 'We have a meeting at nine.',
      meaningVi: 'Chúng tôi có cuộc họp lúc 9 giờ.',
      correctOption: 'have',
      explanationVi: 'Chủ ngữ "We" đi với "have".',
    ),
    GrammarLessonItem(
      id: 'hh_04',
      promptEn: 'He ___ a new motorbike.',
      fullSentenceEn: 'He has a new motorbike.',
      meaningVi: 'Anh ấy có một chiếc xe máy mới.',
      correctOption: 'has',
      explanationVi: 'Chủ ngữ số ít "He" đi với "has".',
    ),
    GrammarLessonItem(
      id: 'hh_05',
      promptEn: 'They ___ a small garden at home.',
      fullSentenceEn: 'They have a small garden at home.',
      meaningVi: 'Họ có một khu vườn nhỏ ở nhà.',
      correctOption: 'have',
      explanationVi: 'Chủ ngữ số nhiều "They" dùng "have".',
    ),
    GrammarLessonItem(
      id: 'hh_06',
      promptEn: 'This hotel ___ free Wi-Fi.',
      fullSentenceEn: 'This hotel has free Wi-Fi.',
      meaningVi: 'Khách sạn này có Wi-Fi miễn phí.',
      correctOption: 'has',
      explanationVi: '"This hotel" là số ít nên dùng "has".',
    ),
    GrammarLessonItem(
      id: 'hh_07',
      promptEn: 'You ___ a very clear voice.',
      fullSentenceEn: 'You have a very clear voice.',
      meaningVi: 'Bạn có giọng nói rất rõ ràng.',
      correctOption: 'have',
      explanationVi: 'Chủ ngữ "You" luôn đi với "have".',
    ),
    GrammarLessonItem(
      id: 'hh_08',
      promptEn: 'My father ___ a small coffee shop.',
      fullSentenceEn: 'My father has a small coffee shop.',
      meaningVi: 'Bố tôi có một quán cà phê nhỏ.',
      correctOption: 'has',
      explanationVi: '"My father" là 1 người nên dùng "has".',
    ),
    GrammarLessonItem(
      id: 'hh_09',
      promptEn: 'I ___ breakfast at seven.',
      fullSentenceEn: 'I have breakfast at seven.',
      meaningVi: 'Tôi ăn sáng lúc 7 giờ.',
      correctOption: 'have',
      explanationVi: 'Cụm "have breakfast" với chủ ngữ "I" dùng "have".',
    ),
    GrammarLessonItem(
      id: 'hh_10',
      promptEn: 'The room ___ two big windows.',
      fullSentenceEn: 'The room has two big windows.',
      meaningVi: 'Căn phòng có hai cửa sổ lớn.',
      correctOption: 'has',
      explanationVi: '"The room" là số ít nên dùng "has".',
    ),
    GrammarLessonItem(
      id: 'hh_11',
      promptEn: 'We ___ enough time to practice.',
      fullSentenceEn: 'We have enough time to practice.',
      meaningVi: 'Chúng ta có đủ thời gian để luyện tập.',
      correctOption: 'have',
      explanationVi: 'Chủ ngữ "We" luôn đi với "have".',
    ),
    GrammarLessonItem(
      id: 'hh_12',
      promptEn: 'Minh ___ an English class tonight.',
      fullSentenceEn: 'Minh has an English class tonight.',
      meaningVi: 'Minh có một lớp tiếng Anh tối nay.',
      correctOption: 'has',
      explanationVi: 'Tên riêng 1 người ("Minh") dùng "has".',
    ),
    GrammarLessonItem(
      id: 'hh_13',
      promptEn: 'My parents ___ a quiet house.',
      fullSentenceEn: 'My parents have a quiet house.',
      meaningVi: 'Bố mẹ tôi có một ngôi nhà yên tĩnh.',
      correctOption: 'have',
      explanationVi: '"My parents" là số nhiều nên dùng "have".',
    ),
    GrammarLessonItem(
      id: 'hh_14',
      promptEn: 'It ___ a nice view of the river.',
      fullSentenceEn: 'It has a nice view of the river.',
      meaningVi: 'Nơi đó có góc nhìn đẹp ra sông.',
      correctOption: 'has',
      explanationVi: 'Chủ ngữ "It" luôn đi với "has".',
    ),
  ],
);

const List<GrammarDeck> kExtraGrammarDecks = [
  kArticlesDeck,
  kDoDoesDeck,
  kHaveHasDeck,
];
