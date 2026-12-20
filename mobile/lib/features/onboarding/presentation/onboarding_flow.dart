import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/app_config.dart';
import '../../../data/remote/backend_api_client.dart';
import '../../../data/remote/supabase_auth_service.dart';
import '../../profile/data/user_profile_repository.dart';
import '../../vocabulary/data/vocab_repository.dart';
import '../../vocabulary/domain/vocab_srs.dart';
import 'beta_auth_step.dart';

/// Result returned when the user finishes (or skips) onboarding.
class OnboardingResult {
  final UserProfile profile;
  const OnboardingResult(this.profile);
}

/// Pure placement logic (unit-testable, zero Flutter dependency).
/// Score >= threshold (4/5) => A2, otherwise A1.
String placeCefrLevel(int correctAnswers) =>
    correctAnswers >= AppConfig.placementPassThreshold ? 'A2' : 'A1';

/// A single 60-second placement quiz question generated from the local
/// vocabulary pack (word -> meaning_vi multiple choice).
class PlacementQuestion {
  final String word;
  final String meaningVi;
  final List<String> choices;
  final int correctIndex;

  const PlacementQuestion({
    required this.word,
    required this.meaningVi,
    required this.choices,
    required this.correctIndex,
  });

  bool isCorrect(int index) => index == correctIndex;
}

/// Builds [count] quiz questions from the local vocab repository.
/// Deterministic shuffle via [seed] so tests are stable.
Future<List<PlacementQuestion>> buildPlacementQuestions(
  VocabRepository repo, {
  int count = AppConfig.placementQuestionCount,
  int seed = 0,
}) async {
  final pack = await repo.loadPack(onlyVerified: false);
  if (pack.length < count * 4) {
    // Fallback: whatever is available, capped.
    count = pack.length < 4 ? 0 : count;
  }
  final rnd = Random(seed == 0 ? 20260101 : seed);
  final pool = List<VocabItem>.of(pack)..shuffle(rnd);
  final questions = <PlacementQuestion>[];
  for (var i = 0; i + 3 < count * 4 && questions.length < count; i += 4) {
    final target = pool[i];
    final wrongs = [
      pool[i + 1].meaningVi,
      pool[i + 2].meaningVi,
      pool[i + 3].meaningVi
    ];
    final choices = [target.meaningVi, ...wrongs];
    final correctIndex = i % 4;
    final tmp = choices[0];
    choices[0] = choices[correctIndex];
    choices[correctIndex] = tmp;
    questions.add(PlacementQuestion(
      word: target.word,
      meaningVi: target.meaningVi,
      choices: choices,
      correctIndex: correctIndex,
    ));
  }
  return questions;
}



/// 5-step onboarding flow (first launch only):
/// 1. Welcome (no camera promise) → 2. Profile & 18+ → 3. Goals & pace
/// → 4. Character (Milo & Rex both free in Closed Beta)
/// → 5. Zero-cost placement (60s tap quiz OR "I'm a beginner, start at A1").
class OnboardingFlow extends StatefulWidget {
  final VocabRepository vocabRepository;
  final SqliteUserProfileRepository profileRepository;
  final SupabaseAuthService? authService;
  final BackendApiClient? backendApiClient;
  final bool? requireBetaAuth;

  const OnboardingFlow({
    super.key,
    required this.vocabRepository,
    required this.profileRepository,
    this.authService,
    this.backendApiClient,
    this.requireBetaAuth,
  });

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  static const _goalOptions = [
    'Giao tiếp hằng ngày',
    'Công việc',
    'Du lịch',
    'Học tập',
    'Toàn diện',
  ];

  int _step = 0;
  late final bool _includeBetaAuthStep;

  @override
  void initState() {
    super.initState();
    _includeBetaAuthStep =
        (widget.requireBetaAuth ?? AppConfig.requireBetaAuth) &&
        widget.authService != null &&
        widget.authService!.currentSession == null;
  }

  // Step 2 state
  final TextEditingController _nameController = TextEditingController();
  bool _adultConfirmed = false;

  // Step 3 state
  final Set<String> _goals = {};
  int _dailyGoal = 5;

  // Step 4 state
  String _characterCode = 'bunny_gentle';

  // Step 5 state
  List<PlacementQuestion>? _questions;
  int _currentIndex = 0;
  int _correctCount = 0;
  bool _quizSubmitted = false;
  bool _saving = false;

  static const _textScale = TextStyle(fontSize: 17, height: 1.4);

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadQuestions() async {
    if (_questions != null) return;
    final qs = await buildPlacementQuestions(widget.vocabRepository);
    if (!mounted) return;
    setState(() => _questions = qs);
  }

  Future<void> _complete({String? cefr, required bool viaQuiz}) async {
    setState(() => _saving = true);
    final profile = UserProfile(
      displayName: _nameController.text.trim(),
      isAdultVerified: _adultConfirmed,
      cefrLevel: cefr ?? 'A1',
      dailyWordGoal: _dailyGoal,
      learningGoals: _goals.toList(growable: false),
      selectedCharacterCode: _characterCode,
      onboardingCompleted: true,
    );
    try {
      await widget.profileRepository.saveProfile(profile);
      // Keep the vocab repository's stored daily goal in sync.
      await widget.vocabRepository.setDailyWordGoal(_dailyGoal);
    } catch (_) {
      // Non-fatal: onboarding continues even if persistence fails.
    }
    if (!mounted) return;
    Navigator.of(context).pop(OnboardingResult(profile));
  }

  int get _totalSteps => _includeBetaAuthStep ? 6 : 5;

  void _nextStep() =>
      setState(() => _step = (_step + 1).clamp(0, _totalSteps - 1));

  void _prevStep() =>
      setState(() => _step = (_step - 1).clamp(0, _totalSteps - 1));

  @override
  Widget build(BuildContext context) {
    final effectiveStep = _includeBetaAuthStep ? _step - 1 : _step;
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Hướng dẫn bắt đầu (${_step + 1}/$_totalSteps)'),
          automaticallyImplyLeading: false,
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: effectiveStep < 0
                ? BetaAuthStep(
                    authService: widget.authService!,
                    backendApiClient: widget.backendApiClient,
                    onAuthenticated: (_) => _nextStep(),
                  )
                : switch (effectiveStep) {
                    0 => _buildWelcome(),
                    1 => _buildProfileStep(),
                    2 => _buildGoalsStep(),
                    3 => _buildCharacterStep(),
                    _ => _buildPlacementStep(),
                  },
          ),
        ),
      ),
    );
  }

  Widget _bigButton({
    required String label,
    VoidCallback? onPressed,
    bool filled = true,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: filled
              ? FilledButton(
                  onPressed: onPressed,
                  style: FilledButton.styleFrom(
                    textStyle: const TextStyle(fontSize: 18),
                  ),
                  child: Text(label),
                )
              : OutlinedButton(
                  onPressed: onPressed,
                  style: OutlinedButton.styleFrom(
                    textStyle: const TextStyle(fontSize: 18),
                  ),
                  child: Text(label),
                ),
        ),
      );

  // ── Step 1: Welcome ─────────────────────────────────────────────────────
  Widget _buildWelcome() => ListView(
        children: [
          const SizedBox(height: 24),
          Text(
            'Chào mừng đến với LINGO AI!',
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          const Icon(Icons.videocam_off, size: 72, color: Color(0xFF4CAF50)),
          const SizedBox(height: 12),
          const Text(
            'Gọi AI nhân vật 2D — Không bao giờ mở camera',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          const Text(
            'LINGO AI giúp người Việt mất gốc luyện nói tiếng Anh mỗi ngày '
            'với các nhân vật 2D đáng yêu. Bạn chỉ cần nghe – chạm chọn – '
            'tập nói, tất cả chạy offline trên điện thoại của bạn.',
            style: _textScale,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          _bigButton(label: 'Bắt đầu', onPressed: _nextStep),
        ],
      );

  // ── Step 2: Profile & 18+ ───────────────────────────────────────────────
  Widget _buildProfileStep() => ListView(
        children: [
          Text('Bạn tên là gì?',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Tên hiển thị',
              border: OutlineInputBorder(),
            ),
            style: _textScale,
          ),
          const SizedBox(height: 24),
          CheckboxListTile(
            value: _adultConfirmed,
            onChanged: (v) => setState(() => _adultConfirmed = v ?? false),
            title: const Text(
              'Tôi xác nhận mình từ 18 tuổi trở lên',
              style: TextStyle(fontSize: 17),
            ),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 16),
          _bigButton(
            label: 'Tiếp tục',
            // Locked until the mandatory 18+ checkbox is ticked.
            onPressed: _adultConfirmed ? _nextStep : null,
          ),
          _bigButton(
            label: 'Quay lại',
            onPressed: _prevStep,
            filled: false,
          ),
        ],
      );

  // ── Step 3: Goals & pace ───────────────────────────────────────────────
  Widget _buildGoalsStep() => ListView(
        children: [
          Text('Bạn học tiếng Anh để làm gì?',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Chọn 1 hoặc nhiều mục tiêu:',
              style: TextStyle(fontSize: 16)),
          ..._goalOptions.map((g) => CheckboxListTile(
                value: _goals.contains(g),
                onChanged: (v) => setState(() {
                  v == true ? _goals.add(g) : _goals.remove(g);
                }),
                title: Text(g, style: const TextStyle(fontSize: 17)),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              )),
          const SizedBox(height: 12),
          const Text('Mỗi ngày học bao nhiêu từ mới?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          const Text(
            'Nếu bạn mất gốc, 5 từ/ngày là lựa chọn nhẹ nhàng nhất.',
            style: TextStyle(fontSize: 15),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            children: AppConfig.supportedDailyWordGoals
                .map((n) => ChoiceChip(
                      label: Text('$n từ/ngày',
                          style: const TextStyle(fontSize: 16)),
                      selected: _dailyGoal == n,
                      onSelected: (_) => setState(() => _dailyGoal = n),
                    ))
                .toList(),
          ),
          const SizedBox(height: 24),
          _bigButton(
            label: 'Tiếp tục',
            onPressed: _goals.isNotEmpty ? _nextStep : null,
          ),
          _bigButton(label: 'Quay lại', onPressed: _prevStep, filled: false),
        ],
      );

  // ── Step 4: Character (Milo & Rex both FREE in Closed Beta) ────────────
  Widget _buildCharacterStep() => ListView(
        children: [
          Text('Chọn bạn đồng hành của bạn',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text(
            'Cả hai đều miễn phí trong giai đoạn Closed Beta.',
            style: TextStyle(fontSize: 15),
          ),
          const SizedBox(height: 16),
          _CharacterCard(
            asset: 'assets/images/characters/milo_idle.png',
            name: 'Milo',
            desc: 'Thỏ hiền lành, kiên nhẫn — phù hợp người mới bắt đầu.',
            selected: _characterCode == 'bunny_gentle',
            onTap: () => setState(() => _characterCode = 'bunny_gentle'),
          ),
          const SizedBox(height: 12),
          _CharacterCard(
            asset: 'assets/images/characters/rex_idle.png',
            name: 'Rex',
            desc:
                'Sói/Cáo ngầu, nghiêm khắc & cà khịa nhẹ — nếu bạn thích thử thách.',
            selected: _characterCode == 'fox_strict',
            onTap: () => setState(() => _characterCode = 'fox_strict'),
          ),
          const SizedBox(height: 16),
          _bigButton(
              label: 'Tiếp tục',
              onPressed: () {
                _loadQuestions();
                _nextStep();
              }),
          _bigButton(label: 'Quay lại', onPressed: _prevStep, filled: false),
        ],
      );

  // ── Step 5: Zero-cost placement ────────────────────────────────────────
  Widget _buildPlacementStep() {
    if (_quizSubmitted) return _buildPlacementResult();
    return ListView(
      children: [
        Text('Đánh giá đầu vào (0 đồng, không áp lực nói)',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text(
          'Chọn 1 trong 2 cách — cả hai đều miễn phí:',
          style: _textScale,
        ),
        const SizedBox(height: 16),
        _bigButton(
          label: 'A · Làm bài chạm chọn 60 giây',
          onPressed: () {
            _loadQuestions();
            setState(() {});
          },
        ),
        if (_questions == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_currentIndex < _questions!.length)
          _buildQuizCard(_questions![_currentIndex]),
        const Divider(height: 32),
        _bigButton(
          label: 'B · Mình mất gốc, bắt đầu từ A1 ngay',
          onPressed:
              _saving ? null : () => _complete(cefr: 'A1', viaQuiz: false),
          filled: false,
        ),
        _bigButton(label: 'Quay lại', onPressed: _prevStep, filled: false),
      ],
    );
  }

  Widget _buildQuizCard(PlacementQuestion q) {
    final remaining = AppConfig.placementQuestionCount - _currentIndex;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Câu ${_currentIndex + 1}/$remaining · Từ: "${q.word}"',
                key: ValueKey('placement_q_${_currentIndex}_'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            ...List.generate(q.choices.length, (i) {
              final selected = _pendingChoice == i;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    backgroundColor: selected
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                    textStyle: const TextStyle(fontSize: 16),
                  ),
                  onPressed: selected ? null : () => _answerQuestion(q, i),
                  child: Text(q.choices[i]),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  int? _pendingChoice;

  void _answerQuestion(PlacementQuestion q, int choice) {
    if (q.isCorrect(choice)) _correctCount++;
    final next = _currentIndex + 1;
    setState(() {
      _pendingChoice = null;
      if (next >= _questions!.length) {
        _submitQuiz();
      } else {
        _currentIndex = next;
      }
    });
  }

  void _submitQuiz() {
    if (_quizSubmitted) return;
    final level = placeCefrLevel(_correctCount);
    setState(() {
      _quizSubmitted = true;
      _resolvedCefr = level;
    });
  }

  String? _resolvedCefr;

  Widget _buildPlacementResult() => ListView(
        children: [
          const SizedBox(height: 24),
          Text(
            'Kết quả: $_resolvedCefr',
            style: Theme.of(context)
                .textTheme
                .displaySmall
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            'Bạn đúng $_correctCount/${_questions?.length ?? AppConfig.placementQuestionCount} câu. '
            'Trình độ của bạn được ước lượng là $_resolvedCefr. '
            'Bạn hoàn toàn có thể đổi trình độ này sau trong mục Hồ sơ.',
            style: _textScale,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          _bigButton(
            label: 'Vào Trang chủ',
            onPressed: _saving
                ? null
                : () => _complete(cefr: _resolvedCefr, viaQuiz: true),
          ),
        ],
      );
}

class _CharacterCard extends StatelessWidget {
  final String asset;
  final String name;
  final String desc;
  final bool selected;
  final VoidCallback onTap;

  const _CharacterCard({
    required this.asset,
    required this.name,
    required this.desc,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: selected ? scheme.primaryContainer : null,
      child: ListTile(
        onTap: onTap,
        leading: Image.asset(asset,
            width: 64,
            height: 64,
            cacheWidth: 160,
            gaplessPlayback: true,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(Icons.person, size: 56)),
        title: Text(name,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        subtitle: Text(desc, style: const TextStyle(fontSize: 15)),
        trailing: selected
            ? const Icon(Icons.check_circle)
            : const Icon(Icons.circle_outlined),
      ),
    );
  }
}
