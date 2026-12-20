import 'package:flutter/material.dart';

import '../../../data/remote/backend_api_client.dart';
import '../../../data/remote/supabase_auth_service.dart';

/// Closed Beta authentication step (Email + Password or Email OTP + Invite Code
/// gate on registration). Once signed in, the session is cached locally in
/// SQLite so learners can study offline seamlessly.
class BetaAuthStep extends StatefulWidget {
  final SupabaseAuthService authService;
  final BackendApiClient? backendApiClient;
  final ValueChanged<AuthSession> onAuthenticated;

  const BetaAuthStep({
    super.key,
    required this.authService,
    this.backendApiClient,
    required this.onAuthenticated,
  });

  @override
  State<BetaAuthStep> createState() => _BetaAuthStepState();
}

class _BetaAuthStepState extends State<BetaAuthStep> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _inviteController = TextEditingController();
  final _otpController = TextEditingController();

  bool _isSignUp = true;
  bool _useOtpMode = false;
  bool _otpSent = false;
  bool _busy = false;
  String? _errorVi;
  String? _infoVi;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _inviteController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final inviteCode = _inviteController.text.trim().toUpperCase();

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorVi = 'Vui lòng nhập địa chỉ email hợp lệ.');
      return;
    }

    if (_isSignUp && inviteCode.length < 3) {
      setState(() => _errorVi = 'Vui lòng nhập mã mời Closed Beta hợp lệ.');
      return;
    }

    if (!_useOtpMode && password.length < 6) {
      setState(() => _errorVi = 'Mật khẩu cần tối thiểu 6 ký tự.');
      return;
    }

    setState(() {
      _busy = true;
      _errorVi = null;
      _infoVi = null;
    });

    try {
      // 1. Validate Beta invite code before creating a new account.
      if (_isSignUp && widget.backendApiClient != null) {
        await widget.backendApiClient!.verifyBetaInvite(
          code: inviteCode,
          email: email,
        );
      }

      AuthSession session;
      if (_useOtpMode) {
        if (!_otpSent) {
          await widget.authService.requestEmailOtp(email: email);
          if (!mounted) return;
          setState(() {
            _otpSent = true;
            _busy = false;
            _infoVi = 'Đã gửi mã OTP 6 số tới $email. Vui lòng kiểm tra hộp thư.';
          });
          return;
        }
        final otp = _otpController.text.trim();
        if (otp.length < 6) {
          setState(() {
            _busy = false;
            _errorVi = 'Vui lòng nhập đủ 6 số mã OTP.';
          });
          return;
        }
        session = await widget.authService.verifyEmailOtp(
          email: email,
          otpCode: otp,
          inviteCode: _isSignUp ? inviteCode : null,
        );
      } else if (_isSignUp) {
        session = await widget.authService.signUpWithPassword(
          email: email,
          password: password,
          inviteCode: inviteCode,
        );
      } else {
        session = await widget.authService.signInWithPassword(
          email: email,
          password: password,
        );
      }

      // 2. Idempotently bind invite code to authenticated user on backend.
      if (_isSignUp && inviteCode.isNotEmpty && widget.backendApiClient != null) {
        try {
          await widget.backendApiClient!.redeemBetaInvite(code: inviteCode);
        } catch (_) {
          // Non-fatal if offline after auth; can be reconciled later.
        }
      }

      if (!mounted) return;
      widget.onAuthenticated(session);
    } on AuthFailureException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorVi = e.messageVi;
      });
    } on NetworkException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorVi = e.messageVi;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorVi = 'Có lỗi xảy ra khi xác thực. Vui lòng thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      children: [
        const SizedBox(height: 8),
        Text(
          _isSignUp ? 'Tham gia Closed Beta' : 'Đăng nhập tài khoản',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Đăng nhập một lần để đồng bộ XP, Chuỗi ngày học và hạn mức gọi AI. '
          'Sau khi đăng nhập, bạn vẫn học từ vựng offline bình thường.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment<bool>(value: true, label: Text('Đăng ký Beta')),
            ButtonSegment<bool>(value: false, label: Text('Đã có tài khoản')),
          ],
          selected: {_isSignUp},
          onSelectionChanged: _busy
              ? null
              : (values) => setState(() {
                    _isSignUp = values.first;
                    _errorVi = null;
                    _infoVi = null;
                    _otpSent = false;
                  }),
        ),
        const SizedBox(height: 16),
        if (_isSignUp) ...[
          TextField(
            key: const Key('beta_invite_code_field'),
            controller: _inviteController,
            textCapitalization: TextCapitalization.characters,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: 'Mã mời Closed Beta',
              hintText: 'Ví dụ: BETA-LINGO-2026',
              prefixIcon: Icon(Icons.vpn_key_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          key: const Key('beta_email_field'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Email',
            hintText: 'ban@example.com',
            prefixIcon: Icon(Icons.email_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        if (!_useOtpMode)
          TextField(
            key: const Key('beta_password_field'),
            controller: _passwordController,
            obscureText: true,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: 'Mật khẩu',
              hintText: 'Tối thiểu 6 ký tự',
              prefixIcon: Icon(Icons.lock_outline),
              border: OutlineInputBorder(),
            ),
          )
        else if (_otpSent)
          TextField(
            key: const Key('beta_otp_field'),
            controller: _otpController,
            keyboardType: TextInputType.number,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: 'Mã OTP (6 số trong email)',
              prefixIcon: Icon(Icons.pin_outlined),
              border: OutlineInputBorder(),
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _useOtpMode = !_useOtpMode;
                      _otpSent = false;
                      _errorVi = null;
                      _infoVi = null;
                    }),
            child: Text(
              _useOtpMode ? 'Dùng Email + Mật khẩu' : 'Đăng nhập bằng mã Email OTP',
            ),
          ),
        ),
        if (_errorVi != null) ...[
          const SizedBox(height: 8),
          Semantics(
            container: true,
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _errorVi!,
                style: TextStyle(color: theme.colorScheme.onErrorContainer),
              ),
            ),
          ),
        ],
        if (_infoVi != null) ...[
          const SizedBox(height: 8),
          Semantics(
            container: true,
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _infoVi!,
                style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: FilledButton(
            key: const Key('beta_auth_submit_button'),
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Text(
                    _useOtpMode
                        ? (_otpSent ? 'Xác nhận mã OTP' : 'Gửi mã OTP qua Email')
                        : (_isSignUp ? 'Đăng ký & Tiếp tục' : 'Đăng nhập'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
          ),
        ),
      ],
    );
  }
}
