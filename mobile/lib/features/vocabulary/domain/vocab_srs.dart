import 'dart:math';

/// Vocab source model — mirrors `vocab_master` / content JSON pack.
class VocabItem {
  final String id;
  final String languageCode;
  final String cefrLevel;
  final String word;
  final String phoneticIpa;
  final String partOfSpeech;
  final String meaningVi;
  final String exampleSentence;
  final String exampleTranslationVi;
  final String topic;
  final int dayIndex;
  final String audioUrl;
  final int contentVersion;
  final bool isVerified;

  const VocabItem({
    required this.id,
    this.languageCode = 'en',
    this.cefrLevel = 'A1',
    required this.word,
    required this.phoneticIpa,
    required this.partOfSpeech,
    required this.meaningVi,
    required this.exampleSentence,
    required this.exampleTranslationVi,
    required this.topic,
    required this.dayIndex,
    this.audioUrl = '',
    this.contentVersion = 1,
    this.isVerified = false,
  });

  /// Canonical uniqueness key matching `public.vocab_master` UNIQUE constraint.
  String get uniqueKey =>
      '${languageCode.toLowerCase()}|${word.trim().toLowerCase()}|${partOfSpeech.trim().toLowerCase()}';

  factory VocabItem.fromJson(
    Map<String, dynamic> json, {
    String defaultLanguageCode = 'en',
    int defaultContentVersion = 1,
  }) =>
      VocabItem(
        id: json['id'] as String,
        languageCode:
            json['language_code'] as String? ?? defaultLanguageCode,
        cefrLevel: json['cefr_level'] as String? ?? 'A1',
        word: json['word'] as String,
        phoneticIpa: json['phonetic_ipa'] as String? ?? '',
        partOfSpeech: json['part_of_speech'] as String? ?? '',
        meaningVi: json['meaning_vi'] as String? ?? '',
        exampleSentence: json['example_sentence'] as String? ?? '',
        exampleTranslationVi: json['example_translation_vi'] as String? ?? '',
        topic: json['topic'] as String? ?? 'daily_life',
        dayIndex: json['day_index'] as int? ?? 1,
        audioUrl: json['audio_url'] as String? ?? '',
        contentVersion:
            json['content_version'] as int? ?? defaultContentVersion,
        isVerified: json['is_verified'] as bool? ?? false,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'language_code': languageCode,
        'cefr_level': cefrLevel,
        'word': word,
        'phonetic_ipa': phoneticIpa,
        'part_of_speech': partOfSpeech,
        'meaning_vi': meaningVi,
        'example_sentence': exampleSentence,
        'example_translation_vi': exampleTranslationVi,
        'topic': topic,
        'day_index': dayIndex,
        'audio_url': audioUrl,
        'content_version': contentVersion,
        'is_verified': isVerified ? 1 : 0,
      };

  factory VocabItem.fromMap(Map<String, dynamic> map) => VocabItem(
        id: map['id'] as String,
        languageCode: map['language_code'] as String? ?? 'en',
        cefrLevel: map['cefr_level'] as String? ?? 'A1',
        word: map['word'] as String,
        phoneticIpa: map['phonetic_ipa'] as String? ?? '',
        partOfSpeech: map['part_of_speech'] as String? ?? '',
        meaningVi: map['meaning_vi'] as String? ?? '',
        exampleSentence: map['example_sentence'] as String? ?? '',
        exampleTranslationVi: map['example_translation_vi'] as String? ?? '',
        topic: map['topic'] as String? ?? 'daily_life',
        dayIndex: map['day_index'] as int? ?? 1,
        audioUrl: map['audio_url'] as String? ?? '',
        contentVersion: map['content_version'] as int? ?? 1,
        isVerified: map['is_verified'] == 1 || map['is_verified'] == true,
      );
}

/// Parsed content pack header + deduplicated word list.
class VocabPack {
  final String packId;
  final String languageCode;
  final int contentVersion;
  final List<VocabItem> words;

  const VocabPack({
    required this.packId,
    required this.languageCode,
    required this.contentVersion,
    required this.words,
  });

  factory VocabPack.fromJson(Map<String, dynamic> json) {
    final languageCode = json['language_code'] as String? ?? 'en';
    final contentVersion = json['content_version'] as int? ?? 1;
    final rawWords = (json['words'] as List<dynamic>? ?? const []);
    final seenKeys = <String>{};
    final items = <VocabItem>[];
    for (final entry in rawWords) {
      final item = VocabItem.fromJson(
        Map<String, dynamic>.from(entry as Map),
        defaultLanguageCode: languageCode,
        defaultContentVersion: contentVersion,
      );
      if (seenKeys.add(item.uniqueKey)) {
        items.add(item);
      }
    }
    return VocabPack(
      packId: json['pack_id'] as String? ?? 'vocab_pack',
      languageCode: languageCode,
      contentVersion: contentVersion,
      words: items,
    );
  }
}

/// SRS rating given by the learner on a flashcard. Only 3 levels for MVP.
enum SrsRating { forgot, hard, good }

/// Vocabulary learning state (per word), offline-friendly.
/// A word is NEVER marked mastered just because it was seen —
/// `mastered` requires enough successful `good` repetitions in review.
enum VocabStatus { new_, learning, reviewDue, mastered }

/// Per-word SRS state (SM-2 inspired, adapted for 3-level input).
class SrsState {
  final String vocabId;
  final VocabStatus status;
  final double easeFactor; // >= 1.3
  final int intervalDays;
  final int repetitions;
  final DateTime nextReviewAt;

  const SrsState({
    required this.vocabId,
    this.status = VocabStatus.new_,
    this.easeFactor = 2.5,
    this.intervalDays = 0,
    this.repetitions = 0,
    required this.nextReviewAt,
  });

  bool get isDueNow => !nextReviewAt.isAfter(DateTime.now());

  SrsState copyWith({
    VocabStatus? status,
    double? easeFactor,
    int? intervalDays,
    int? repetitions,
    DateTime? nextReviewAt,
  }) =>
      SrsState(
        vocabId: vocabId,
        status: status ?? this.status,
        easeFactor: easeFactor ?? this.easeFactor,
        intervalDays: intervalDays ?? this.intervalDays,
        repetitions: repetitions ?? this.repetitions,
        nextReviewAt: nextReviewAt ?? this.nextReviewAt,
      );

  Map<String, dynamic> toMap() => {
        'vocab_id': vocabId,
        'status': status.name,
        'ease_factor': easeFactor,
        'interval_days': intervalDays,
        'repetitions': repetitions,
        'next_review_at': nextReviewAt.toIso8601String(),
      };

  factory SrsState.fromMap(Map<String, dynamic> map) => SrsState(
        vocabId: map['vocab_id'] as String,
        status: VocabStatus.values.firstWhere(
          (s) => s.name == (map['status'] as String? ?? 'new_'),
          orElse: () => VocabStatus.new_,
        ),
        easeFactor: (map['ease_factor'] as num?)?.toDouble() ?? 2.5,
        intervalDays: map['interval_days'] as int? ?? 0,
        repetitions: map['repetitions'] as int? ?? 0,
        nextReviewAt:
            DateTime.tryParse(map['next_review_at'] as String? ?? '') ??
                DateTime.now(),
      );
}

/// Adaptive per-word Spaced Repetition engine.
///
/// Rules (MVP v1.0):
/// - `forgot`: reset interval, ease down, status -> learning, review today/soon.
/// - `hard`: small interval growth (x1.2), ease down slightly.
/// - `good`: grow interval, ease up slightly; after 3 consecutive `good`
///   reviews with interval >= 21 days -> `mastered`.
/// - Seeing a word NEVER marks it mastered.
class SrsEngine {
  static const double minEase = 1.3;
  static const double maxEase = 3.0;
  static const int maxIntervalDays = 3650;
  static const int masteredRequiredRepetitions = 3;
  static const int masteredMinIntervalDays = 21;

  /// Apply a learner rating to the current state and return the new state.
  static SrsState review({
    required SrsState current,
    required SrsRating rating,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    double ease = current.easeFactor;
    int interval = current.intervalDays;
    int reps = current.repetitions;
    VocabStatus status = current.status;

    switch (rating) {
      case SrsRating.forgot:
        ease = max(minEase, ease - 0.20);
        interval = 0; // relearn immediately (same-day)
        reps = 0;
        status = VocabStatus.learning;
        break;
      case SrsRating.hard:
        ease = max(minEase, ease - 0.10);
        interval = interval <= 0
            ? 1
            : min(maxIntervalDays, max(1, (interval * 1.2).round()));
        reps = reps + 1;
        status = VocabStatus.learning;
        break;
      case SrsRating.good:
        ease = min(maxEase, ease + 0.10);
        if (interval <= 0) {
          interval = 1;
        } else if (interval == 1) {
          interval = 3;
        } else {
          interval = min(maxIntervalDays, (interval * ease).round());
        }
        reps = reps + 1;
        status = _statusAfterGood(interval: interval, reps: reps);
        break;
    }

    return SrsState(
      vocabId: current.vocabId,
      status: status,
      easeFactor: ease,
      intervalDays: interval,
      repetitions: reps,
      nextReviewAt: t.add(Duration(days: interval)),
    );
  }

  static VocabStatus _statusAfterGood(
      {required int interval, required int reps}) {
    if (reps >= masteredRequiredRepetitions &&
        interval >= masteredMinIntervalDays) {
      return VocabStatus.mastered;
    }
    return VocabStatus.learning;
  }

  /// Words due for review right now (status reviewDue/learning whose date passed).
  static bool isDue(SrsState s, {DateTime? now}) {
    final t = now ?? DateTime.now();
    if (s.status == VocabStatus.mastered || s.status == VocabStatus.new_) {
      return false;
    }
    return !s.nextReviewAt.isAfter(t);
  }
}
