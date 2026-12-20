/// Runtime & release configuration for LINGO AI MVP v1.0.
///
/// Closed Beta default: `ONLY_VERIFIED_VOCAB = false` so unverified beta packs
/// can be tested offline immediately.
/// Before Google Play production release, flip [kOnlyVerifiedVocab] to `true`
/// or build with `--dart-define=ONLY_VERIFIED_VOCAB=true`.
class AppConfig {
  const AppConfig._();

  /// Set to `true` for production release to only display manually verified words.
  static const bool onlyVerifiedVocab = bool.fromEnvironment(
    'ONLY_VERIFIED_VOCAB',
    defaultValue: false,
  );

  /// Bundled offline-first A1–A2 vocabulary pack (300 words, 30 days × 10/day).
  static const String vocabAssetPath =
      'assets/data/vocab_en_a1_a2_beta_300.json';

  /// Flexible daily study pace options (words/day).
  static const List<int> supportedDailyWordGoals = [5, 10, 15, 20];
  static const int defaultDailyWordGoal = 10;

  /// Closed Beta feature flag. When `true`, Profile shows the hidden
  /// "Restart Onboarding" debug entry and both Milo & Rex stay free.
  /// Flip to `false` (or `--dart-define=CLOSED_BETA=false`) for production.
  static const bool closedBetaMode = bool.fromEnvironment(
    'CLOSED_BETA',
    defaultValue: true,
  );

  /// Retention window for `local_post_call_reports` (Learning Mode only).
  /// Spec: `created_at + 14 days`, configurable within 7–30 days.
  static const int reportRetentionDays = 14;
  static const int reportRetentionMinDays = 7;
  static const int reportRetentionMaxDays = 30;

  /// Free plan (Closed Beta) AI-call quota shown in Profile & Privacy.
  static const int freeCallQuotaSecondsMin = 180; // 3 minutes
  static const int freeCallQuotaSecondsMax = 600; // 10 minutes
  static const int freeCallQuotaCount = 3;

  /// Supported CEFR placement results for MVP v1.0.
  static const List<String> supportedCefrLevels = ['A1', 'A2'];

  /// Onboarding placement quiz: score >= passThreshold (of questionCount)
  /// places the learner at A2; otherwise A1.
  static const int placementQuestionCount = 5;
  static const int placementPassThreshold = 4;

  /// Toggle between zero-cost offline `MockAiCallService` (`false`, default)
  /// and remote FastAPI `RemoteAiCallService` (`true`).
  /// Enable via `--dart-define=USE_REMOTE_BACKEND=true`.
  static const bool useRemoteBackend = bool.fromEnvironment(
    'USE_REMOTE_BACKEND',
    defaultValue: false,
  );

  /// Base URL of the FastAPI backend (`backend/`).
  /// Default targets Android Emulator loopback (`http://10.0.2.2:8000`).
  /// Override via `--dart-define=BACKEND_BASE_URL=http://127.0.0.1:8000`.
  static const String backendBaseUrl = String.fromEnvironment(
    'BACKEND_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  /// Non-secret development bearer token used ONLY when the FastAPI backend
  /// runs with `ENV=dev` and `AUTH_MODE=mock` before real Supabase Auth is
  /// wired. Override via `--dart-define=DEV_AUTH_TOKEN=mock:<user_id>`.
  static const String devAuthToken = String.fromEnvironment(
    'DEV_AUTH_TOKEN',
    defaultValue: 'mock:dev-user',
  );

  /// Public Supabase project URL (e.g. `https://<ref>.supabase.co`).
  /// Supplied at build time via `--dart-define=SUPABASE_URL=...`.
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  /// Public Supabase anon key (safe to ship in mobile client; RLS enforced).
  /// Supplied at build time via `--dart-define=SUPABASE_ANON_KEY=...`.
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  /// When `true`, Onboarding requires Email Sign-In / Sign-Up + Beta Invite
  /// verification before entering the app. Defaults to `true` automatically
  /// when `SUPABASE_URL` and `SUPABASE_ANON_KEY` are configured.
  static const bool requireBetaAuthFlag = bool.fromEnvironment(
    'REQUIRE_BETA_AUTH',
    defaultValue: false,
  );

  static bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static bool get requireBetaAuth => requireBetaAuthFlag || hasSupabaseConfig;
}
