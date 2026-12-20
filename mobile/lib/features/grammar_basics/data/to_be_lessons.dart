/// Question style for A1 `to be` (`am / is / are`) practice.
enum ToBeQuestionType {
  /// Tap one of three large buttons `[am]`, `[is]`, `[are]` to fill `___`.
  fillBlank,

  /// Tap shuffled word tiles to arrange a short `to be` sentence.
  arrangeSentence,
}

/// Single offline A1 `to be` practice item.
class ToBeLessonItem {
  final String id;
  final ToBeQuestionType type;

  /// Sentence with `___` blank for [ToBeQuestionType.fillBlank], or the full
  /// sentence for [ToBeQuestionType.arrangeSentence].
  final String promptEn;

  /// Complete English sentence pronounced when answered correctly.
  final String fullSentenceEn;

  /// Natural Vietnamese meaning.
  final String meaningVi;

  /// Expected choice (`am`, `is`, or `are`) for `fillBlank` questions.
  final String correctBe;

  /// Short 1-line Vietnamese hint shown when the learner chooses incorrectly.
  final String explanationVi;

  const ToBeLessonItem({
    required this.id,
    required this.type,
    required this.promptEn,
    required this.fullSentenceEn,
    required this.meaningVi,
    required this.correctBe,
    required this.explanationVi,
  });
}

/// 28 curated, distinct A1 `to be` (`am / is / are`) practice items designed
/// for Vietnamese adult beginners (affirmative, negative `not`, and questions).
const List<ToBeLessonItem> kToBeLessons = [
  ToBeLessonItem(
    id: 'tb_01',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'I ___ from Vietnam.',
    fullSentenceEn: 'I am from Vietnam.',
    meaningVi: 'Tôi đến từ Việt Nam.',
    correctBe: 'am',
    explanationVi: 'Chủ ngữ "I" luôn đi với "am".',
  ),
  ToBeLessonItem(
    id: 'tb_02',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'She ___ a nurse.',
    fullSentenceEn: 'She is a nurse.',
    meaningVi: 'Cô ấy là y tá.',
    correctBe: 'is',
    explanationVi: 'Chủ ngữ số ít "She" đi với "is".',
  ),
  ToBeLessonItem(
    id: 'tb_03',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'I am very happy today.',
    fullSentenceEn: 'I am very happy today.',
    meaningVi: 'Hôm nay tôi rất vui.',
    correctBe: 'am',
    explanationVi: 'Câu khẳng định: I + am + tính từ.',
  ),
  ToBeLessonItem(
    id: 'tb_04',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'They ___ my colleagues.',
    fullSentenceEn: 'They are my colleagues.',
    meaningVi: 'Họ là đồng nghiệp của tôi.',
    correctBe: 'are',
    explanationVi: 'Chủ ngữ số nhiều "They" luôn đi với "are".',
  ),
  ToBeLessonItem(
    id: 'tb_05',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'He ___ tired after work.',
    fullSentenceEn: 'He is tired after work.',
    meaningVi: 'Anh ấy mệt sau giờ làm.',
    correctBe: 'is',
    explanationVi: 'Chủ ngữ số ít "He" đi với "is".',
  ),
  ToBeLessonItem(
    id: 'tb_06',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'You are my good friend.',
    fullSentenceEn: 'You are my good friend.',
    meaningVi: 'Bạn là người bạn tốt của tôi.',
    correctBe: 'are',
    explanationVi: 'Chủ ngữ "You" luôn đi với "are".',
  ),
  ToBeLessonItem(
    id: 'tb_07',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'We ___ ready for lunch.',
    fullSentenceEn: 'We are ready for lunch.',
    meaningVi: 'Chúng tôi đã sẵn sàng ăn trưa.',
    correctBe: 'are',
    explanationVi: 'Chủ ngữ số nhiều "We" đi với "are".',
  ),
  ToBeLessonItem(
    id: 'tb_08',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'It ___ hot in summer.',
    fullSentenceEn: 'It is hot in summer.',
    meaningVi: 'Trời nóng vào mùa hè.',
    correctBe: 'is',
    explanationVi: 'Chủ ngữ "It" luôn đi với "is".',
  ),
  ToBeLessonItem(
    id: 'tb_09',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'She is not at home.',
    fullSentenceEn: 'She is not at home.',
    meaningVi: 'Cô ấy không có ở nhà.',
    correctBe: 'is',
    explanationVi: 'Câu phủ định: thêm "not" ngay sau "is".',
  ),
  ToBeLessonItem(
    id: 'tb_10',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'You ___ very kind.',
    fullSentenceEn: 'You are very kind.',
    meaningVi: 'Bạn thật tốt bụng.',
    correctBe: 'are',
    explanationVi: 'Chủ ngữ "You" luôn đi với "are".',
  ),
  ToBeLessonItem(
    id: 'tb_11',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'I ___ not hungry now.',
    fullSentenceEn: 'I am not hungry now.',
    meaningVi: 'Bây giờ tôi không đói.',
    correctBe: 'am',
    explanationVi: 'Phủ định với "I" dùng "I am not".',
  ),
  ToBeLessonItem(
    id: 'tb_12',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'Are you free this evening?',
    fullSentenceEn: 'Are you free this evening?',
    meaningVi: 'Tối nay bạn có rảnh không?',
    correctBe: 'are',
    explanationVi: 'Câu hỏi đảo "Are" lên trước "you".',
  ),
  ToBeLessonItem(
    id: 'tb_13',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'My coffee ___ still warm.',
    fullSentenceEn: 'My coffee is still warm.',
    meaningVi: 'Cà phê của tôi vẫn còn ấm.',
    correctBe: 'is',
    explanationVi: '"My coffee" là danh từ số ít nên dùng "is".',
  ),
  ToBeLessonItem(
    id: 'tb_14',
    type: ToBeQuestionType.fillBlank,
    promptEn: '___ you a student?',
    fullSentenceEn: 'Are you a student?',
    meaningVi: 'Bạn có phải là sinh viên không?',
    correctBe: 'are',
    explanationVi: 'Câu hỏi với "you" đảo "Are" lên đầu câu.',
  ),
  ToBeLessonItem(
    id: 'tb_15',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'He is an office worker.',
    fullSentenceEn: 'He is an office worker.',
    meaningVi: 'Anh ấy là nhân viên văn phòng.',
    correctBe: 'is',
    explanationVi: 'Câu khẳng định: He + is + nghề nghiệp.',
  ),
  ToBeLessonItem(
    id: 'tb_16',
    type: ToBeQuestionType.fillBlank,
    promptEn: '___ he your brother?',
    fullSentenceEn: 'Is he your brother?',
    meaningVi: 'Anh ấy có phải anh trai bạn không?',
    correctBe: 'is',
    explanationVi: 'Câu hỏi với "he" đảo "Is" lên đầu câu.',
  ),
  ToBeLessonItem(
    id: 'tb_17',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'We ___ not late today.',
    fullSentenceEn: 'We are not late today.',
    meaningVi: 'Hôm nay chúng tôi không bị trễ.',
    correctBe: 'are',
    explanationVi: 'Phủ định với "We" dùng "We are not".',
  ),
  ToBeLessonItem(
    id: 'tb_18',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'We are in Hanoi now.',
    fullSentenceEn: 'We are in Hanoi now.',
    meaningVi: 'Bây giờ chúng tôi đang ở Hà Nội.',
    correctBe: 'are',
    explanationVi: 'Chủ ngữ "We" đi với "are" chỉ vị trí.',
  ),
  ToBeLessonItem(
    id: 'tb_19',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'The market ___ near my house.',
    fullSentenceEn: 'The market is near my house.',
    meaningVi: 'Chợ ở gần nhà tôi.',
    correctBe: 'is',
    explanationVi: '"The market" là danh từ số ít nên dùng "is".',
  ),
  ToBeLessonItem(
    id: 'tb_20',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'These apples ___ fresh and sweet.',
    fullSentenceEn: 'These apples are fresh and sweet.',
    meaningVi: 'Những quả táo này tươi và ngọt.',
    correctBe: 'are',
    explanationVi: '"These apples" là số nhiều nên dùng "are".',
  ),
  ToBeLessonItem(
    id: 'tb_21',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'Is this your new phone?',
    fullSentenceEn: 'Is this your new phone?',
    meaningVi: 'Đây có phải điện thoại mới của bạn không?',
    correctBe: 'is',
    explanationVi: 'Câu hỏi số ít đảo "Is" lên trước "this".',
  ),
  ToBeLessonItem(
    id: 'tb_22',
    type: ToBeQuestionType.fillBlank,
    promptEn: '___ I in the right room?',
    fullSentenceEn: 'Am I in the right room?',
    meaningVi: 'Tôi vào đúng phòng chưa?',
    correctBe: 'am',
    explanationVi: 'Câu hỏi với "I" đảo "Am" lên đầu câu.',
  ),
  ToBeLessonItem(
    id: 'tb_23',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'My parents ___ very supportive.',
    fullSentenceEn: 'My parents are very supportive.',
    meaningVi: 'Bố mẹ tôi rất ủng hộ tôi.',
    correctBe: 'are',
    explanationVi: '"My parents" (bố mẹ) là số nhiều nên dùng "are".',
  ),
  ToBeLessonItem(
    id: 'tb_24',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'They are not busy today.',
    fullSentenceEn: 'They are not busy today.',
    meaningVi: 'Hôm nay họ không bận.',
    correctBe: 'are',
    explanationVi: 'Câu phủ định số nhiều: They + are + not.',
  ),
  ToBeLessonItem(
    id: 'tb_25',
    type: ToBeQuestionType.fillBlank,
    promptEn: 'This tea ___ not too sweet.',
    fullSentenceEn: 'This tea is not too sweet.',
    meaningVi: 'Trà này không quá ngọt.',
    correctBe: 'is',
    explanationVi: '"This tea" là danh từ không đếm được nên dùng "is".',
  ),
  ToBeLessonItem(
    id: 'tb_26',
    type: ToBeQuestionType.fillBlank,
    promptEn: '___ they at the airport?',
    fullSentenceEn: 'Are they at the airport?',
    meaningVi: 'Họ đang ở sân bay phải không?',
    correctBe: 'are',
    explanationVi: 'Câu hỏi với "they" đảo "Are" lên đầu câu.',
  ),
  ToBeLessonItem(
    id: 'tb_27',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'It is a sunny morning.',
    fullSentenceEn: 'It is a sunny morning.',
    meaningVi: 'Đó là một buổi sáng nắng đẹp.',
    correctBe: 'is',
    explanationVi: 'Chủ ngữ "It" đi với "is" để tả thời tiết.',
  ),
  ToBeLessonItem(
    id: 'tb_28',
    type: ToBeQuestionType.arrangeSentence,
    promptEn: 'I am ready to learn.',
    fullSentenceEn: 'I am ready to learn.',
    meaningVi: 'Tôi đã sẵn sàng học rồi.',
    correctBe: 'am',
    explanationVi: 'Chủ ngữ "I" luôn đi cùng "am".',
  ),
];
