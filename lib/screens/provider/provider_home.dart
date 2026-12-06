import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/notification_bell.dart';
import '../ai_assistant/ai_chat_screen.dart';
import '../chat/chat_list_screen.dart';
import '../common/profile_screen.dart';
import '../orders/orders_list_screen.dart';
import '../payments/topup_screen.dart';
import '../wallet/wallet_screen.dart';
import 'my_services_screen.dart';
import 'provider_status_screen.dart';

/// Provider dashboard (teal accent).
class ProviderHome extends StatefulWidget {
  const ProviderHome({super.key});
  @override
  State<ProviderHome> createState() => _ProviderHomeState();
}

class _ProviderHomeState extends State<ProviderHome> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [
      _Dashboard(onOpenTab: (i) => setState(() => _tab = i)),
      const OrdersListScreen(role: 'provider'),
      const ChatListScreen(),
      const WalletScreen(),
      const ProfileScreen(role: 'provider'),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(indicatorColor: AppColors.teal.withValues(alpha: 0.15)),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Dashboard'),
            NavigationDestination(icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment), label: 'Orders'),
            NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chats'),
            NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Wallet'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}

class _Dashboard extends StatefulWidget {
  final void Function(int tab) onOpenTab;
  const _Dashboard({required this.onOpenTab});
  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  final _key = GlobalKey<AsyncLoaderState<Map<String, dynamic>>>();

  Future<Map<String, dynamic>> _load() async {
    try {
      return await ProviderRepository.me();
    } on ApiException catch (e) {
      if (e.code == 'NOT_PROVIDER' || e.code == 'PROVIDER_NOT_APPROVED') {
        if (mounted) goRoot(context, const ProviderStatusScreen());
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return SafeArea(
      child: AsyncLoader<Map<String, dynamic>>(
        key: _key,
        load: _load,
        builder: (context, d, reload) {
          final p = Map<String, dynamic>.from(d['provider']);
          final s = Map<String, dynamic>.from(d['service']);
          final w = Map<String, dynamic>.from(d['wallet']);
          final st = Map<String, dynamic>.from(d['stats']);
          final r = Map<String, dynamic>.from(d['rating']);
          if (p['status'] != 'Approved') {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              context.read<AuthProvider>().refreshMe().then((_) {
                if (context.mounted) goRoot(context, const ProviderStatusScreen());
              });
            });
          }
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [AppColors.teal, AppColors.navy]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(children: [
                  Avatar(path: user?.profilePicture, name: user?.fullName ?? '', size: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Hi, ${user?.firstName ?? ''}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                      Text('${p['categoryName']} • ${p['experience']}', style: const TextStyle(color: Color(0xFFD7F0F0))),
                      const SizedBox(height: 4),
                      Row(children: [
                        const Icon(Icons.star_rounded, color: Color(0xFFFFD25A), size: 18),
                        Text(' ${toNum(r['average']).toStringAsFixed(1)} (${r['total']} reviews)', style: const TextStyle(color: Colors.white)),
                      ]),
                    ]),
                  ),
                  const NotificationBell(color: Colors.white),
                ]),
              ),
              const SizedBox(height: 12),
              if (s['freeMode'] == true)
                AppCard(
                  color: const Color(0xFFE6F6EE),
                  child: Row(children: [
                    const Icon(Icons.celebration_outlined, color: AppColors.success),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Smart Serve is FREE for providers${s['freeModeUntil'] != null && s['freeModeUntil'] != '' ? ' until ${fmtDate(s['freeModeUntil'])}' : ''}: no activation fee and no commission.',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                )
              else
                _activationCard(s, w, reload),
              const SizedBox(height: 12),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: SwitchListTile(
                  activeThumbColor: AppColors.teal,
                  title: const Text('Available for new orders', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(p['isAvailable'] == true ? 'Customers can book you now' : 'You are hidden from "available now" searches'),
                  value: p['isAvailable'] == true,
                  onChanged: (v) async {
                    try {
                      await ProviderRepository.update({'isAvailable': v});
                      await reload();
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    }
                  },
                ),
              ),
              const SectionTitle('Orders'),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.2,
                children: [
                  _stat('Total orders', '${st['total']}', Icons.assignment_outlined, AppColors.navy),
                  _stat('Pending', '${st['pending']}', Icons.hourglass_top, AppColors.warning),
                  _stat('Accepted', '${st['accepted']}', Icons.thumb_up_alt_outlined, AppColors.blue),
                  _stat('Completed', '${st['completed']}', Icons.task_alt, AppColors.success),
                  _stat('Cancelled', '${st['cancelled']}', Icons.cancel_outlined, AppColors.danger),
                  _stat('Rating', toNum(r['average']).toStringAsFixed(1), Icons.star_outline_rounded, const Color(0xFFF5B301)),
                ],
              ),
              const SectionTitle('Earnings'),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.2,
                children: [
                  _stat('Total earnings', pkr(toNum(w['totalEarnings'])), Icons.trending_up, AppColors.success),
                  _stat('Wallet balance', pkr(toNum(w['balance'])), Icons.account_balance_wallet_outlined, AppColors.teal),
                  _stat('Commission due', pkr(toNum(w['commissionDue'])), Icons.receipt_outlined, AppColors.danger),
                  _stat('Commission rate', '${w['commissionPercent']}%', Icons.percent, AppColors.indigo),
                ],
              ),
              const SectionTitle('Quick actions'),
              _action(Icons.sell_outlined, 'Manage service prices', 'Add your services and rates', () => push(context, const MyServicesScreen())),
              _action(Icons.add_card, 'Add funds to wallet', 'EasyPaisa, JazzCash, bank transfer...', () async {
                await push(context, const TopUpScreen());
                reload();
              }),
              _action(Icons.receipt_long, 'View commission details', 'Wallet transactions & payments', () => widget.onOpenTab(3)),
              _action(Icons.auto_awesome, 'AI Construction Assistant', 'Material estimates and costs', () => push(context, const AiChatScreen())),
            ]),
          );
        },
      ),
    );
  }

  Widget _activationCard(Map<String, dynamic> s, Map<String, dynamic> w, Future<void> Function() reload) {
    final active = s['active'] == true;
    final price = toNum(s['topUpPrice']);
    return AppCard(
      color: active ? AppColors.white : const Color(0xFFFFF7E0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(active ? Icons.verified : Icons.warning_amber_rounded, color: active ? AppColors.success : AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(active ? 'Service active' : 'Activate your service to receive orders',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          active
              ? (price == 0 ? 'No activation fee for this service.' : 'Active until ${fmtDate(s['activeUntil'])}. Renewal: ${pkr(price)} for ${s['activationDays']} days.')
              : 'Activation fee: ${pkr(price)} for ${s['activationDays']} days. It is deducted from your wallet (balance ${pkr(toNum(w['balance']))}).',
          style: const TextStyle(color: AppColors.textMuted),
        ),
        if (price > 0) ...[
          const SizedBox(height: 10),
          LoadingButton(
            label: active ? 'Renew now (${pkr(price)})' : 'Activate (${pkr(price)})',
            icon: Icons.bolt,
            height: 46,
            color: AppColors.teal,
            onPressed: () async {
              final ok = await confirmDialog(context, title: 'Activate service', message: '${pkr(price)} will be deducted from your wallet. Continue?', confirm: 'Pay & activate');
              if (!ok) return;
              final r = await ProviderRepository.activateService();
              if (mounted) showSuccess(context, r['message']?.toString() ?? 'Activated');
              await reload();
            },
          ),
        ],
      ]),
    );
  }

  Widget _stat(String l, String v, IconData i, Color c) => StatTile(label: l, value: v, icon: i, color: c);

  Widget _action(IconData i, String t, String s, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          onTap: onTap,
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.teal.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
              child: Icon(i, color: AppColors.teal),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(s, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      );
}
