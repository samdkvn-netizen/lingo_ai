import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/app_config.dart';

/// Thrown when the backend returns HTTP 429 (`QUOTA_EXCEEDED`) or when
/// `GET /v1/quota/status` indicates zero remaining calls/seconds.
class QuotaExceededException implements Exception {
  final String messageVi;
  final String code;
  final String? reason;

  const QuotaExceededException({
    required this.messageVi,
    this.code = 'QUOTA_EXCEEDED',
    this.reason,
  });

  @override
  String toString() => messageVi;
}

/// Thrown on connectivity failures, timeouts, or non-2xx backend responses
/// (other than HTTP 429 which maps to [QuotaExceededException]).
class NetworkException implements Exception {
  final String messageVi;
  final int? statusCode;
  final Object? cause;

  const NetworkException({
    required this.messageVi,
    this.statusCode,
    this.cause,
  });

  @override
  String toString() => messageVi;
}

/// Parsed response of `GET /v1/quota/status`.
class QuotaStatus {
  final String plan;
  final int? dailyLimitSeconds;
  final int? dailyLimitCalls;
  final int usedSeconds;
  final int usedCalls;
  final int? remainingSeconds;
  final int? remainingCalls;
  final String? lastResetDate;

  const QuotaStatus({
    required this.plan,
    this.dailyLimitSeconds,
    this.dailyLimitCalls,
    this.usedSeconds = 0,
    this.usedCalls = 0,
    this.remainingSeconds,
    this.remainingCalls,
    this.lastResetDate,
  });

  bool get isPremium => plan == 'premium';

  bool get isExhausted {
    if (isPremium) return false;
    final callsOut = remainingCalls != null && remainingCalls! <= 0;
    final secondsOut = remainingSeconds != null && remainingSeconds! <= 0;
    return callsOut || secondsOut;
  }

  String get exhaustedMessageVi {
    if (remainingCalls != null && remainingCalls! <= 0) {
      return 'Bạn đã dùng hết lượt gọi AI miễn phí hôm nay. '
          'Bạn vẫn có thể học từ vựng và ôn Flashcard offline nhé!';
    }
    return 'Bạn đã dùng hết thời lượng gọi AI miễn phí hôm nay. '
        'Bạn vẫn có thể học từ vựng và ôn Flashcard offline nhé!';
  }

  String get summaryVi {
    if (isPremium) {
      return 'Gói Premium: không giới hạn gọi AI hôm nay.';
    }
    final callsLeft = remainingCalls ?? 0;
    final callsTotal = dailyLimitCalls ?? AppConfig.freeCallQuotaCount;
    final secsLeft = remainingSeconds ?? 0;
    final mins = secsLeft ~/ 60;
    final secs = secsLeft % 60;
    final timeText = mins > 0
        ? (secs > 0 ? '$mins phút $secs giây' : '$mins phút')
        : '$secs giây';
    return 'Còn lại hôm nay: $callsLeft/$callsTotal lượt · $timeText.';
  }

  factory QuotaStatus.fromJson(Map<String, dynamic> json) {
    int? asNullableInt(Object? v) => v is num ? v.toInt() : null;
    int asInt(Object? v) => v is num ? v.toInt() : 0;

    return QuotaStatus(
      plan: (json['plan'] as String? ?? 'free').trim().toLowerCase(),
      dailyLimitSeconds: asNullableInt(json['daily_limit_seconds']),
      dailyLimitCalls: asNullableInt(json['daily_limit_calls']),
      usedSeconds: asInt(json['used_seconds']),
      usedCalls: asInt(json['used_calls']),
      remainingSeconds: asNullableInt(json['remaining_seconds']),
      remainingCalls: asNullableInt(json['remaining_calls']),
      lastResetDate: json['last_reset_date'] as String?,
    );
  }
}

/// Thin HTTP client for the LINGO AI FastAPI backend (`backend/`).
///
/// Manages `baseUrl`, `Authorization: Bearer <token>`, a 10-second timeout,
/// and consistent error normalization ([QuotaExceededException] for HTTP 429,
/// [NetworkException] for timeouts / connectivity / server errors).
class BackendApiClient {
  final String baseUrl;
  final String Function() tokenProvider;
  final Future<String> Function()? asyncTokenProvider;
  final http.Client _httpClient;
  final bool _ownsClient;
  final Duration timeout;

  BackendApiClient({
    String? baseUrl,
    String Function()? tokenProvider,
    this.asyncTokenProvider,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 10),
  })  : baseUrl = _normalizeBaseUrl(baseUrl ?? AppConfig.backendBaseUrl),
        tokenProvider = tokenProvider ?? (() => AppConfig.devAuthToken),
        _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Uri _uri(String path) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$normalizedPath');
  }

  /// Returns `true` only when a non-empty auth token is available (prevents
  /// background 401 Unauthorized spam for unauthenticated offline guests).
  Future<bool> hasAuthenticatedSession() async {
    final token = (asyncTokenProvider != null
            ? await asyncTokenProvider!()
            : tokenProvider())
        .trim();
    return token.isNotEmpty;
  }

  Future<Map<String, String>> _resolveHeaders({
    bool jsonContent = false,
    bool includeAuth = true,
  }) async {
    final token = includeAuth
        ? (asyncTokenProvider != null
                ? await asyncTokenProvider!()
                : tokenProvider())
            .trim()
        : '';
    return {
      'Accept': 'application/json',
      if (jsonContent) 'Content-Type': 'application/json; charset=utf-8',
      if (includeAuth && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// `GET /v1/quota/status`
  Future<QuotaStatus> getQuotaStatus() async {
    final headers = await _resolveHeaders();
    final data = await _executeJson(
      () => _httpClient.get(_uri('/v1/quota/status'), headers: headers),
    );
    return QuotaStatus.fromJson(data);
  }

  /// `POST /v1/call/turn` (JSON payload).
  Future<Map<String, dynamic>> postCallTurn(
    Map<String, dynamic> payload,
  ) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/call/turn'),
        headers: headers,
        body: jsonEncode(payload),
      ),
    );
  }

  /// `POST /v1/call/turn` (multipart/form-data) — ready for real microphone
  /// audio capture when STT mic streaming is wired.
  Future<Map<String, dynamic>> postCallTurnMultipart({
    required Map<String, String> fields,
    required List<int> audioBytes,
    String filename = 'turn.wav',
  }) async {
    final headers = await _resolveHeaders();
    final request = http.MultipartRequest('POST', _uri('/v1/call/turn'))
      ..headers.addAll(headers)
      ..fields.addAll(fields)
      ..files.add(
        http.MultipartFile.fromBytes('audio', audioBytes, filename: filename),
      );

    return _executeJson(() async {
      final streamed = await _httpClient.send(request);
      return http.Response.fromStream(streamed);
    });
  }

  /// `POST /v1/call/end` — sends ONLY aggregate counters and sanitized error
  /// tags (NEVER conversation transcripts).
  Future<Map<String, dynamic>> postCallEnd(
    Map<String, dynamic> payload,
  ) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/call/end'),
        headers: headers,
        body: jsonEncode(payload),
      ),
    );
  }

  /// `POST /v1/beta/verify-invite` — validates a Closed Beta invite code
  /// before creating a Supabase account.
  Future<Map<String, dynamic>> verifyBetaInvite({
    required String code,
    String? email,
  }) async {
    final headers = await _resolveHeaders(jsonContent: true, includeAuth: false);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/beta/verify-invite'),
        headers: headers,
        body: jsonEncode({
          'code': code.trim().toUpperCase(),
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        }),
      ),
    );
  }

  /// `POST /v1/beta/redeem-invite` — idempotently binds a Beta invite code
  /// to the authenticated user.
  Future<Map<String, dynamic>> redeemBetaInvite({required String code}) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/beta/redeem-invite'),
        headers: headers,
        body: jsonEncode({'code': code.trim().toUpperCase()}),
      ),
    );
  }

  /// `POST /v1/beta/premium-interest` — idempotently records Closed Beta
  /// interest in upgrading to Premium.
  Future<Map<String, dynamic>> postPremiumInterest({
    String source = 'profile_preview',
  }) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/beta/premium-interest'),
        headers: headers,
        body: jsonEncode({'source': source}),
      ),
    );
  }

  /// `GET /v1/vocab/sync?since_version=<int>&only_verified=<bool>`
  Future<Map<String, dynamic>> fetchVocabSync({
    required int sinceVersion,
    bool onlyVerified = false,
  }) async {
    final headers = await _resolveHeaders();
    return _executeJson(
      () => _httpClient.get(
        _uri(
          '/v1/vocab/sync?since_version=$sinceVersion&only_verified=$onlyVerified',
        ),
        headers: headers,
      ),
    );
  }

  // ── Gamification Stage B/C Endpoints ────────────────────────────────────

  Future<Map<String, dynamic>> getGamificationProfile() async {
    final headers = await _resolveHeaders();
    return _executeJson(
      () => _httpClient.get(_uri('/v1/gamification/profile'), headers: headers),
    );
  }

  Future<Map<String, dynamic>> syncGamificationEvents(
    List<Map<String, dynamic>> events,
  ) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/gamification/events/sync'),
        headers: headers,
        body: jsonEncode({'events': events}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateGamificationPrivacy({
    String? nickname,
    String? cefrGroup,
    bool? leaderboardOptIn,
  }) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.put(
        _uri('/v1/gamification/privacy'),
        headers: headers,
        body: jsonEncode({
          if (nickname != null) 'nickname': nickname,
          if (cefrGroup != null) 'cefr_group': cefrGroup,
          if (leaderboardOptIn != null) 'leaderboard_opt_in': leaderboardOptIn,
        }),
      ),
    );
  }

  Future<Map<String, dynamic>> getDailyLeaderboard({
    int page = 1,
    int pageSize = 20,
    String? cefrGroup,
  }) async {
    final headers = await _resolveHeaders();
    final cefr = (cefrGroup != null && cefrGroup.isNotEmpty)
        ? '&cefr_group=$cefrGroup'
        : '';
    return _executeJson(
      () => _httpClient.get(
        _uri('/v1/gamification/leaderboard/daily?page=$page&page_size=$pageSize$cefr'),
        headers: headers,
      ),
    );
  }

  Future<Map<String, dynamic>> getWeeklyLeaderboard({
    int page = 1,
    int pageSize = 20,
    String? cefrGroup,
  }) async {
    final headers = await _resolveHeaders();
    final cefr = (cefrGroup != null && cefrGroup.isNotEmpty)
        ? '&cefr_group=$cefrGroup'
        : '';
    return _executeJson(
      () => _httpClient.get(
        _uri('/v1/gamification/leaderboard/weekly?page=$page&page_size=$pageSize$cefr'),
        headers: headers,
      ),
    );
  }

  Future<Map<String, dynamic>> getGamificationShop() async {
    final headers = await _resolveHeaders();
    return _executeJson(
      () => _httpClient.get(_uri('/v1/gamification/shop'), headers: headers),
    );
  }

  Future<Map<String, dynamic>> getGamificationInventory() async {
    final headers = await _resolveHeaders();
    return _executeJson(
      () => _httpClient.get(_uri('/v1/gamification/inventory'), headers: headers),
    );
  }

  Future<Map<String, dynamic>> purchaseGamificationItem({
    required String itemId,
    required String eventId,
  }) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/gamification/shop/purchase'),
        headers: headers,
        body: jsonEncode({'item_id': itemId, 'event_id': eventId}),
      ),
    );
  }

  Future<Map<String, dynamic>> equipGamificationItem({
    required String itemId,
  }) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/gamification/shop/equip'),
        headers: headers,
        body: jsonEncode({'item_id': itemId}),
      ),
    );
  }

  // ── Social Phase 1 Endpoints (Friends · Cheer · Buddy Streak) ────────────

  Future<Map<String, dynamic>> getSocialOverview() async {
    final headers = await _resolveHeaders();
    return _executeJson(
      () => _httpClient.get(_uri('/v1/social/overview'), headers: headers),
    );
  }

  Future<Map<String, dynamic>> addFriendByCode(String code) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/social/friends/add'),
        headers: headers,
        body: jsonEncode({'code': code.trim().toUpperCase()}),
      ),
    );
  }

  Future<Map<String, dynamic>> sendFriendCheer({
    required String recipientId,
    required String presetCode,
  }) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/social/cheer'),
        headers: headers,
        body: jsonEncode({
          'recipient_id': recipientId,
          'preset_code': presetCode,
        }),
      ),
    );
  }

  Future<Map<String, dynamic>> startBuddyStreak(String friendId) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/social/buddy-streak/start'),
        headers: headers,
        body: jsonEncode({'friend_id': friendId}),
      ),
    );
  }

  // ── Weekend Contests Endpoints (Sprint & Sudden Death, A1/A2) ────────────

  Future<Map<String, dynamic>> getContestStatus({
    String cefrTier = 'A1',
  }) async {
    final headers = await _resolveHeaders();
    return _executeJson(
      () => _httpClient.get(
        _uri('/v1/contests/status?cefr_tier=$cefrTier'),
        headers: headers,
      ),
    );
  }

  Future<Map<String, dynamic>> submitContestAttempt({
    required String cefrTier,
    required String mode,
    required int score,
    required int totalQuestions,
    required int durationMs,
    required String displayName,
    String? attemptId,
  }) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/contests/submit'),
        headers: headers,
        body: jsonEncode({
          'cefr_tier': cefrTier,
          'mode': mode,
          'score': score,
          'total_questions': totalQuestions,
          'duration_ms': durationMs,
          'display_name': displayName,
          if (attemptId != null) 'attempt_id': attemptId,
        }),
      ),
    );
  }

  /// `POST /v1/journal/correct` — stateless 1-sentence English correction.
  Future<Map<String, dynamic>> correctJournalSentence({
    required String sentence,
    required String characterCode,
  }) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/journal/correct'),
        headers: headers,
        body: jsonEncode({
          'sentence': sentence,
          'character': characterCode,
        }),
      ),
    );
  }

  /// `POST /v1/feedback` — Mini Boss Closed Beta feedback submission.
  Future<Map<String, dynamic>> submitFeedback({
    required String category,
    required String message,
    required String screenName,
    required String appVersion,
    required String themeMode,
  }) async {
    final headers = await _resolveHeaders(jsonContent: true);
    return _executeJson(
      () => _httpClient.post(
        _uri('/v1/feedback'),
        headers: headers,
        body: jsonEncode({
          'category': category,
          'message': message,
          'screen_name': screenName,
          'app_version': appVersion,
          'theme_mode': themeMode,
        }),
      ),
    );
  }

  /// `DELETE /v1/account` — wipes server-side quota/metrics/account data.
  Future<bool> deleteAccount() async {
    final headers = await _resolveHeaders();
    final data = await _executeJson(
      () => _httpClient.delete(_uri('/v1/account'), headers: headers),
    );
    return data['deleted'] == true;
  }

  Future<Map<String, dynamic>> _executeJson(
    Future<http.Response> Function() send,
  ) async {
    http.Response response;
    try {
      response = await send().timeout(timeout);
    } on TimeoutException catch (e) {
      throw NetworkException(
        messageVi: 'Kết nối tới máy chủ bị quá thời gian. '
            'Bạn vẫn có thể học từ vựng và ôn Flashcard offline nhé!',
        cause: e,
      );
    } on SocketException catch (e) {
      throw NetworkException(
        messageVi: 'Không thể kết nối tới máy chủ LINGO AI. '
            'Kiểm tra mạng hoặc học từ vựng offline trong lúc chờ nhé!',
        cause: e,
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        messageVi: 'Không thể kết nối tới máy chủ LINGO AI. '
            'Kiểm tra mạng hoặc học từ vựng offline trong lúc chờ nhé!',
        cause: e,
      );
    } on HandshakeException catch (e) {
      throw NetworkException(
        messageVi: 'Lỗi bảo mật kết nối tới máy chủ. '
            'Vui lòng thử lại sau hoặc học từ vựng offline nhé!',
        cause: e,
      );
    }

    final decoded = _tryDecodeMap(response.body);

    if (response.statusCode == 429) {
      final detail = decoded['detail'];
      String? reason;
      String code = 'QUOTA_EXCEEDED';
      String? backendMsg;
      if (detail is Map<String, dynamic>) {
        code = (detail['code'] as String?) ?? code;
        reason = detail['reason'] as String?;
        backendMsg = detail['message'] as String?;
      }
      final fallbackMsg = reason == 'DAILY_SECONDS_LIMIT'
          ? 'Bạn đã dùng hết thời lượng gọi AI miễn phí hôm nay.'
          : 'Bạn đã dùng hết số lượt gọi AI miễn phí hôm nay.';
      final baseMsg =
          (backendMsg != null && backendMsg.trim().isNotEmpty)
              ? backendMsg.trim()
              : fallbackMsg;
      throw QuotaExceededException(
        messageVi:
            '$baseMsg Bạn vẫn có thể học từ vựng và ôn Flashcard offline nhé!',
        code: code,
        reason: reason,
      );
    }

    if (response.statusCode == 401) {
      throw const NetworkException(
        messageVi: 'Phiên xác thực không hợp lệ hoặc đã hết hạn. '
            'Bạn vẫn có thể học từ vựng offline bình thường nhé!',
        statusCode: 401,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = decoded['detail'];
      String? backendMsg;
      if (detail is Map<String, dynamic>) {
        backendMsg = detail['message'] as String?;
      }
      throw NetworkException(
        messageVi: (backendMsg != null && backendMsg.trim().isNotEmpty)
            ? backendMsg.trim()
            : 'Máy chủ tạm thời gặp sự cố (mã ${response.statusCode}). '
                'Bạn có thể học từ vựng offline và thử lại sau nhé!',
        statusCode: response.statusCode,
      );
    }

    return decoded;
  }

  Map<String, dynamic> _tryDecodeMap(String raw) {
    if (raw.trim().isEmpty) return const {};
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map<String, dynamic>) return parsed;
      return const {};
    } catch (_) {
      return const {};
    }
  }

  void close() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}
