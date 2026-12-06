import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../auth/auth_screen.dart';
import 'admin_misc_screens.dart';
import 'admin_payment_accounts_screen.dart';
import 'admin_providers_screen.dart';
import 'admin_services_screen.dart';
import 'admin_settings_screen.dart';
import 'admin_topups_screen.dart';
import 'admin_users_screen.dart';

/// Admin panel shell (indigo accent) with a navigation drawer.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminSection {
  final String title;
  final IconData icon;
  final Widget Function() build;
  const _AdminSection(this.title, this.icon, this.build);
}

class _AdminHomeState extends State<AdminHome> {
  int _index = 0;

  late final List<_AdminSection> _sections = [
    _AdminSection('Dashboard', Icons.space_dashboard_outlined, () => _AdminDashboard(onOpen: _open)),
    _AdminSection('Providers', Icons.engineering_outlined, () => const AdminProvidersScreen()),
    _AdminSection('Users', Icons.people_outline, () => const AdminUsersScreen()),
    _AdminSection('Services & Top-up Prices', Icons.home_repair_service_outlined, () => const AdminServicesScreen()),
    _AdminSection('Top-up Requests', Icons.add_card, () => const AdminTopUpsScreen()),
    _AdminSection('Payment Account Management', Icons.account_balance_outlined, () => const AdminPaymentAccountsScreen()),
    _AdminSection('Free Mode, Commission & Settings', Icons.tune, () => const AdminSettingsScreen()),
    _AdminSection('Complaints', Icons.support_agent, () => const AdminComplaintsScreen()),
    _AdminSection('Orders', Icons.receipt_long_outlined, () => const AdminOrdersScreen()),
    _AdminSection('Chat Moderation Logs', Icons.shield_outlined, () => const AdminModerationLogsScreen()),
    _AdminSection('Audit Log', Icons.history, () => const AdminAuditLogScreen()),
    _AdminSection('Terms & Conditions', Icons.description_outlined, () => const AdminTermsScreen()),
  ];

  void _open(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (!auth.isAdmin) return const AuthScreen();
    final s = _sections[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text(s.title),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.indigo,
      ),
      drawer: Drawer(
        backgroundColor: AppColors.white,
        child: SafeArea(
          child: Column(children: [
            ListTile(
              leading: const CircleAvatar(backgroundColor: AppColors.indigo, child: Icon(Icons.admin_panel_settings, color: Colors.white)),
              title: Text(auth.admin?['fullName'] ?? 'Admin', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(auth.admin?['email'] ?? ''),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                children: List.generate(_sections.length, (i) {
                  final x = _sections[i];
                  return ListTile(
                    selected: i == _index,
                    selectedColor: AppColors.indigo,
                    selectedTileColor: AppColors.indigo.withValues(alpha: 0.08),
                    leading: Icon(x.icon),
                    title: Text(x.title),
                    onTap: () {
                      Navigator.pop(context);
                      _open(i);
                    },
                  );
                }),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: AppColors.danger),
              title: const Text('Log out', style: TextStyle(color: AppColors.danger)),
              onTap: () {
                context.read<AuthProvider>().adminLogout();
                goRoot(context, const AuthScreen());
              },
            ),
          ]),
        ),
      ),
      body: KeyedSubtree(key: ValueKey(_index), child: s.build()),
    );
  }
}

class _AdminDashboard extends StatelessWidget {
  final void Function(int) onOpen;
  const _AdminDashboard({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return AsyncLoader<Map<String, dynamic>>(
      load: AdminRepository.stats,
      builder: (context, d, reload) {
        final s = Map<String, dynamic>.from(d['stats']);
        final cfg = Map<String, dynamic>.from(d['settings']);
        Widget tile(String l, dynamic v, IconData i, Color c, [int? open]) => GestureDetector(
              onTap: open == null ? null : () => onOpen(open),
              child: StatTile(label: l, value: '$v', icon: i, color: c),
            );
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            AppCard(
              color: cfg['freeMode'] == true ? const Color(0xFFE6F6EE) : AppColors.white,
              onTap: () => onOpen(6),
              child: Row(children: [
                Icon(cfg['freeMode'] == true ? Icons.celebration : Icons.percent, color: cfg['freeMode'] == true ? AppColors.success : AppColors.indigo),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    cfg['freeMode'] == true
                        ? 'FREE MODE is ON for providers${(cfg['freeModeUntil'] ?? '') != '' ? ' until ${fmtDate(cfg['freeModeUntil'])}' : ''}'
                        : 'Commission: ${cfg['commissionPercent']}% • Free mode is OFF',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const Icon(Icons.chevron_right),
              ]),
            ),
            if (toInt(s['PendingProviders']) > 0 || toInt(s['PendingTopUps']) > 0 || toInt(s['OpenComplaints']) > 0 || toInt(s['ReportedUsers']) > 0) ...[
              const SectionTitle('Needs attention'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (toInt(s['PendingProviders']) > 0) ActionChip(avatar: const Icon(Icons.hourglass_top, size: 18), label: Text('${s['PendingProviders']} providers to verify'), onPressed: () => onOpen(1)),
                if (toInt(s['PendingTopUps']) > 0) ActionChip(avatar: const Icon(Icons.add_card, size: 18), label: Text('${s['PendingTopUps']} top-ups pending'), onPressed: () => onOpen(4)),
                if (toInt(s['OpenComplaints']) > 0) ActionChip(avatar: const Icon(Icons.support_agent, size: 18), label: Text('${s['OpenComplaints']} open complaints'), onPressed: () => onOpen(7)),
                if (toInt(s['ReportedUsers']) > 0) ActionChip(avatar: const Icon(Icons.flag_outlined, size: 18), label: Text('${s['ReportedUsers']} reported accounts'), onPressed: () => onOpen(2)),
              ]),
            ],
            const SectionTitle('Users & providers'),
            _grid([
              tile('Total users', s['TotalUsers'], Icons.people_outline, AppColors.blue, 2),
              tile('Active users', s['ActiveUsers'], Icons.person_pin_circle_outlined, AppColors.success, 2),
              tile('Total providers', s['TotalProviders'], Icons.engineering_outlined, AppColors.teal, 1),
              tile('Active providers', s['ActiveProviders'], Icons.verified_outlined, AppColors.success, 1),
              tile('Pending providers', s['PendingProviders'], Icons.hourglass_top, AppColors.warning, 1),
              tile('Approved providers', s['ApprovedProviders'], Icons.task_alt, AppColors.success, 1),
              tile('Suspended providers', s['SuspendedProviders'], Icons.pause_circle_outline, AppColors.danger, 1),
              tile('Blocked providers', s['BlockedProviders'], Icons.block, AppColors.danger, 1),
            ]),
            const SectionTitle('Orders & revenue'),
            _grid([
              tile('Total orders', s['TotalOrders'], Icons.receipt_long_outlined, AppColors.navy, 8),
              tile('Completed', s['CompletedOrders'], Icons.task_alt, AppColors.success, 8),
              tile('Cancelled', s['CancelledOrders'], Icons.cancel_outlined, AppColors.danger, 8),
              tile('Order value', pkr(toNum(s['GrossOrderValue'])), Icons.payments_outlined, AppColors.blue),
              tile('Total commission', pkr(toNum(s['TotalCommission'])), Icons.percent, AppColors.indigo),
              tile('Activation fees', pkr(toNum(s['ActivationRevenue'])), Icons.bolt, AppColors.teal),
              tile('Platform revenue', pkr(toNum(s['PlatformRevenue'])), Icons.account_balance, AppColors.success),
            ]),
          ]),
        );
      },
    );
  }

  Widget _grid(List<Widget> children) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.1,
        children: children,
      );
}
