/// Result of correcting a 1-sentence daily English journal entry.
class JournalCorrectionResult {
  final String correctedEn;
  final String explanationVi;
  final String characterCommentVi;
  final String source; // 'gemini' | 'offline' | 'safety'

  const JournalCorrectionResult({
    required this.correctedEn,
    required this.explanationVi,
    required this.characterCommentVi,
    required this.source,
  });
}

/// Zero-cost deterministic A1–A2 offline sentence corrector used whenever the
/// phone is offline or the backend is unavailable.
class OfflineSentenceCorrector {
  const OfflineSentenceCorrector._();

  static JournalCorrectionResult correct(
    String sentence, {
    required bool isRex,
  }) {
    final raw = sentence.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (raw.isEmpty) {
      return JournalCorrectionResult(
        correctedEn: 'Today was a good day.',
        explanationVi: 'Hãy viết 1 câu tiếng Anh ngắn về ngày hôm nay nhé.',
        characterCommentVi: isRex
            ? 'Rex đang chờ câu của bạn đây — viết ngắn thôi cũng được.'
            : 'Cứ viết 1 câu thật ngắn về hôm nay nhé, Milo sẽ sửa giúp bạn!',
        source: 'offline',
      );
    }

    var corrected = raw;
    final notes = <String>[];

    // 1. Standalone lowercase 'i' -> 'I'
    final fixedI = corrected.replaceAll(RegExp(r'\bi\b'), 'I');
    if (fixedI != corrected) {
      corrected = fixedI;
      notes.add("Đại từ 'I' trong tiếng Anh luôn viết hoa");
    }

    // 2. Missing 'am' before common A1 adjectives ("I very tired" -> "I am very tired")
    final bePattern = RegExp(
      r'\bI\s+(very\s+|so\s+|really\s+)?(tired|busy|happy|hungry|sleepy|sad|excited|good|fine|ready|late)\b',
      caseSensitive: false,
    );
    final fixedBe = corrected.replaceAllMapped(bePattern, (m) {
      final adv = m.group(1) ?? '';
      final adj = m.group(2) ?? '';
      return 'I am $adv$adj';
    });
    if (fixedBe != corrected) {
      corrected = fixedBe;
      notes.add("Cần có động từ 'am' trước tính từ (ví dụ: I am very tired)");
    }

    // 3. Common A1 past tense with 'yesterday'
    if (corrected.toLowerCase().contains('yesterday')) {
      const pastMap = {
        'go': 'went',
        'eat': 'ate',
        'drink': 'drank',
        'work': 'worked',
        'study': 'studied',
      };
      for (final entry in pastMap.entries) {
        final updated = corrected.replaceAll(
          RegExp('\\b${entry.key}\\b', caseSensitive: false),
          entry.value,
        );
        if (updated != corrected) {
          corrected = updated;
          notes.add("Có 'yesterday' nên động từ chia ở quá khứ đơn");
          break;
        }
      }
    }

    // 4. Capitalize first letter & end punctuation
    if (corrected.isNotEmpty && corrected[0] != corrected[0].toUpperCase()) {
      corrected = corrected[0].toUpperCase() + corrected.substring(1);
      notes.add('Viết hoa chữ cái đầu câu');
    }
    if (corrected.isNotEmpty && !RegExp(r'[.!?]$').hasMatch(corrected)) {
      corrected = '$corrected.';
    }

    final changed = corrected.toLowerCase() != raw.toLowerCase();
    final explanation = notes.isNotEmpty
        ? '${notes.take(2).join('; ')}.'
        : (changed
            ? 'Đã chỉnh lại dấu câu và cách diễn đạt cho tự nhiên hơn.'
            : 'Câu của bạn đã tự nhiên và rõ ý rồi!');

    final comment = !changed
        ? (isRex
            ? 'Câu này sạch lỗi đấy. Đừng chủ quan, mai viết dài hơn chút xem nào.'
            : 'Câu của bạn viết tự nhiên lắm luôn! Giữ thói quen mỗi ngày 1 câu nhé.')
        : (isRex
            ? 'Sai mấy lỗi kinh điển của người mới, nhưng sửa xong nghe ổn hẳn. Đọc lại câu chuẩn đi.'
            : 'Ý của bạn rất rõ rồi! Mình chỉnh nhẹ một chút để nghe tự nhiên hơn nhé.');

    return JournalCorrectionResult(
      correctedEn: corrected,
      explanationVi: explanation,
      characterCommentVi: comment,
      source: 'offline',
    );
  }
}
