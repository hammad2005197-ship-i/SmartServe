import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/loading_button.dart';
import 'auth_screen.dart';

/// Email verification with a 6-digit code (replaces phone OTP).
/// Includes code input, resend with countdown, validation and error messages.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});
  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _code = TextEditingController();
  Timer? _timer;
  int _seconds = 60;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _seconds = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_seconds <= 1) {
        t.cancel();
        setState(() => _seconds = 0);
      } else {
        setState(() => _seconds--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code from your email');
      return;
    }
    setState(() => _error = null);
    try {
      await context.read<AuthProvider>().verifyEmail(code);
    } catch (e) {
      setState(() => _error = errorText(e));
      rethrow;
    }
    if (!mounted) return;
    showSuccess(context, 'Email verified successfully');
    routeAfterAuth(context);
  }

  Future<void> _resend() async {
    await context.read<AuthProvider>().resendCode();
    _code.clear();
    _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final email = auth.user?.email ?? '';
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        title: const Text('Verify email'),
        actions: [
          TextButton(
            onPressed: () async {
              await auth.logout();
              if (context.mounted) goRoot(context, const AuthScreen());
            },
            child: const Text('Use another account'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: const BoxDecoration(color: AppColors.lightBlue, shape: BoxShape.circle),
                child: const Icon(Icons.mark_email_read_outlined, size: 44, color: AppColors.blue),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Check your inbox', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('We sent a 6-digit verification code to\n$email', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted)),
            if (auth.emailError != null) ...[
              const SizedBox(height: 12),
              Text(auth.emailError!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger)),
            ],
            if (auth.demoCode != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFFFF7E0), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.warning)),
                child: Text('DEMO MODE: no email server configured.\nYour code is ${auth.demoCode}',
                    textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
            const SizedBox(height: 28),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 28, letterSpacing: 14, fontWeight: FontWeight.w700),
              decoration: InputDecoration(counterText: '', hintText: '••••••', errorText: _error),
            ),
            const SizedBox(height: 20),
            LoadingButton(label: 'Verify email', icon: Icons.verified_outlined, onPressed: _verify),
            const SizedBox(height: 16),
            Center(
              child: _seconds > 0
                  ? Text('Resend code in 00:${_seconds.toString().padLeft(2, '0')}', style: const TextStyle(color: AppColors.textMuted))
                  : SizedBox(
                      width: 200,
                      child: LoadingButton(
                        label: 'Resend code',
                        icon: Icons.refresh,
                        variant: ButtonVariant.text,
                        height: 44,
                        successMessage: 'A new code has been sent',
                        onPressed: _resend,
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            const Text('Didn’t get it? Check your Spam/Junk folder.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ]),
        ),
      ),
    );
  }
}
