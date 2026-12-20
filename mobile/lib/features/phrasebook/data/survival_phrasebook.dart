/// Curated 60 real-world Quick Survival Phrases ("Sổ tay câu sinh tồn bấm-là-nói")
/// organized into 6 practical adult situations (10 phrases each, 100% offline).
class SurvivalPhrase {
  final String id;
  final String categoryKey;
  final String english;
  final String ipa;
  final String vietnamese;

  const SurvivalPhrase({
    required this.id,
    required this.categoryKey,
    required this.english,
    required this.ipa,
    required this.vietnamese,
  });
}

const Map<String, String> kSurvivalCategoryLabels = {
  'cafe_food': 'Gọi món & Cà phê',
  'directions': 'Hỏi đường & Di chuyển',
  'airport_hotel': 'Sân bay & Khách sạn',
  'shopping': 'Mua sắm & Thanh toán',
  'office_partner': 'Công sở & Đối tác',
  'help_emergency': 'Nhờ giúp đỡ & Khẩn cấp',
};

const List<SurvivalPhrase> kSurvivalPhrases = [
  // 1. Gọi món & Cà phê (10)
  SurvivalPhrase(id: 'cf_01', categoryKey: 'cafe_food', english: 'Could I have an iced coffee, please?', ipa: '/kʊd aɪ hæv ən aɪst ˈkɒfi pliːz/', vietnamese: 'Cho tôi một ly cà phê đá nhé.'),
  SurvivalPhrase(id: 'cf_02', categoryKey: 'cafe_food', english: 'Less sugar and less ice, please.', ipa: '/les ˈʃʊɡər ænd les aɪs pliːz/', vietnamese: 'Ít đường và ít đá nhé.'),
  SurvivalPhrase(id: 'cf_03', categoryKey: 'cafe_food', english: 'Can I see the menu, please?', ipa: '/kæn aɪ siː ðə ˈmenjuː pliːz/', vietnamese: 'Cho tôi xem thực đơn được không?'),
  SurvivalPhrase(id: 'cf_04', categoryKey: 'cafe_food', english: 'What do you recommend here?', ipa: '/wɒt duː juː ˌrekəˈmend hɪə/', vietnamese: 'Ở đây bạn gợi ý món nào ngon?'),
  SurvivalPhrase(id: 'cf_05', categoryKey: 'cafe_food', english: 'I am allergic to peanuts.', ipa: '/aɪ æm əˈlɜːdʒɪk tuː ˈpiːnʌts/', vietnamese: 'Tôi bị dị ứng với đậu phộng.'),
  SurvivalPhrase(id: 'cf_06', categoryKey: 'cafe_food', english: 'Not too spicy, please.', ipa: '/nɒt tuː ˈspaɪsi pliːz/', vietnamese: 'Đừng cay quá nhé.'),
  SurvivalPhrase(id: 'cf_07', categoryKey: 'cafe_food', english: 'Could we have the bill, please?', ipa: '/kʊd wiː hæv ðə bɪl pliːz/', vietnamese: 'Cho chúng tôi tính tiền nhé.'),
  SurvivalPhrase(id: 'cf_08', categoryKey: 'cafe_food', english: 'Is this for here or to go?', ipa: '/ɪz ðɪs fɔː hɪər ɔː tuː ɡəʊ/', vietnamese: 'Dùng tại chỗ hay mang đi?'),
  SurvivalPhrase(id: 'cf_09', categoryKey: 'cafe_food', english: 'I would like a bottle of water.', ipa: '/aɪ wʊd laɪk ə ˈbɒtl əv ˈwɔːtə/', vietnamese: 'Tôi muốn gọi một chai nước suối.'),
  SurvivalPhrase(id: 'cf_10', categoryKey: 'cafe_food', english: 'The food was delicious, thank you!', ipa: '/ðə fuːd wɒz dɪˈlɪʃəs θæŋk juː/', vietnamese: 'Đồ ăn rất ngon, cảm ơn bạn!'),

  // 2. Hỏi đường & Di chuyển (10)
  SurvivalPhrase(id: 'dr_01', categoryKey: 'directions', english: 'Excuse me, how do I get to the station?', ipa: '/ɪkˈskjuːz miː haʊ duː aɪ ɡet tuː ðə ˈsteɪʃən/', vietnamese: 'Xin lỗi, cho hỏi đi tới nhà ga thế nào ạ?'),
  SurvivalPhrase(id: 'dr_02', categoryKey: 'directions', english: 'Is it far from here?', ipa: '/ɪz ɪt fɑː frɒm hɪə/', vietnamese: 'Từ đây đến đó có xa không?'),
  SurvivalPhrase(id: 'dr_03', categoryKey: 'directions', english: 'Can I walk there in ten minutes?', ipa: '/kæn aɪ wɔːk ðeər ɪn ten ˈmɪnɪts/', vietnamese: 'Tôi có thể đi bộ tới đó trong 10 phút không?'),
  SurvivalPhrase(id: 'dr_04', categoryKey: 'directions', english: 'Please take me to this address.', ipa: '/pliːz teɪk miː tuː ðɪs əˈdres/', vietnamese: 'Làm ơn chở tôi đến địa chỉ này.'),
  SurvivalPhrase(id: 'dr_05', categoryKey: 'directions', english: 'Please stop right here.', ipa: '/pliːz stɒp raɪt hɪə/', vietnamese: 'Làm ơn dừng ngay chỗ này ạ.'),
  SurvivalPhrase(id: 'dr_06', categoryKey: 'directions', english: 'Where is the nearest restroom?', ipa: '/weər ɪz ðə ˈnɪərɪst ˈrestruːm/', vietnamese: 'Nhà vệ sinh gần nhất ở đâu ạ?'),
  SurvivalPhrase(id: 'dr_07', categoryKey: 'directions', english: 'Which bus goes to the city center?', ipa: '/wɪtʃ bʌs ɡəʊz tuː ðə ˈsɪti ˈsentə/', vietnamese: 'Xe buýt nào đi vào trung tâm thành phố?'),
  SurvivalPhrase(id: 'dr_08', categoryKey: 'directions', english: 'Could you show me on the map?', ipa: '/kʊd juː ʃəʊ miː ɒn ðə mæp/', vietnamese: 'Bạn chỉ giúp tôi trên bản đồ được không?'),
  SurvivalPhrase(id: 'dr_09', categoryKey: 'directions', english: 'Turn left at the next traffic light.', ipa: '/tɜːn left æt ðə nekst ˈtræfɪk laɪt/', vietnamese: 'Rẽ trái ở đèn giao thông tiếp theo.'),
  SurvivalPhrase(id: 'dr_10', categoryKey: 'directions', english: 'How long does the ride take?', ipa: '/haʊ lɒŋ dʌz ðə raɪd teɪk/', vietnamese: 'Chuyến đi mất khoảng bao lâu?'),

  // 3. Sân bay & Khách sạn (10)
  SurvivalPhrase(id: 'ah_01', categoryKey: 'airport_hotel', english: 'Where is the check-in counter?', ipa: '/weər ɪz ðə ˈtʃekɪn ˈkaʊntə/', vietnamese: 'Quầy làm thủ tục ở đâu ạ?'),
  SurvivalPhrase(id: 'ah_02', categoryKey: 'airport_hotel', english: 'I have a reservation under my name.', ipa: '/aɪ hæv ə ˌrezəˈveɪʃən ˈʌndə maɪ neɪm/', vietnamese: 'Tôi có đặt phòng trước dưới tên tôi.'),
  SurvivalPhrase(id: 'ah_03', categoryKey: 'airport_hotel', english: 'What is the Wi-Fi password, please?', ipa: '/wɒt ɪz ðə ˈwaɪfaɪ ˈpɑːswɜːd pliːz/', vietnamese: 'Cho tôi xin mật khẩu Wi-Fi nhé.'),
  SurvivalPhrase(id: 'ah_04', categoryKey: 'airport_hotel', english: 'What time is breakfast served?', ipa: '/wɒt taɪm ɪz ˈbrekfəst sɜːvd/', vietnamese: 'Bữa sáng phục vụ lúc mấy giờ ạ?'),
  SurvivalPhrase(id: 'ah_05', categoryKey: 'airport_hotel', english: 'Could I have a late check-out?', ipa: '/kʊd aɪ hæv ə leɪt ˈtʃekaʊt/', vietnamese: 'Tôi có thể trả phòng muộn được không?'),
  SurvivalPhrase(id: 'ah_06', categoryKey: 'airport_hotel', english: 'Where is boarding gate twelve?', ipa: '/weər ɪz ˈbɔːdɪŋ ɡeɪt twelv/', vietnamese: 'Cửa lên máy bay số 12 ở đâu ạ?'),
  SurvivalPhrase(id: 'ah_07', categoryKey: 'airport_hotel', english: 'I am here for a business trip.', ipa: '/aɪ æm hɪə fɔːr ə ˈbɪznəs trɪp/', vietnamese: 'Tôi đến đây để công tác.'),
  SurvivalPhrase(id: 'ah_08', categoryKey: 'airport_hotel', english: 'Could you keep my luggage for a few hours?', ipa: '/kʊd juː kiːp maɪ ˈlʌɡɪdʒ fɔːr ə fjuː ˈaʊəz/', vietnamese: 'Bạn giữ hành lý giúp tôi vài tiếng được không?'),
  SurvivalPhrase(id: 'ah_09', categoryKey: 'airport_hotel', english: 'My room key is not working.', ipa: '/maɪ ruːm kiː ɪz nɒt ˈwɜːkɪŋ/', vietnamese: 'Thẻ phòng của tôi không mở được.'),
  SurvivalPhrase(id: 'ah_10', categoryKey: 'airport_hotel', english: 'Could you call a taxi for me?', ipa: '/kʊd juː kɔːl ə ˈtæksi fɔː miː/', vietnamese: 'Bạn gọi giúp tôi một chiếc taxi được không?'),

  // 4. Mua sắm & Thanh toán (10)
  SurvivalPhrase(id: 'sh_01', categoryKey: 'shopping', english: 'How much does this cost?', ipa: '/haʊ mʌtʃ dʌz ðɪs kɒst/', vietnamese: 'Cái này giá bao nhiêu tiền?'),
  SurvivalPhrase(id: 'sh_02', categoryKey: 'shopping', english: 'Do you accept credit cards?', ipa: '/duː juː əkˈsept ˈkredɪt kɑːdz/', vietnamese: 'Ở đây có nhận thẻ tín dụng không?'),
  SurvivalPhrase(id: 'sh_03', categoryKey: 'shopping', english: 'Can I try this on?', ipa: '/kæn aɪ traɪ ðɪs ɒn/', vietnamese: 'Tôi mặc thử cái này được không?'),
  SurvivalPhrase(id: 'sh_04', categoryKey: 'shopping', english: 'Do you have a larger size?', ipa: '/duː juː hæv ə ˈlɑːdʒə saɪz/', vietnamese: 'Bạn có cỡ lớn hơn không?'),
  SurvivalPhrase(id: 'sh_05', categoryKey: 'shopping', english: 'I am just looking around, thank you.', ipa: '/aɪ æm dʒʌst ˈlʊkɪŋ əˈraʊnd θæŋk juː/', vietnamese: 'Tôi chỉ xem qua thôi, cảm ơn bạn.'),
  SurvivalPhrase(id: 'sh_06', categoryKey: 'shopping', english: 'Is there any discount today?', ipa: '/ɪz ðeər ˈeni ˈdɪskaʊnt təˈdeɪ/', vietnamese: 'Hôm nay có giảm giá không ạ?'),
  SurvivalPhrase(id: 'sh_07', categoryKey: 'shopping', english: 'Could I have a receipt, please?', ipa: '/kʊd aɪ hæv ə rɪˈsiːt pliːz/', vietnamese: 'Cho tôi xin hóa đơn nhé.'),
  SurvivalPhrase(id: 'sh_08', categoryKey: 'shopping', english: 'I will take this one.', ipa: '/aɪ wɪl teɪk ðɪs wʌn/', vietnamese: 'Tôi sẽ lấy cái này.'),
  SurvivalPhrase(id: 'sh_09', categoryKey: 'shopping', english: 'Can I pay in cash?', ipa: '/kæn aɪ peɪ ɪn kæʃ/', vietnamese: 'Tôi thanh toán bằng tiền mặt được không?'),
  SurvivalPhrase(id: 'sh_10', categoryKey: 'shopping', english: 'Could you put it in a bag, please?', ipa: '/kʊd juː pʊt ɪt ɪn ə bæɡ pliːz/', vietnamese: 'Bỏ vào túi giúp tôi nhé.'),

  // 5. Công sở & Đối tác (10)
  SurvivalPhrase(id: 'op_01', categoryKey: 'office_partner', english: 'Nice to meet you in person.', ipa: '/naɪs tuː miːt juː ɪn ˈpɜːsən/', vietnamese: 'Rất vui được gặp trực tiếp bạn.'),
  SurvivalPhrase(id: 'op_02', categoryKey: 'office_partner', english: 'Let me check and get back to you.', ipa: '/let miː tʃek ænd ɡet bæk tuː juː/', vietnamese: 'Để tôi kiểm tra rồi phản hồi bạn nhé.'),
  SurvivalPhrase(id: 'op_03', categoryKey: 'office_partner', english: 'Could you speak a bit slower, please?', ipa: '/kʊd juː spiːk ə bɪt ˈsləʊə pliːz/', vietnamese: 'Bạn nói chậm hơn một chút được không?'),
  SurvivalPhrase(id: 'op_04', categoryKey: 'office_partner', english: 'Sorry, I did not catch that.', ipa: '/ˈsɒri aɪ dɪd nɒt kætʃ ðæt/', vietnamese: 'Xin lỗi, tôi vừa nghe chưa rõ lắm.'),
  SurvivalPhrase(id: 'op_05', categoryKey: 'office_partner', english: 'Could you send me an email about this?', ipa: '/kʊd juː send miː ən ˈiːmeɪl əˈbaʊt ðɪs/', vietnamese: 'Bạn gửi email cho tôi về việc này nhé.'),
  SurvivalPhrase(id: 'op_06', categoryKey: 'office_partner', english: 'That makes total sense, thank you.', ipa: '/ðæt meɪks ˈtəʊtl sens θæŋk juː/', vietnamese: 'Nghe hoàn toàn hợp lý, cảm ơn bạn.'),
  SurvivalPhrase(id: 'op_07', categoryKey: 'office_partner', english: 'Let us schedule a quick call tomorrow.', ipa: '/let ʌs ˈʃedjuːl ə kwɪk kɔːl təˈmɒrəʊ/', vietnamese: 'Hãy hẹn một cuộc gọi nhanh ngày mai nhé.'),
  SurvivalPhrase(id: 'op_08', categoryKey: 'office_partner', english: 'Thank you for your time today.', ipa: '/θæŋk juː fɔː jɔː taɪm təˈdeɪ/', vietnamese: 'Cảm ơn bạn đã dành thời gian hôm nay.'),
  SurvivalPhrase(id: 'op_09', categoryKey: 'office_partner', english: 'I will share the update by Friday.', ipa: '/aɪ wɪl ʃeə ði ˈʌpdeɪt baɪ ˈfraɪdeɪ/', vietnamese: 'Tôi sẽ gửi cập nhật trước thứ Sáu.'),
  SurvivalPhrase(id: 'op_10', categoryKey: 'office_partner', english: 'Please let me know if you need anything.', ipa: '/pliːz let miː nəʊ ɪf juː niːd ˈeniθɪŋ/', vietnamese: 'Hãy báo tôi nếu bạn cần hỗ trợ gì nhé.'),

  // 6. Nhờ giúp đỡ & Khẩn cấp (10)
  SurvivalPhrase(id: 'he_01', categoryKey: 'help_emergency', english: 'Excuse me, could you help me for a moment?', ipa: '/ɪkˈskjuːz miː kʊd juː help miː fɔːr ə ˈməʊmənt/', vietnamese: 'Xin lỗi, bạn giúp tôi một chút được không?'),
  SurvivalPhrase(id: 'he_02', categoryKey: 'help_emergency', english: 'I am lost. Can you help me?', ipa: '/aɪ æm lɒst kæn juː help miː/', vietnamese: 'Tôi bị lạc đường. Bạn giúp tôi với?'),
  SurvivalPhrase(id: 'he_03', categoryKey: 'help_emergency', english: 'I lost my phone and wallet.', ipa: '/aɪ lɒst maɪ fəʊn ænd ˈwɒlɪt/', vietnamese: 'Tôi bị mất điện thoại và ví tiền.'),
  SurvivalPhrase(id: 'he_04', categoryKey: 'help_emergency', english: 'Where is the nearest pharmacy?', ipa: '/weər ɪz ðə ˈnɪərɪst ˈfɑːməsi/', vietnamese: 'Hiệu thuốc gần nhất ở đâu ạ?'),
  SurvivalPhrase(id: 'he_05', categoryKey: 'help_emergency', english: 'I need to see a doctor.', ipa: '/aɪ niːd tuː siː ə ˈdɒktə/', vietnamese: 'Tôi cần đi khám bác sĩ.'),
  SurvivalPhrase(id: 'he_06', categoryKey: 'help_emergency', english: 'Please call the police.', ipa: '/pliːz kɔːl ðə pəˈliːs/', vietnamese: 'Làm ơn gọi cảnh sát giúp tôi.'),
  SurvivalPhrase(id: 'he_07', categoryKey: 'help_emergency', english: 'Could you write that down for me?', ipa: '/kʊd juː raɪt ðæt daʊn fɔː miː/', vietnamese: 'Bạn viết chữ đó ra giúp tôi được không?'),
  SurvivalPhrase(id: 'he_08', categoryKey: 'help_emergency', english: 'My phone battery is almost dead.', ipa: '/maɪ fəʊn ˈbætəri ɪz ˈɔːlməʊst ded/', vietnamese: 'Điện thoại tôi sắp hết pin rồi.'),
  SurvivalPhrase(id: 'he_09', categoryKey: 'help_emergency', english: 'Thank you so much for your kindness.', ipa: '/θæŋk juː səʊ mʌtʃ fɔː jɔː ˈkaɪndnəs/', vietnamese: 'Cảm ơn sự tốt bụng của bạn rất nhiều.'),
  SurvivalPhrase(id: 'he_10', categoryKey: 'help_emergency', english: 'No problem, have a great day!', ipa: '/nəʊ ˈprɒbləm hæv ə ɡreɪt deɪ/', vietnamese: 'Không có gì đâu, chúc bạn một ngày tốt lành!'),
];
