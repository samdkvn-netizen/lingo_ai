import '../../../core/character_voice_lines.dart';
import '../../vocabulary/domain/vocab_srs.dart';
import '../presentation/avatar_2d_widget.dart';

enum VoiceDrillStage { wordViToEn, sentenceViToEn }

class VoiceDrillPrompt {
  final VocabItem item;
  final VoiceDrillStage stage;
  final String promptVi;
  final String targetEn;
  final bool isRetry;

  const VoiceDrillPrompt({
    required this.item,
    required this.stage,
    required this.promptVi,
    required this.targetEn,
    this.isRetry = false,
  });
}

class VoiceDrillEvalResult {
  final bool isCorrect;
  final bool needsRetryOnce;
  final SrsRating? srsRatingToSave;
  final String feedbackVi;
  final String modelEn;
  final bool drillFinished;

  const VoiceDrillEvalResult({
    required this.isCorrect,
    required this.needsRetryOnce,
    required this.srsRatingToSave,
    required this.feedbackVi,
    required this.modelEn,
    required this.drillFinished,
  });
}

/// Pure Voice Vocabulary & Sentence Drill state machine for Learning Mode:
/// - Drills 5–8 recently studied / weak words.
/// - Stage 1: Vietnamese -> English word (`wordViToEn`).
/// - Stage 2: Vietnamese -> English learned sentence (`sentenceViToEn`).
/// - Max 1 retry per missed prompt (with character-voiced Vietnamese hint +
///   slow English model) so learners never get stuck in an infinite loop.
class VoiceDrillEngine {
  final List<VocabItem> words;
  final LingoCharacter character;
  final RexRoastLevel rexLevel;

  int _wordIndex = 0;
  VoiceDrillStage _stage = VoiceDrillStage.wordViToEn;
  bool _awaitingRetry = false;

  VoiceDrillEngine({
    required this.words,
    required this.character,
    this.rexLevel = RexRoastLevel.moderate,
  });

  bool get isFinished => _wordIndex >= words.length;
  int get currentWordIndex => _wordIndex;
  int get totalWords => words.length;
  bool get isAwaitingRetry => _awaitingRetry;

  VoiceDrillPrompt? get currentPrompt {
    if (isFinished) return null;
    final item = words[_wordIndex];
    if (_stage == VoiceDrillStage.wordViToEn) {
      final promptVi = character == LingoCharacter.milo
          ? 'Mình cùng ôn từ này nhé. Đố bạn, "${item.meaningVi}" trong tiếng Anh nói là gì nhỉ? Cứ từ từ nhé!'
          : (rexLevel == RexRoastLevel.maxRoast
              ? 'Kiểm tra bài cũ nào. "${item.meaningVi}" tiếng Anh là gì? Đừng bảo quên ngay từ này nhé.'
              : 'Dò bài nhanh nào: "${item.meaningVi}" trong tiếng Anh là gì?');
      return VoiceDrillPrompt(
        item: item,
        stage: _stage,
        promptVi: promptVi,
        targetEn: item.word,
        isRetry: _awaitingRetry,
      );
    }

    final promptVi = character == LingoCharacter.milo
        ? 'Giỏi lắm! Giờ mình thử ghép câu "${item.exampleTranslationVi}" sang tiếng Anh cùng nhau nhé?'
        : (rexLevel == RexRoastLevel.maxRoast
            ? 'Mới đúng được mỗi từ đơn thì chưa có gì để tự hào đâu. Nói cả câu "${item.exampleTranslationVi}" bằng tiếng Anh xem nào.'
            : 'Tốt rồi, giờ nâng cấp nói cả câu "${item.exampleTranslationVi}" bằng tiếng Anh nhé.');
    return VoiceDrillPrompt(
      item: item,
      stage: _stage,
      promptVi: promptVi,
      targetEn: item.exampleSentence,
      isRetry: _awaitingRetry,
    );
  }

  static String _normalize(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z0-9'\s]"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool _matchesTarget(String spoken, String target, VoiceDrillStage stage) {
    final s = _normalize(spoken);
    final t = _normalize(target);
    if (s.isEmpty || t.isEmpty) return false;
    if (s == t || s.contains(t)) return true;
    if (stage == VoiceDrillStage.sentenceViToEn) {
      final tWords = t.split(' ').where((w) => w.length >= 2).toSet();
      final sWords = s.split(' ').toSet();
      if (tWords.isEmpty) return false;
      final hits = tWords.where(sWords.contains).length;
      return hits / tWords.length >= 0.7;
    }
    return false;
  }

  VoiceDrillEvalResult evaluateSpokenAnswer(String spokenText) {
    final prompt = currentPrompt;
    if (prompt == null) {
      return const VoiceDrillEvalResult(
        isCorrect: true,
        needsRetryOnce: false,
        srsRatingToSave: null,
        feedbackVi: 'Bạn đã hoàn thành toàn bộ lượt dò bài hôm nay!',
        modelEn: '',
        drillFinished: true,
      );
    }

    final ok = _matchesTarget(spokenText, prompt.targetEn, prompt.stage);
    if (ok) {
      final wasRetry = _awaitingRetry;
      _awaitingRetry = false;
      final rating = wasRetry ? SrsRating.hard : SrsRating.good;
      _advanceStage();
      final fb = character == LingoCharacter.milo
          ? 'Chuẩn luôn, phát âm nghe rõ ràng lắm!'
          : (rexLevel == RexRoastLevel.maxRoast
              ? 'Được đấy, cuối cùng cũng đọc tử tế được rồi.'
              : 'Chính xác! Tiếp tục giữ nhịp nhé.');
      return VoiceDrillEvalResult(
        isCorrect: true,
        needsRetryOnce: false,
        srsRatingToSave: rating,
        feedbackVi: fb,
        modelEn: prompt.targetEn,
        drillFinished: isFinished,
      );
    }

    // Missed first attempt -> explain in Vietnamese, model slow English, ask 1 retry.
    if (!_awaitingRetry) {
      _awaitingRetry = true;
      final fb = character == LingoCharacter.milo
          ? 'Không sao hết nhé, mình nghe mẫu chậm rồi bạn nhắc lại 1 lần cùng mình nha!'
          : (rexLevel == RexRoastLevel.maxRoast
              ? 'Phát âm ấn tượng đấy... ấn tượng vì tôi đoán mãi không ra. Nghe bản chuẩn rồi đọc lại 1 lần tử tế xem nào.'
              : 'Chưa chuẩn lắm — nghe lại mẫu chậm rồi đọc lại 1 lần cho chắc nhé.');
      return VoiceDrillEvalResult(
        isCorrect: false,
        needsRetryOnce: true,
        srsRatingToSave: null,
        feedbackVi: fb,
        modelEn: prompt.targetEn,
        drillFinished: false,
      );
    }

    // Missed retry -> mark weak in SRS and move on (never trap learner).
    _awaitingRetry = false;
    _advanceToNextWord();
    final fb = character == LingoCharacter.milo
        ? 'Mình đã lưu từ này vào mục Từ hay sai để ôn lại sau nhé, giờ sang từ tiếp theo nào!'
        : 'Tạm ghi sổ từ này vào mục Từ hay sai, sang từ tiếp theo nào!';
    return VoiceDrillEvalResult(
      isCorrect: false,
      needsRetryOnce: false,
      srsRatingToSave: SrsRating.forgot,
      feedbackVi: fb,
      modelEn: prompt.targetEn,
      drillFinished: isFinished,
    );
  }

  /// Explicit skip button ("Sang từ tiếp theo") when user wants to move on.
  void skipCurrentWord() {
    _awaitingRetry = false;
    _advanceToNextWord();
  }

  void _advanceStage() {
    if (_stage == VoiceDrillStage.wordViToEn &&
        words[_wordIndex].exampleSentence.trim().isNotEmpty) {
      _stage = VoiceDrillStage.sentenceViToEn;
    } else {
      _advanceToNextWord();
    }
  }

  void _advanceToNextWord() {
    _wordIndex++;
    _stage = VoiceDrillStage.wordViToEn;
  }
}
