import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../services/biometric_service.dart';
import '../../services/session_storage.dart';
import '../../utils/validators.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import '../admin/admin_login_screen.dart';
import 'forgot_password_screen.dart';
import 'terms_screen.dart';

/// ONE common Login / Register page for customers AND providers.
/// Layout: form -> main button -> switch button (Login <-> Register) -> "or" -> Google.
class AuthScreen extends StatefulWidget {
  final bool sessionExpired;
  const AuthScreen({super.key, this.sessionExpired = false});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isLogin = true;
  bool _acceptTerms = false;
  final _loginKey = GlobalKey<FormState>();
  final _regKey = GlobalKey<FormState>();

  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _confirm = TextEditingController();

  /// Saved fingerprint quick-login on this phone (null = not set up).
  ({String token, String email, String name})? _bio;

  @override
  void initState() {
    super.initState();
    _loadBio();
    if (widget.sessionExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your session has expired. Please log in again.')));
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_email, _password, _name, _phone, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _login() async {
    if (!_loginKey.currentState!.validate()) return;
    await context.read<AuthProvider>().login(_email.text, _password.text);
    if (mounted) routeAfterAuth(context);
  }

  Future<void> _register() async {
    if (!_regKey.currentState!.validate()) return;
    if (!_acceptTerms) throw Exception('Please accept the Terms and Conditions to continue');
    await context.read<AuthProvider>().register(
          fullName: _name.text,
          email: _email.text,
          phone: _phone.text,
          password: _password.text,
        );
    if (mounted) routeAfterAuth(context);
  }

  Future<void> _loadBio() async {
    final bio = await SessionStorage.readBio();
    final available = bio != null && await BiometricService.isAvailable();
    if (mounted) setState(() => _bio = available ? bio : null);
  }

  Future<void> _fingerprintLogin() async {
    final ok = await BiometricService.authenticate(reason: 'Log in to Smart Serve');
    if (!ok) throw ApiException('Fingerprint check failed. Try again or use your password.');
    if (!mounted) return;
    try {
      await context.read<AuthProvider>().loginWithBiometric();
    } catch (e) {
      await _loadBio(); // hides the button if the saved login expired
      rethrow;
    }
    if (mounted) routeAfterAuth(context);
  }

  Future<void> _google() async {
    await context.read<AuthProvider>().signInWithGoogle();
    if (mounted) routeAfterAuth(context);
  }

  void _switch() => setState(() {
        _isLogin = !_isLogin;
        _password.clear();
        _confirm.clear();
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 12),
            Center(
              // Long-press the logo to open the separate, secure Admin login.
              child: GestureDetector(
                onLongPress: () => push(context, const AdminLoginScreen()),
                child: const AppLogo(size: 72, showName: true),
              ),
            ),
            const SizedBox(height: 28),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _isLogin ? 'Welcome back 👋' : 'Create your account',
                key: ValueKey(_isLogin),
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.navy),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _isLogin
                  ? 'Log in to book services or manage your work.'
                  : 'One account for booking services and offering your skills.',
              style: const TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 24),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              child: _isLogin ? _loginForm() : _registerForm(),
            ),
            const SizedBox(height: 18),
            Row(children: const [
              Expanded(child: Divider()),
              Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('or', style: TextStyle(color: AppColors.textMuted))),
              Expanded(child: Divider()),
            ]),
            const SizedBox(height: 18),
            LoadingButton(
              label: 'Continue with Google',
              icon: Icons.g_mobiledata_rounded,
              variant: ButtonVariant.outlined,
              color: AppColors.navy,
              onPressed: _google,
            ),
          ]),
        ),
      ),
    );
  }

  Widget _loginForm() {
    return Form(
      key: _loginKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppTextField(controller: _email, label: 'Email address', icon: Icons.mail_outline, keyboardType: TextInputType.emailAddress, validator: Validators.email, action: TextInputAction.next),
        AppTextField(controller: _password, label: 'Password', icon: Icons.lock_outline, obscure: true, validator: (v) => Validators.required(v, 'Password')),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: () => push(context, ForgotPasswordScreen(initialEmail: _email.text)), child: const Text('Forgot password?')),
        ),
        const SizedBox(height: 4),
        LoadingButton(label: 'Login', icon: Icons.login_rounded, onPressed: _login),
        if (_bio != null) ...[
          const SizedBox(height: 12),
          LoadingButton(
            label: 'Login with fingerprint',
            icon: Icons.fingerprint,
            variant: ButtonVariant.outlined,
            onPressed: _fingerprintLogin,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_bio!.email, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ),
        ],
        const SizedBox(height: 12),
        // Register button directly below the login button
        OutlinedButton.icon(onPressed: _switch, icon: const Icon(Icons.person_add_alt_1_outlined), label: const Text('Register')),
      ]),
    );
  }

  Widget _registerForm() {
    return Form(
      key: _regKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppTextField(controller: _name, label: 'Full name', icon: Icons.person_outline, validator: (v) => Validators.minLength(v, 3, 'Full name'), action: TextInputAction.next),
        AppTextField(controller: _email, label: 'Email address', icon: Icons.mail_outline, keyboardType: TextInputType.emailAddress, validator: Validators.email, action: TextInputAction.next),
        AppTextField(controller: _phone, label: 'Phone number', hint: '03001234567', icon: Icons.phone_outlined, keyboardType: TextInputType.phone, validator: Validators.phone, action: TextInputAction.next),
        AppTextField(controller: _password, label: 'Password', icon: Icons.lock_outline, obscure: true, validator: Validators.password),
        AppTextField(
          controller: _confirm,
          label: 'Confirm password',
          icon: Icons.lock_reset_outlined,
          obscure: true,
          validator: (v) => v != _password.text ? 'Passwords do not match' : null,
        ),
        Row(children: [
          Checkbox(value: _acceptTerms, onChanged: (v) => setState(() => _acceptTerms = v ?? false)),
          Expanded(
            child: Wrap(children: [
              const Text('I accept the '),
              GestureDetector(
                onTap: () => push(context, const TermsScreen(audience: 'customer', viewOnly: true)),
                child: const Text('Terms and Conditions', style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        LoadingButton(label: 'Register', icon: Icons.person_add_alt_1_rounded, onPressed: _register),
        const SizedBox(height: 12),
        // Login button directly below the register button
        OutlinedButton.icon(onPressed: _switch, icon: const Icon(Icons.login_rounded), label: const Text('Already have an account? Login')),
      ]),
    );
  }
}
