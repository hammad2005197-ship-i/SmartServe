import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../core/theme.dart';
import '../navigation/app_router.dart';
import '../providers/auth_provider.dart';
import '../services/session_storage.dart';
import '../widgets/app_logo.dart';
import 'auth/auth_screen.dart';
import 'auth/biometric_lock_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..forward();
  late final Animation<double> _scale = CurvedAnimation(parent: _c, curve: Curves.easeOutBack);
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: const Interval(0.3, 1, curve: Curves.easeIn));

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final auth = context.read<AuthProvider>();
    final results = await Future.wait([
      auth.restore(),
      Future.delayed(const Duration(milliseconds: 2200)),
    ]);
    if (!mounted) return;
    final hasSession = results[0] as bool;
    if (!hasSession) {
      goRoot(context, const AuthScreen());
      return;
    }
    final bio = await SessionStorage.readBio();
    if (bio != null && bio.email == auth.user?.email.toLowerCase()) {
      if (!mounted) return;
      goRoot(context, const BiometricLockScreen());
      return;
    }
    if (!mounted) return;
    routeAfterAuth(context);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Stack(children: [
        Positioned(
          top: -120,
          right: -80,
          child: Container(width: 280, height: 280, decoration: const BoxDecoration(color: AppColors.lightBlue, shape: BoxShape.circle)),
        ),
        Positioned(
          bottom: -100,
          left: -60,
          child: Container(width: 220, height: 220, decoration: const BoxDecoration(color: AppColors.background, shape: BoxShape.circle)),
        ),
        Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ScaleTransition(scale: _scale, child: const AppLogo(size: 104, showName: true)),
            const SizedBox(height: 12),
            FadeTransition(
              opacity: _fade,
              child: const Text(AppConfig.tagline, style: TextStyle(color: AppColors.textMuted, fontSize: 15)),
            ),
            const SizedBox(height: 48),
            FadeTransition(
              opacity: _fade,
              child: const SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.blue)),
            ),
          ]),
        ),
      ]),
    );
  }
}
