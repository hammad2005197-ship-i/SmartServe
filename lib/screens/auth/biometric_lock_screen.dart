import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../services/biometric_service.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import 'auth_screen.dart';

/// Unlocks a saved session with fingerprint / face. Password fallback is always available.
class BiometricLockScreen extends StatefulWidget {
  const BiometricLockScreen({super.key});
  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen> {
  final _pw = TextEditingController();
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock().catchError((_) {}));
  }

  Future<void> _unlock() async {
    final ok = await BiometricService.authenticate(reason: 'Unlock Smart Serve');
    if (!mounted) return;
    if (ok) {
      routeAfterAuth(context);
    } else {
      setState(() => _showPassword = true);
      throw ApiException('Biometric check failed. Use your password instead.');
    }
  }

  Future<void> _password() async {
    await ApiClient.instance.post('/users/me/verify-password', body: {'password': _pw.text});
    if (mounted) routeAfterAuth(context);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(28), children: [
          const SizedBox(height: 40),
          const Center(child: AppLogo(size: 72)),
          const SizedBox(height: 20),
          Text('Welcome back, ${user?.firstName ?? ''}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('Unlock with fingerprint or face', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 36),
          LoadingButton(label: 'Unlock', icon: Icons.fingerprint, onPressed: _unlock),
          const SizedBox(height: 16),
          if (_showPassword && (user?.hasPassword ?? false)) ...[
            AppTextField(controller: _pw, label: 'Password', icon: Icons.lock_outline, obscure: true),
            LoadingButton(label: 'Unlock with password', variant: ButtonVariant.outlined, onPressed: _password),
          ],
          const SizedBox(height: 12),
          TextButton(
            onPressed: () async {
              await context.read<AuthProvider>().logout();
              if (context.mounted) goRoot(context, const AuthScreen());
            },
            child: const Text('Log in with a different account'),
          ),
        ]),
      ),
    );
  }
}
