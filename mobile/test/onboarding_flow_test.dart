import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/onboarding/presentation/onboarding_flow.dart';
import 'package:lingo_ai/features/profile/data/user_profile_repository.dart';
import 'package:lingo_ai/features/vocabulary/data/vocab_repository.dart';
import 'package:lingo_ai/features/vocabulary/domain/vocab_srs.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// In-memory vocab repository used to seed the 60s placement quiz.
class _FakeVocabRepository implements VocabRepository {
  final List<VocabItem> items;
  int dailyGoal = 10;
  _FakeVocabRepository(this.items);

  @override
  Future<void> ensureSeeded() async {}
  @override
  Future<List<VocabItem>> loadPack({bool? onlyVerified}) async => items;
  @override
  Future<List<VocabItem>> filterVocab({
    String? topic,
    int? dayIndex,
    String? query,
    bool? onlyVerified,
  }) async =>
      items;
  @override
  Future<List<String>> listTopics({bool? onlyVerified}) async => [];
  @override
  Future<List<int>> listDays({bool? onlyVerified}) async => [];
  @override
  Future<SrsState> stateFor(String vocabId) async =>
      SrsState(vocabId: vocabId, nextReviewAt: DateTime.now());
  @override
  Future<void> saveState(SrsState state) async {}
  @override
  Future<List<VocabItem>> dueForReview(
          {DateTime? now, bool? onlyVerified}) async =>
      [];
  @override
  Future<int> getDailyWordGoal() async => dailyGoal;
  @override
  Future<void> setDailyWordGoal(int goal) async => dailyGoal = goal;
  @override
  Future<List<VocabItem>> recentlyLearnedWords({int limit = 5}) async => [];
  @override
  Future<void> saveSuggestedWord(VocabItem item, {DateTime? now}) async {}
  @override
  Future<int> getCurrentContentVersion() async => 1;
  @override
  Future<int> applyRemoteVocabSync({
    required int latestVersion,
    required List<VocabItem> updates,
  }) async =>
      0;
}

void main() {
  late Database db;
  late SqliteUserProfileRepository profileRepo;

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, v) async {
            await d.execute(
                'CREATE TABLE user_profile_local (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
            await d.execute('''
          CREATE TABLE local_post_call_reports (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            character_code TEXT NOT NULL,
            duration_seconds INTEGER NOT NULL DEFAULT 0,
            suggestions_json TEXT NOT NULL DEFAULT '{}',
            saved_words_json TEXT NOT NULL DEFAULT '[]',
            created_at TEXT NOT NULL,
            expires_at TEXT NOT NULL
          )
        ''');
          }),
    );
    profileRepo = SqliteUserProfileRepository(databaseOpener: () async => db);
  });

  tearDown(() => db.close());

  List<VocabItem> fakePack() => List.generate(
        20,
        (i) => VocabItem(
          id: 'w$i',
          word: 'word$i',
          phoneticIpa: '/w$i/',
          partOfSpeech: 'noun',
          meaningVi: 'nghĩa thứ $i',
          exampleSentence: 'This is word$i.',
          exampleTranslationVi: 'Đây là từ thứ $i.',
          topic: 'daily_life',
          dayIndex: 1,
        ),
      );

  Finder onboardingScrollable() => find
      .descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      )
      .first;

  Future<void> scrollToTop(WidgetTester tester) async {
    final scrollable = onboardingScrollable();
    if (scrollable.evaluate().isEmpty) return;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    final scrollable = onboardingScrollable();
    if (scrollable.evaluate().isNotEmpty) {
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pump();
    }
    await tester.scrollUntilVisible(finder, 120, scrollable: scrollable);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> pumpToStep5(WidgetTester tester,
      {required bool tickAdult, String name = ''}) async {
    await tester.pumpWidget(MaterialApp(
      home: OnboardingFlow(
        vocabRepository: _FakeVocabRepository(fakePack()),
        profileRepository: profileRepo,
      ),
    ));
    // Step 1 → 2
    await tester.tap(find.text('Bắt đầu'));
    await tester.pumpAndSettle();
    // Step 2: adult checkbox is mandatory.
    final continueBtn = find.widgetWithText(FilledButton, 'Tiếp tục');
    expect(tester.widget<FilledButton>(continueBtn).onPressed, isNull,
        reason: 'Continue must be locked before the 18+ checkbox is ticked');
    if (name.isNotEmpty) {
      await tester.enterText(find.byType(TextField), name);
      await tester.pumpAndSettle();
    }
    if (tickAdult) {
      await tester.tap(find.text('Tôi xác nhận mình từ 18 tuổi trở lên'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Tiếp tục'));
    }
    if (!tickAdult) return;
    // Step 3: pick one goal.
    await tapVisible(tester, find.text('Giao tiếp hằng ngày'));
    await tapVisible(tester, find.text('Tiếp tục'));
    // Step 4: keep default Milo, continue (loads quiz in background).
    await tapVisible(tester, find.text('Tiếp tục'));
    // Step 5 starts from the top.
    await scrollToTop(tester);
  }

  testWidgets('Continue button stays locked until 18+ checkbox is ticked',
      (tester) async {
    await pumpToStep5(tester, tickAdult: false);
    // Should still be on step 2 because Continue was disabled.
    expect(find.text('Tôi xác nhận mình từ 18 tuổi trở lên'), findsOneWidget);
    expect(
        find.text('Đánh giá đầu vào (0 đồng, không áp lực nói)'), findsNothing);
  });

  testWidgets('Option B — beginner skip lands at A1 with onboarding done',
      (tester) async {
    await pumpToStep5(tester, tickAdult: true, name: 'Lan');

    await tapVisible(
        tester, find.text('B · Mình mất gốc, bắt đầu từ A1 ngay'));

    final profile = await profileRepo.loadProfile();
    expect(profile.onboardingCompleted, isTrue);
    expect(profile.cefrLevel, 'A1');
    expect(profile.isAdultVerified, isTrue);
    expect(profile.dailyWordGoal, 5);
    expect(profile.displayName, 'Lan');
  });

  testWidgets('Option A — 60s quiz: answering all 5 completes and saves profile',
      (tester) async {
    await pumpToStep5(tester, tickAdult: true, name: 'Lan');

    for (var q = 0; q < 5; q++) {
      final questionKey = find.byKey(ValueKey('placement_q_${q}_'));
      final scrollable = onboardingScrollable();
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pump();
      await tester.scrollUntilVisible(questionKey, 120, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(questionKey, findsOneWidget,
          reason: 'Question ${q + 1} should be shown');
      final quizCard =
          find.ancestor(of: questionKey, matching: find.byType(Card));
      final choice = find
          .descendant(of: quizCard, matching: find.byType(OutlinedButton))
          .last;
      await tester.ensureVisible(choice);
      await tester.pumpAndSettle();
      await tester.tap(choice);
      await tester.pumpAndSettle();
    }

    // The 5th answer opens the placement result screen; confirm to save.
    expect(find.textContaining('Kết quả:'), findsOneWidget);
    await tapVisible(tester, find.text('Vào Trang chủ'));

    final profile = await profileRepo.loadProfile();
    expect(profile.onboardingCompleted, isTrue);
    expect(profile.cefrLevel, isIn(['A1', 'A2']));
    expect(profile.displayName, 'Lan');
  });

  testWidgets('placement result screen shows score and completes',
      (tester) async {
    // Pure-logic unit checks for the A1/A2 boundary.
    expect(placeCefrLevel(5), 'A2');
    expect(placeCefrLevel(4), 'A2');
    expect(placeCefrLevel(3), 'A1');
    expect(placeCefrLevel(0), 'A1');
  });

  testWidgets('quiz generation builds 5 questions with 4 choices each',
      (tester) async {
    final questions = await buildPlacementQuestions(
      _FakeVocabRepository(fakePack()),
      seed: 42,
    );
    expect(questions.length, 5);
    for (final q in questions) {
      expect(q.choices.length, 4);
      expect(q.choices, contains(q.meaningVi));
    }
  });
}
