import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../providers/auth_provider.dart';
import '../../utils/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';

class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  final _k1 = GlobalKey<FormState>();
  final _k2 = GlobalKey<FormState>();
  bool _codeSent = false;
  int? _demoCode;

  Future<void> _send() async {
    if (!_k1.currentState!.validate()) return;
    final demo = await context.read<AuthProvider>().forgotPassword(_email.text);
    setState(() {
      _codeSent = true;
      _demoCode = demo;
    });
  }

  Future<void> _reset() async {
    if (!_k2.currentState!.validate()) return;
    await context.read<AuthProvider>().resetPassword(_email.text, _code.text, _pw.text);
    if (!mounted) return;
    showSuccess(context, 'Password updated. Please log in.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(title: const Text('Reset password')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Enter your account email. We will send you a 6-digit reset code.', style: TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 20),
          Form(
            key: _k1,
            child: AppTextField(controller: _email, label: 'Email address', icon: Icons.mail_outline, enabled: !_codeSent, keyboardType: TextInputType.emailAddress, validator: Validators.email),
          ),
          if (!_codeSent) LoadingButton(label: 'Send reset code', icon: Icons.send_outlined, onPressed: _send, successMessage: 'If the email is registered, a code was sent'),
          if (_codeSent)
            Form(
              key: _k2,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_demoCode != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text('DEMO MODE code: $_demoCode', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.warning)),
                  ),
                AppTextField(controller: _code, label: '6-digit code', icon: Icons.pin_outlined, keyboardType: TextInputType.number, validator: (v) => RegExp(r'^\d{6}$').hasMatch(v ?? '') ? null : 'Enter the 6-digit code'),
                AppTextField(controller: _pw, label: 'New password', icon: Icons.lock_outline, obscure: true, validator: Validators.password),
                AppTextField(controller: _confirm, label: 'Confirm new password', icon: Icons.lock_reset, obscure: true, validator: (v) => v != _pw.text ? 'Passwords do not match' : null),
                LoadingButton(label: 'Update password', icon: Icons.check_circle_outline, onPressed: _reset),
                const SizedBox(height: 8),
                LoadingButton(label: 'Resend code', variant: ButtonVariant.text, height: 44, onPressed: _send, successMessage: 'Code sent again'),
              ]),
            ),
        ]),
      ),
    );
  }
}
