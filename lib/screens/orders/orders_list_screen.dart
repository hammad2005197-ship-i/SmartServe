import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import 'order_detail_screen.dart';

/// Orders for the customer or provider, filterable by status.
class OrdersListScreen extends StatefulWidget {
  final String role; // customer | provider
  final String? initialStatus;
  const OrdersListScreen({super.key, required this.role, this.initialStatus});
  @override
  State<OrdersListScreen> createState() => _OrdersListScreenState();
}

class _OrdersListScreenState extends State<OrdersListScreen> {
  late String? _status = widget.initialStatus;
  final _key = GlobalKey<AsyncLoaderState<List<OrderModel>>>();
  static const _statuses = [null, 'Pending', 'Accepted', 'InProgress', 'Completed', 'Cancelled', 'Rejected'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.role == 'provider' ? 'Service orders' : 'My orders'), automaticallyImplyLeading: Navigator.canPop(context)),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: _statuses
                .map((s) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(s == null ? 'All' : humanize(s)),
                        selected: _status == s,
                        onSelected: (_) {
                          setState(() => _status = s);
                          WidgetsBinding.instance.addPostFrameCallback((_) => _key.currentState?.reload());
                        },
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: AsyncLoader<List<OrderModel>>(
            key: _key,
            load: () => OrderRepository.list(role: widget.role, status: _status),
            builder: (context, orders, reload) {
              if (orders.isEmpty) {
                return RefreshIndicator(
                  onRefresh: reload,
                  child: ListView(children: [
                    const SizedBox(height: 80),
                    EmptyView(
                      icon: Icons.receipt_long_outlined,
                      title: 'No orders yet',
                      message: widget.role == 'provider' ? 'New customer orders will appear here.' : 'Book a service to see it here.',
                    ),
                  ]),
                );
              }
              return RefreshIndicator(
                onRefresh: reload,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: orders.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final o = orders[i];
                    final isProvider = widget.role == 'provider';
                    return AppCard(
                      onTap: () async {
                        await push(context, OrderDetailScreen(orderId: o.id));
                        reload();
                      },
                      child: Row(children: [
                        Avatar(path: isProvider ? o.customerPicture : o.providerPicture, name: isProvider ? o.customerName : o.providerName),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${o.category} • #${o.id}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(isProvider ? o.customerName : o.providerName, style: const TextStyle(color: AppColors.textMuted)),
                            Text('${o.bookingDate} • ${o.bookingTime}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          StatusChip(o.status),
                          if (o.amount != null) ...[const SizedBox(height: 6), Text(pkr(o.amount), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12))],
                        ]),
                      ]),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}
