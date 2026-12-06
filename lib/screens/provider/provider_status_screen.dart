import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import '../auth/role_selection_screen.dart';
import '../common/complaints_screen.dart';
import 'provider_home.dart';

/// Pending Approval / Rejected / Suspended / Blocked screen.
class ProviderStatusScreen extends StatelessWidget {
  const ProviderStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final p = auth.user?.provider;
    final status = p?.status ?? 'Pending';
    final info = {
      'Pending': (Icons.hourglass_top_rounded, AppColors.warning, 'Pending approval',
          'Your documents were submitted. An administrator is verifying your CNIC and selfie. You will be notified once approved.'),
      'Rejected': (Icons.cancel_outlined, AppColors.danger, 'Application rejected',
          'Your verification was not approved. Check your notifications for the reason or contact support.'),
      'Suspended': (Icons.pause_circle_outline, AppColors.danger, 'Account suspended', 'Your provider account is suspended. You cannot receive orders.'),
      'TemporarilyBlocked': (Icons.block, AppColors.danger, 'Temporarily blocked',
          'You cannot receive orders until ${fmtDate(p?.blockedUntil)}.'),
      'PermanentlyBlocked': (Icons.block, AppColors.danger, 'Permanently blocked', 'This provider account has been permanently blocked.'),
    }[status] ??
        (Icons.info_outline, AppColors.blue, humanize(status), '');

    return Scaffold(
      appBar: AppBar(title: const Text('Provider account')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        const SizedBox(height: 30),
        Center(
          child: Container(
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(color: info.$2.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: Icon(info.$1, size: 56, color: info.$2),
          ),
        ),
        const SizedBox(height: 20),
        Text(info.$3, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text(info.$4, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted, height: 1.5)),
        const SizedBox(height: 30),
        LoadingButton(
          label: 'Check status again',
          icon: Icons.refresh,
          color: AppColors.teal,
          onPressed: () async {
            await auth.refreshMe();
            if (!context.mounted) return;
            if (auth.user?.provider?.isApproved == true) {
              showSuccess(context, 'You are approved! 🎉');
              goRoot(context, const ProviderHome());
            }
          },
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: () => push(context, const ComplaintsScreen()), icon: const Icon(Icons.support_agent), label: const Text('Contact support')),
        const SizedBox(height: 12),
        TextButton(onPressed: () => goRoot(context, const RoleSelectionScreen()), child: const Text('Continue as User instead')),
      ]),
    );
  }
}
