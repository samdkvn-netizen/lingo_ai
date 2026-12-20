import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/app_config.dart';

/// Authenticated session cached locally in SQLite so learners can keep
/// studying offline seamlessly after signing in once.
class AuthSession {
  final String userId;
  final String email;
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String? inviteCode;

  const AuthSession({
    required this.userId,
    required this.email,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.inviteCode,
  });

  bool get isExpiredOrExpiringSoon =>
      DateTime.now().toUtc().isAfter(
            expiresAt.toUtc().subtract(const Duration(seconds: 60)),
          );

  Map<String, Object?> toDbRow() => {
        'id': 1,
        'user_id': userId,
        'email': email,
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt.toUtc().toIso8601String(),
        'invite_code': inviteCode,
      };

  factory AuthSession.fromDbRow(Map<String, Object?> row) {
    final rawExpiry = row['expires_at'] as String?;
    return AuthSession(
      userId: (row['user_id'] as String? ?? '').trim(),
      email: (row['email'] as String? ?? '').trim(),
      accessToken: (row['access_token'] as String? ?? '').trim(),
      refreshToken: (row['refresh_token'] as String? ?? '').trim(),
      expiresAt: DateTime.tryParse(rawExpiry ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      inviteCode: row['invite_code'] as String?,
    );
  }
}

class AuthFailureException implements Exception {
  final String messageVi;
  final int? statusCode;

  const AuthFailureException(this.messageVi, {this.statusCode});

  @override
  String toString() => messageVi;
}

/// Lightweight, offline-first Supabase Auth client using GoTrue REST API +
/// SQLite session persistence (zero heavy SDK dependency, 100% compatible with
/// `backend/app/auth.py` JWT verification).
class SupabaseAuthService {
  static const String _dbName = 'lingo_ai_vocab.db';
  static const String _table = 'auth_session';

  final String supabaseUrl;
  final String supabaseAnonKey;
  final http.Client _httpClient;
  final bool _ownsClient;
  final Future<Database> Function()? _databaseOpener;
  final Duration timeout;

  Database? _db;
  AuthSession? _cachedSession;

  SupabaseAuthService({
    String? supabaseUrl,
    String? supabaseAnonKey,
    http.Client? httpClient,
    Future<Database> Function()? databaseOpener,
    this.timeout = const Duration(seconds: 12),
  })  : supabaseUrl = _normalizeUrl(supabaseUrl ?? AppConfig.supabaseUrl),
        supabaseAnonKey = (supabaseAnonKey ?? AppConfig.supabaseAnonKey).trim(),
        _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _databaseOpener = databaseOpener;

  bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  AuthSession? get currentSession => _cachedSession;

  static String _normalizeUrl(String raw) {
    final trimmed = raw.trim();
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  Future<Database> _database() async {
    if (_db != null && _db!.isOpen) return _db!;
    final opener = _databaseOpener;
    if (opener != null) {
      _db = await opener();
    } else {
      final dbDir = await getDatabasesPath();
      _db = await openDatabase(
        p.join(dbDir, _dbName),
        version: 1,
        onCreate: (db, version) async => _ensureTable(db),
      );
    }
    await _ensureTable(_db!);
    return _db!;
  }

  static Future<void> _ensureTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_table (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        user_id TEXT NOT NULL,
        email TEXT NOT NULL,
        access_token TEXT NOT NULL,
        refresh_token TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        invite_code TEXT
      )
    ''');
  }

  /// Loads cached session from SQLite (works 100% offline).
  Future<AuthSession?> loadCachedSession() async {
    final db = await _database();
    final rows = await db.query(_table, where: 'id = 1', limit: 1);
    if (rows.isEmpty) {
      _cachedSession = null;
      return null;
    }
    _cachedSession = AuthSession.fromDbRow(rows.first);
    return _cachedSession;
  }

  Future<void> _saveSession(AuthSession session) async {
    final db = await _database();
    await db.insert(
      _table,
      session.toDbRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _cachedSession = session;
  }

  /// Returns a valid bearer token (auto-refreshing when online if expired),
  /// or falls back to [AppConfig.devAuthToken] in local dev mode.
  Future<String> getValidAccessToken() async {
    final session = _cachedSession ?? await loadCachedSession();
    if (session == null) {
      return AppConfig.devAuthToken;
    }
    if (!session.isExpiredOrExpiringSoon || !isConfigured || session.refreshToken.isEmpty) {
      return session.accessToken;
    }
    try {
      final refreshed = await refreshSession(session.refreshToken, inviteCode: session.inviteCode);
      return refreshed.accessToken;
    } catch (_) {
      // Offline or transient failure: return cached token so offline UI stays intact.
      return session.accessToken;
    }
  }

  /// Email + Password sign in via Supabase GoTrue (`/auth/v1/token?grant_type=password`).
  Future<AuthSession> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isConfigured) {
      final devSession = _createMockDevSession(normalizedEmail);
      await _saveSession(devSession);
      return devSession;
    }

    final payload = await _postJson(
      '/auth/v1/token?grant_type=password',
      {'email': normalizedEmail, 'password': password},
    );
    final session = _parseGoTrueSession(payload, fallbackEmail: normalizedEmail);
    await _saveSession(session);
    return session;
  }

  /// Email + Password sign up via Supabase GoTrue (`/auth/v1/signup`).
  Future<AuthSession> signUpWithPassword({
    required String email,
    required String password,
    String? inviteCode,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isConfigured) {
      final devSession = _createMockDevSession(normalizedEmail, inviteCode: inviteCode);
      await _saveSession(devSession);
      return devSession;
    }

    final payload = await _postJson(
      '/auth/v1/signup',
      {
        'email': normalizedEmail,
        'password': password,
        if (inviteCode != null && inviteCode.trim().isNotEmpty)
          'data': {'beta_invite_code': inviteCode.trim().toUpperCase()},
      },
    );
    if ((payload['access_token'] as String? ?? '').isEmpty) {
      throw const AuthFailureException(
        'Tài khoản đã tạo! Vui lòng mở email xác nhận rồi quay lại đăng nhập.',
      );
    }
    final session = _parseGoTrueSession(
      payload,
      fallbackEmail: normalizedEmail,
      inviteCode: inviteCode,
    );
    await _saveSession(session);
    return session;
  }

  /// Sends a 6-digit Email OTP code via Supabase GoTrue (`/auth/v1/otp`).
  Future<void> requestEmailOtp({required String email}) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isConfigured) return;
    await _postJson('/auth/v1/otp', {'email': normalizedEmail, 'create_user': true});
  }

  /// Verifies an Email OTP code via Supabase GoTrue (`/auth/v1/verify`).
  Future<AuthSession> verifyEmailOtp({
    required String email,
    required String otpCode,
    String? inviteCode,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isConfigured) {
      final devSession = _createMockDevSession(normalizedEmail, inviteCode: inviteCode);
      await _saveSession(devSession);
      return devSession;
    }
    final payload = await _postJson(
      '/auth/v1/verify',
      {
        'email': normalizedEmail,
        'token': otpCode.trim(),
        'type': 'email',
      },
    );
    final session = _parseGoTrueSession(
      payload,
      fallbackEmail: normalizedEmail,
      inviteCode: inviteCode,
    );
    await _saveSession(session);
    return session;
  }

  /// Refreshes an expired JWT using `refresh_token`.
  Future<AuthSession> refreshSession(
    String refreshToken, {
    String? inviteCode,
  }) async {
    final payload = await _postJson(
      '/auth/v1/token?grant_type=refresh_token',
      {'refresh_token': refreshToken},
    );
    final session = _parseGoTrueSession(
      payload,
      fallbackEmail: _cachedSession?.email ?? '',
      inviteCode: inviteCode ?? _cachedSession?.inviteCode,
    );
    await _saveSession(session);
    return session;
  }

  Future<void> signOut() async {
    final token = _cachedSession?.accessToken;
    if (isConfigured && token != null && token.isNotEmpty) {
      try {
        await _httpClient
            .post(
              Uri.parse('$supabaseUrl/auth/v1/logout'),
              headers: {
                'apikey': supabaseAnonKey,
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(timeout);
      } catch (_) {
        // Best-effort remote logout; always clear local session.
      }
    }
    final db = await _database();
    await db.delete(_table);
    _cachedSession = null;
  }

  AuthSession _createMockDevSession(String email, {String? inviteCode}) {
    final slug = email.replaceAll(RegExp(r'[^a-z0-9]'), '-');
    final userId = slug.isEmpty ? 'dev-user' : 'beta-$slug';
    return AuthSession(
      userId: userId,
      email: email,
      accessToken: 'mock:$userId',
      refreshToken: '',
      expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
      inviteCode: inviteCode?.trim().toUpperCase(),
    );
  }

  AuthSession _parseGoTrueSession(
    Map<String, dynamic> payload, {
    required String fallbackEmail,
    String? inviteCode,
  }) {
    final accessToken = (payload['access_token'] as String? ?? '').trim();
    final refreshToken = (payload['refresh_token'] as String? ?? '').trim();
    final expiresIn = (payload['expires_in'] as num?)?.toInt() ?? 3600;
    final userMap = payload['user'] is Map<String, dynamic>
        ? payload['user'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final userId = (userMap['id'] as String? ?? '').trim();
    final email = (userMap['email'] as String? ?? fallbackEmail).trim().toLowerCase();

    if (accessToken.isEmpty || userId.isEmpty) {
      throw const AuthFailureException('Không nhận được phiên đăng nhập hợp lệ từ Supabase.');
    }

    return AuthSession(
      userId: userId,
      email: email,
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
      inviteCode: inviteCode?.trim().toUpperCase(),
    );
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _httpClient
          .post(
            Uri.parse('$supabaseUrl$path'),
            headers: {
              'apikey': supabaseAnonKey,
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);

      Map<String, dynamic> decoded = const {};
      if (response.body.isNotEmpty) {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }

      final errMsg = (decoded['msg'] ??
              decoded['error_description'] ??
              decoded['message'] ??
              'Đăng nhập thất bại (${response.statusCode}).')
          .toString();
      throw AuthFailureException(errMsg, statusCode: response.statusCode);
    } on AuthFailureException {
      rethrow;
    } on TimeoutException {
      throw const AuthFailureException('Kết nối Supabase quá hạn. Vui lòng thử lại.');
    } on SocketException {
      throw const AuthFailureException('Không có kết nối mạng để đăng nhập.');
    } on http.ClientException {
      throw const AuthFailureException('Không thể kết nối tới máy chủ xác thực.');
    }
  }

  Future<void> dispose() async {
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}
