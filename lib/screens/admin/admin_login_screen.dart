import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../utils/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import 'admin_home.dart';

/// Separate, secure admin login (opened by long-pressing the logo on the login page).
/// Admin accounts are a different table + different token secret on the backend.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});
  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pw = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(title: const Text('Administrator')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 20),
          Center(
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: AppColors.indigo.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: const Icon(Icons.admin_panel_settings_outlined, size: 48, color: AppColors.indigo),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Admin Panel', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const Text('Authorised staff only. All actions are logged.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 28),
          AppTextField(controller: _email, label: 'Admin email', icon: Icons.mail_outline, keyboardType: TextInputType.emailAddress, validator: Validators.email),
          AppTextField(controller: _pw, label: 'Password', icon: Icons.lock_outline, obscure: true, validator: (v) => Validators.required(v, 'Password')),
          const SizedBox(height: 8),
          LoadingButton(
            label: 'Login as admin',
            icon: Icons.login,
            color: AppColors.indigo,
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              await context.read<AuthProvider>().adminLogin(_email.text, _pw.text);
              if (context.mounted) goRoot(context, const AdminHome());
            },
          ),
        ]),
      ),
    );
  }
}
