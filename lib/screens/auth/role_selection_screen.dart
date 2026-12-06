import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../services/session_storage.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import '../customer/customer_home.dart';
import '../provider/provider_home.dart';
import '../provider/provider_registration_screen.dart';
import '../provider/provider_status_screen.dart';
import 'auth_screen.dart';
import 'terms_screen.dart';

/// Shown after every successful login: Continue as User / Continue as Provider.
/// Permissions are re-checked with the backend before a dashboard opens.
class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  static Future<void> openCustomer(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    await auth.refreshMe();
    if (!context.mounted) return;
    if (!auth.user!.customerTermsAccepted) {
      final ok = await push<bool>(context, const TermsScreen(audience: 'customer'));
      if (ok != true || !context.mounted) return;
    }
    await SessionStorage.setLastRole('customer');
    if (context.mounted) goRoot(context, const CustomerHome());
  }

  static Future<void> openProvider(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    await auth.refreshMe(); // never trust a cached role: ask the server
    if (!context.mounted) return;
    final p = auth.user!.provider;
    if (p == null) {
      push(context, const ProviderRegistrationScreen());
      return;
    }
    if (!p.isApproved) {
      push(context, const ProviderStatusScreen());
      return;
    }
    if (!auth.user!.providerTermsAccepted) {
      final ok = await push<bool>(context, const TermsScreen(audience: 'provider'));
      if (ok != true || !context.mounted) return;
    }
    await SessionStorage.setLastRole('provider');
    if (context.mounted) goRoot(context, const ProviderHome());
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Row(children: [
            Avatar(path: user?.profilePicture, name: user?.fullName ?? '', size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hi, ${user?.firstName ?? ''}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const Text('How would you like to continue?', style: TextStyle(color: AppColors.textMuted)),
              ]),
            ),
            IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () async {
                await context.read<AuthProvider>().logout();
                if (context.mounted) goRoot(context, const AuthScreen());
              },
            ),
          ]),
          const SizedBox(height: 28),
          _RoleCard(
            icon: Icons.home_repair_service_rounded,
            color: AppColors.blue,
            title: 'Continue as User',
            description: 'Find and book professional services.',
            button: 'Continue as User',
            onPressed: () => openCustomer(context),
          ),
          const SizedBox(height: 18),
          _RoleCard(
            icon: Icons.engineering_rounded,
            color: AppColors.teal,
            title: 'Continue as Provider',
            description: user?.provider == null
                ? 'Offer services and earn money. Register as a provider with your CNIC.'
                : 'Offer services and earn money. Status: ${user!.provider!.status}',
            button: 'Continue as Provider',
            onPressed: () => openProvider(context),
          ),
        ]),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String description;
  final String button;
  final Future<void> Function() onPressed;
  const _RoleCard({required this.icon, required this.color, required this.title, required this.description, required this.button, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          height: 120,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [color.withValues(alpha: 0.10), AppColors.lightBlue]),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, size: 64, color: color),
        ),
        const SizedBox(height: 16),
        Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(description, style: const TextStyle(color: AppColors.textMuted)),
        const SizedBox(height: 16),
        LoadingButton(label: button, icon: Icons.arrow_forward_rounded, color: color, onPressed: onPressed),
      ]),
    );
  }
}
