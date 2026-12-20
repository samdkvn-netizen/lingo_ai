import 'dart:async';

import 'package:flutter/material.dart';

import 'core/app_config.dart';
import 'core/audio/vocab_audio_service.dart';
import 'core/theme.dart';
import 'core/widgets/lingo_floating_nav_bar.dart';
import 'core/widgets/lingo_motion.dart';
import 'data/remote/backend_api_client.dart';
import 'data/remote/supabase_auth_service.dart';
import 'features/ai_call/data/ai_call_service.dart';
import 'features/ai_call/data/remote_ai_call_service.dart';
import 'features/ai_call/presentation/avatar_2d_widget.dart';
import 'features/ai_call/presentation/pre_call_lobby.dart';
import 'features/feedback/data/feedback_queue_repository.dart';
import 'features/feedback/presentation/mini_boss_feedback_overlay.dart';
import 'features/gamification/data/gamification_database.dart';
import 'features/gamification/data/gamification_engine.dart';
import 'features/gamification/data/gamification_sync_service.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/onboarding/presentation/onboarding_flow.dart';
import 'features/profile/data/user_profile_repository.dart';
import 'features/profile/presentation/profile_screen.dart';
import 'features/progress/presentation/progress_screen.dart';
import 'features/vocabulary/data/vocab_repository.dart';
import 'features/vocabulary/data/vocab_sync_service.dart';
import 'features/vocabulary/presentation/learn_hub_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LingoApp());
}

class LingoApp extends StatefulWidget {
  final VocabRepository? vocabRepository;
  final VocabAudioService? vocabAudioService;
  final SqliteUserProfileRepository? profileRepository;
  final BackendApiClient? backendApiClient;
  final AiCallService? aiCallService;

  const LingoApp({
    super.key,
    this.vocabRepository,
    this.vocabAudioService,
    this.profileRepository,
    this.backendApiClient,
    this.aiCallService,
  });

  @override
  State<LingoApp> createState() => _LingoAppState();
}

class _LingoAppState extends State<LingoApp> {
  ThemeMode _themeMode = ThemeMode.system;
  double _fontScale = 1.0;

  void _applyDisplayPrefs(UserProfile profile) {
    LingoHaptics.enabled = profile.hapticsEnabled;
    final nextTheme = profile.resolvedThemeMode;
    final nextScale = profile.fontScaleFactor;
    if (nextTheme == _themeMode && nextScale == _fontScale) return;
    setState(() {
      _themeMode = nextTheme;
      _fontScale = nextScale;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LINGO AI',
      debugShowCheckedModeBanner: false,
      theme: LingoTheme.light(),
      darkTheme: LingoTheme.dark(),
      themeMode: _themeMode,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final combinedScale = mq.textScaler.scale(1.0) * _fontScale;
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(combinedScale.clamp(0.85, 1.6)),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: HomeShell(
        vocabRepository: widget.vocabRepository,
        vocabAudioService: widget.vocabAudioService,
        profileRepository: widget.profileRepository,
        backendApiClient: widget.backendApiClient,
        aiCallService: widget.aiCallService,
        onDisplayPrefsChanged: _applyDisplayPrefs,
      ),
    );
  }
}

/// MVP v1.0 shell — 5 tabs: Home + Learn + AI + Progress + Profile.
/// Shows the first-launch Onboarding flow when `onboarding_completed` is
/// unset/false, and auto-purges expired local post-call reports on open.
class HomeShell extends StatefulWidget {
  final VocabRepository? vocabRepository;
  final VocabAudioService? vocabAudioService;
  final SqliteUserProfileRepository? profileRepository;
  final BackendApiClient? backendApiClient;
  final AiCallService? aiCallService;
  final ValueChanged<UserProfile>? onDisplayPrefsChanged;

  const HomeShell({
    super.key,
    this.vocabRepository,
    this.vocabAudioService,
    this.profileRepository,
    this.backendApiClient,
    this.aiCallService,
    this.onDisplayPrefsChanged,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final VocabRepository _repo;
  late final bool _ownsRepo;
  late final VocabAudioService _audio;
  late final bool _ownsAudio;
  late final SqliteUserProfileRepository _profileRepo;
  late final bool _ownsProfileRepo;
  late final GamificationDatabase _gamificationDb;
  late final GamificationEngine _gamificationEngine;
  late final SupabaseAuthService _authService;
  late final BackendApiClient? _backendClient;
  late final bool _ownsBackendClient;
  late final AiCallService _aiCallService;

  bool _checkingOnboarding = true;
  bool _needsOnboarding = false;
  UserProfile? _profile;
  int _selectedTabIndex = 0;
  bool _precachedCharacters = false;
  final ValueNotifier<int> _refreshTick = ValueNotifier<int>(0);

  static const List<String> _miloPngAssets = [
    'assets/images/characters/milo_idle.png',
    'assets/images/characters/milo_speaking.png',
    'assets/images/characters/milo_happy.png',
    'assets/images/characters/milo_confused.png',
  ];

  static const List<String> _rexPngAssets = [
    'assets/images/characters/rex_idle.png',
    'assets/images/characters/rex_speaking.png',
    'assets/images/characters/rex_tease.png',
    'assets/images/characters/rex_confused.png',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precachedCharacters) {
      _precachedCharacters = true;
      // Precache only the active character's 4 PNGs at bounded width (480px)
      // to keep startup RAM lean on Redmi 13C.
      final assets = _profile?.selectedCharacterCode == 'fox_strict'
          ? _rexPngAssets
          : _miloPngAssets;
      for (final asset in assets) {
        try {
          unawaited(
            precacheImage(
              ResizeImage(AssetImage(asset), width: 480),
              context,
            ).catchError((_) {}),
          );
        } catch (_) {}
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _ownsRepo = widget.vocabRepository == null;
    _repo = widget.vocabRepository ??
        SqliteVocabRepository(
          assetPath: AppConfig.vocabAssetPath,
          defaultOnlyVerified: AppConfig.onlyVerifiedVocab,
        );
    _ownsAudio = widget.vocabAudioService == null;
    _audio = widget.vocabAudioService ?? FlutterTtsVocabAudioService();
    _ownsProfileRepo = widget.profileRepository == null;
    _profileRepo = widget.profileRepository ?? SqliteUserProfileRepository();
    _gamificationDb = GamificationDatabase();
    _gamificationEngine = GamificationEngine(database: _gamificationDb);
    _authService = SupabaseAuthService();
    _ownsBackendClient =
        widget.backendApiClient == null &&
        (AppConfig.useRemoteBackend || AppConfig.requireBetaAuth);
    _backendClient = widget.backendApiClient ??
        (_ownsBackendClient
            ? BackendApiClient(
                asyncTokenProvider: _authService.getValidAccessToken,
              )
            : null);
    final remoteClient = _backendClient;
    _aiCallService = widget.aiCallService ??
        ((AppConfig.useRemoteBackend && remoteClient != null)
            ? RemoteAiCallService(apiClient: remoteClient)
            : MockAiCallService());
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    // Pre-seed SQLite offline vocabulary pack on first launch.
    await _repo.ensureSeeded();
    // Load cached Supabase auth session (works 100% offline).
    try {
      await _authService.loadCachedSession();
    } catch (_) {
      // Non-fatal: offline fallback remains usable.
    }
    // Best-effort background sync ONLY when a valid auth token exists
    // (prevents 401 Unauthorized spam for offline guest profiles).
    final remoteClient = _backendClient;
    if (remoteClient != null && await remoteClient.hasAuthenticatedSession()) {
      unawaited(
        VocabSyncService(repository: _repo, apiClient: remoteClient)
            .syncIfAvailable(),
      );
      unawaited(
        GamificationSyncService(
          engine: _gamificationEngine,
          apiClient: remoteClient,
        ).flushOfflineQueue(),
      );
      unawaited(() async {
        final fq = FeedbackQueueRepository();
        try {
          await fq.flushPending(remoteClient);
        } catch (_) {
        } finally {
          await fq.close();
        }
      }());
    }
    // Auto-purge expired Learning Mode post-call reports on every app open.
    try {
      await _profileRepo.purgeExpiredReports();
    } catch (_) {
      // Non-fatal: continue even if cleanup fails.
    }
    UserProfile profile;
    String? streakFreezeMessage;
    try {
      final freezeResult = await _profileRepo.applyStreakFreezeIfNeeded();
      profile = freezeResult.profile;
      if (freezeResult.freezeApplied) {
        streakFreezeMessage = freezeResult.messageVi;
      }
    } catch (_) {
      profile = const UserProfile();
    }
    if (!mounted) return;
    widget.onDisplayPrefsChanged?.call(profile);
    setState(() {
      _profile = profile;
      _needsOnboarding = !profile.onboardingCompleted;
      _checkingOnboarding = false;
    });
    if (streakFreezeMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(streakFreezeMessage!)));
      });
    }
    if (_needsOnboarding) {
      await _showOnboarding();
    }
  }

  Future<void> _showOnboarding() async {
    final result = await Navigator.of(context).push<OnboardingResult>(
      MaterialPageRoute(
        builder: (_) => OnboardingFlow(
          vocabRepository: _repo,
          profileRepository: _profileRepo,
          authService: _authService,
          backendApiClient: _backendClient,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      final remoteClient = _backendClient;
      if (remoteClient != null) {
        unawaited(
          VocabSyncService(repository: _repo, apiClient: remoteClient)
              .syncIfAvailable(),
        );
      }
      widget.onDisplayPrefsChanged?.call(result.profile);
      setState(() {
        _profile = result.profile;
        _needsOnboarding = false;
      });
    }
  }

  Future<void> _reloadProfile() async {
    UserProfile profile;
    try {
      profile = await _profileRepo.loadProfile();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    widget.onDisplayPrefsChanged?.call(profile);
    setState(() => _profile = profile);
    _refreshTick.value++;
    if (!profile.onboardingCompleted) {
      await _showOnboarding();
    }
  }

  @override
  void dispose() {
    if (_ownsAudio) {
      _audio.dispose();
    }
    if (_ownsRepo && _repo is SqliteVocabRepository) {
      _repo.close();
    }
    if (_ownsProfileRepo) {
      _profileRepo.closeInternal();
    }
    _gamificationDb.closeInternal();
    _authService.dispose();
    _refreshTick.dispose();
    if (_ownsBackendClient) {
      _backendClient?.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingOnboarding) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: const Text('LINGO AI'),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          IndexedStack(
            index: _selectedTabIndex,
            children: [
              TickerMode(
                enabled: _selectedTabIndex == 0,
                child: HomeScreen(
                  vocabRepository: _repo,
                  audioService: _audio,
                  aiCallService: _aiCallService,
                  profileRepository: _profileRepo,
                  gamificationEngine: _gamificationEngine,
                  gamificationDatabase: _gamificationDb,
                  backendApiClient: _backendClient,
                  profile: _profile,
                  onProfileUpdated: _reloadProfile,
                ),
              ),
              TickerMode(
                enabled: _selectedTabIndex == 1,
                child: LearnHubScreen(
                  repository: _repo,
                  audioService: _audio,
                  profileRepository: _profileRepo,
                  gamificationEngine: _gamificationEngine,
                  aiCallService: _aiCallService,
                  defaultCharacter:
                      _profile?.selectedCharacterCode == 'fox_strict'
                          ? LingoCharacter.rex
                          : LingoCharacter.milo,
                  onProfileUpdated: _reloadProfile,
                ),
              ),
              TickerMode(
                enabled: _selectedTabIndex == 2,
                child: PreCallLobbyView(
                  vocabRepository: _repo,
                  audioService: _audio,
                  aiCallService: _aiCallService,
                  profileRepository: _profileRepo,
                  gamificationEngine: _gamificationEngine,
                  backendApiClient: _backendClient,
                  initialCharacter:
                      _profile?.selectedCharacterCode == 'fox_strict'
                          ? LingoCharacter.rex
                          : LingoCharacter.milo,
                  onCallCompleted: _reloadProfile,
                ),
              ),
              TickerMode(
                enabled: _selectedTabIndex == 3,
                child: ProgressScreen(
                  vocabRepository: _repo,
                  profileRepository: _profileRepo,
                  gamificationEngine: _gamificationEngine,
                  backendApiClient: _backendClient,
                ),
              ),
              TickerMode(
                enabled: _selectedTabIndex == 4,
                child: ProfileScreen(
                  profile: _profile ?? const UserProfile(),
                  profileRepository: _profileRepo,
                  onProfileChanged: _reloadProfile,
                  backendApiClient: _backendClient,
                  gamificationEngine: _gamificationEngine,
                  gamificationDatabase: _gamificationDb,
                  vocabRepository: _repo,
                ),
              ),
            ],
          ),
          MiniBossFloatingMascot(
            visible: (_profile?.miniBossEnabled ?? true) &&
                _selectedTabIndex != 2,
            screenName: const [
              'Home',
              'Learn',
              'AI',
              'Progress',
              'Profile',
            ][_selectedTabIndex.clamp(0, 4)],
            backendApiClient: _backendClient,
          ),
        ],
      ),
      bottomNavigationBar: LingoFloatingNavBar(
        selectedIndex: _selectedTabIndex,
        onSelected: (idx) {
          if (idx == _selectedTabIndex) return;
          setState(() => _selectedTabIndex = idx);
        },
      ),
    );
  }
}
