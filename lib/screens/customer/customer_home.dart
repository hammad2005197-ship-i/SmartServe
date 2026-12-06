import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../repositories/repositories.dart';
import '../../services/location_service.dart';
import '../../widgets/common.dart';
import '../../widgets/notification_bell.dart';
import '../../widgets/provider_card.dart';
import '../ai_assistant/ai_chat_screen.dart';
import '../chat/chat_list_screen.dart';
import '../common/profile_screen.dart';
import '../orders/order_detail_screen.dart';
import '../orders/orders_list_screen.dart';
import 'provider_list_screen.dart';

/// Customer dashboard (blue accent).
class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key});
  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const _HomeTab(),
      const OrdersListScreen(role: 'customer'),
      const ChatListScreen(),
      const ProfileScreen(role: 'customer'),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chats'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

class _HomeData {
  final List<ServiceCategory> categories;
  final List<ProviderCard> recommended;
  final List<ProviderCard> topRated;
  final List<OrderModel> recent;
  _HomeData(this.categories, this.recommended, this.topRated, this.recent);
}

class _HomeTab extends StatefulWidget {
  const _HomeTab();
  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  List<ProviderCard>? _nearby;
  bool _nearbyLoading = false;
  String? _nearbyError;

  Future<_HomeData> _load() async {
    final results = await Future.wait([
      CatalogRepository.categories(),
      CatalogRepository.searchProviders(sort: 'recommended', limit: 10),
      CatalogRepository.searchProviders(sort: 'top', limit: 10),
      OrderRepository.list(role: 'customer'),
    ]);
    final cats = (results[0] as ({List<ServiceCategory> categories, bool freeMode})).categories;
    return _HomeData(cats, results[1] as List<ProviderCard>, results[2] as List<ProviderCard>, (results[3] as List<OrderModel>).take(3).toList());
  }

  Future<void> _loadNearby() async {
    setState(() {
      _nearbyLoading = true;
      _nearbyError = null;
    });
    try {
      final pos = await LocationService.current();
      final list = await CatalogRepository.searchProviders(sort: 'nearby', lat: pos.latitude, lng: pos.longitude, limit: 10);
      if (mounted) setState(() => _nearby = list);
    } catch (e) {
      if (mounted) setState(() => _nearbyError = e.toString());
    } finally {
      if (mounted) setState(() => _nearbyLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return SafeArea(
      child: AsyncLoader<_HomeData>(
        load: _load,
        builder: (context, d, reload) => RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
            Row(children: [
              Avatar(path: user?.profilePicture, name: user?.fullName ?? '', size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hello, ${user?.firstName ?? ''} 👋', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const Text('What do you need fixed today?', style: TextStyle(color: AppColors.textMuted)),
                ]),
              ),
              const NotificationBell(),
            ]),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => push(context, const ProviderListScreen(autofocusSearch: true)),
              child: AbsorbPointer(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search electrician, plumber, painter...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: Container(
                      margin: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: AppColors.blue, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.tune, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _AiBanner(onTap: () => push(context, const AiChatScreen())),
            SectionTitle('Service categories', action: 'See all', onAction: () => push(context, const ProviderListScreen())),
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: d.categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final c = d.categories[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => push(context, ProviderListScreen(category: c)),
                    child: SizedBox(
                      width: 84,
                      child: Column(children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(color: AppColors.lightBlue, borderRadius: BorderRadius.circular(18)),
                          child: Icon(categoryIcon(c.iconName), color: AppColors.blue, size: 28),
                        ),
                        const SizedBox(height: 6),
                        Text(c.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                      ]),
                    ),
                  );
                },
              ),
            ),
            const SectionTitle('Popular services'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ([...d.categories]..sort((a, b) => b.providerCount.compareTo(a.providerCount)))
                  .take(6)
                  .map((c) => ActionChip(
                        avatar: Icon(categoryIcon(c.iconName), size: 18, color: AppColors.blue),
                        label: Text(c.name),
                        onPressed: () => push(context, ProviderListScreen(category: c)),
                      ))
                  .toList(),
            ),
            _providerRow('Recommended providers', d.recommended, 'recommended'),
            _providerRow('Top-rated providers', d.topRated, 'top'),
            const SectionTitle('Nearby providers'),
            if (_nearby == null)
              AppCard(
                child: Row(children: [
                  const Icon(Icons.near_me_outlined, color: AppColors.blue),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_nearbyError ?? 'Allow location to see providers near you.', style: const TextStyle(color: AppColors.textMuted))),
                  _nearbyLoading
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                      : TextButton(onPressed: _loadNearby, child: const Text('Use location')),
                ]),
              )
            else if (_nearby!.isEmpty)
              const AppCard(child: Text('No providers with a saved location near you yet.'))
            else
              _horizontal(_nearby!),
            if (d.recent.isNotEmpty) ...[
              const SectionTitle('Recent orders'),
              ...d.recent.map((o) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      onTap: () => push(context, OrderDetailScreen(orderId: o.id)),
                      child: Row(children: [
                        Avatar(path: o.providerPicture, name: o.providerName, size: 42),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${o.category} • #${o.id}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${o.providerName} • ${o.bookingDate}', style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
                          ]),
                        ),
                        StatusChip(o.status),
                      ]),
                    ),
                  )),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _providerRow(String title, List<ProviderCard> list, String sort) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(title, action: 'See all', onAction: () => push(context, ProviderListScreen(initialSort: sort))),
      if (list.isEmpty)
        const AppCard(child: Text('No approved providers yet. Check back soon!', style: TextStyle(color: AppColors.textMuted)))
      else
        _horizontal(list),
    ]);
  }

  Widget _horizontal(List<ProviderCard> list) => SizedBox(
        height: 236,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => SizedBox(width: 220, child: ProviderTile(provider: list[i], compact: true)),
        ),
      );
}

class _AiBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _AiBanner({required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [AppColors.blue, AppColors.navy]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(children: const [
            Icon(Icons.auto_awesome, color: Colors.white, size: 34),
            SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('AI Construction Assistant', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 2),
                Text('Estimate cement, tiles, paint & costs instantly', style: TextStyle(color: Color(0xFFDCE8FA), fontSize: 13)),
              ]),
            ),
            Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 16),
          ]),
        ),
      );
}
