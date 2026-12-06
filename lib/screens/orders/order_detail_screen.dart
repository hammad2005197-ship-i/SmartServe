import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../services/location_service.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/osm_map.dart';
import '../chat/chat_screen.dart';
import '../common/complaints_screen.dart';

class OrderDetailScreen extends StatefulWidget {
  final int orderId;
  const OrderDetailScreen({super.key, required this.orderId});
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  final _key = GlobalKey<AsyncLoaderState<OrderModel>>();
  Future<void> _reload() async => _key.currentState?.reload();

  static const _steps = ['Pending', 'Accepted', 'InProgress', 'Completed'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Order #${widget.orderId}')),
      body: AsyncLoader<OrderModel>(
        key: _key,
        load: () => OrderRepository.get(widget.orderId),
        builder: (context, o, reload) => RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            _header(o),
            const SizedBox(height: 12),
            _timeline(o),
            const SizedBox(height: 12),
            _details(o),
            if (o.images.isNotEmpty) ...[
              const SectionTitle('Photos'),
              SizedBox(
                height: 90,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: o.images.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: () => openImage(context, o.images[i]),
                    child: ClipRRect(borderRadius: BorderRadius.circular(12), child: AuthImage(o.images[i], width: 90, height: 90)),
                  ),
                ),
              ),
            ],
            _location(o),
            const SizedBox(height: 16),
            ..._actions(o),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }

  Widget _header(OrderModel o) {
    final isProvider = o.role == 'provider';
    return AppCard(
      child: Row(children: [
        Avatar(path: isProvider ? o.customerPicture : o.providerPicture, name: isProvider ? o.customerName : o.providerName, size: 52),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isProvider ? o.customerName : o.providerName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text(isProvider ? 'Customer' : o.category, style: const TextStyle(color: AppColors.textMuted)),
          ]),
        ),
        StatusChip(o.status),
      ]),
    );
  }

  Widget _timeline(OrderModel o) {
    if (['Rejected', 'Cancelled'].contains(o.status)) {
      return AppCard(
        color: const Color(0xFFFFF1F1),
        child: Row(children: [
          const Icon(Icons.info_outline, color: AppColors.danger),
          const SizedBox(width: 10),
          Expanded(child: Text('This order was ${o.status.toLowerCase()}${o.rejectReason != null ? ': ${o.rejectReason}' : '.'}')),
        ]),
      );
    }
    final idx = _steps.indexOf(o.status);
    return AppCard(
      child: Row(
        children: List.generate(_steps.length, (i) {
          final done = i <= idx;
          return Expanded(
            child: Column(children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: done ? AppColors.blue : AppColors.border,
                child: Icon(done ? Icons.check : Icons.circle_outlined, size: 14, color: Colors.white),
              ),
              const SizedBox(height: 6),
              Text(humanize(_steps[i]), style: TextStyle(fontSize: 11, color: done ? AppColors.navy : AppColors.textMuted)),
            ]),
          );
        }),
      ),
    );
  }

  Widget _details(OrderModel o) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _row(Icons.category_outlined, 'Service', o.category),
          _row(Icons.event_outlined, 'Booking', '${o.bookingDate} at ${o.bookingTime}'),
          _row(Icons.home_outlined, 'Address', o.address),
          if (o.amount != null) _row(Icons.payments_outlined, 'Amount', pkr(o.amount)),
          _row(Icons.access_time, 'Created', o.createdAt),
          const Divider(height: 24),
          const Text('Requirements', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(o.requirements, style: const TextStyle(height: 1.45)),
        ]),
      );

  Widget _row(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: AppColors.blue),
          const SizedBox(width: 10),
          SizedBox(width: 80, child: Text(label, style: const TextStyle(color: AppColors.textMuted))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w500))),
        ]),
      );

  Widget _location(OrderModel o) {
    if (o.lat == null || o.lng == null) {
      if (o.role == 'provider' && o.status == 'Pending') {
        return const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text('The exact map location becomes visible after you accept this order.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        );
      }
      return const SizedBox.shrink();
    }
    final ll = LatLng(o.lat!, o.lng!);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Service location'),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(height: 180, child: OsmMap(center: ll, marker: ll, interactive: false)),
      ),
      const SizedBox(height: 10),
      LoadingButton(
        label: 'View on Google Maps',
        icon: Icons.map_outlined,
        variant: ButtonVariant.outlined,
        onPressed: () => LocationService.openInGoogleMaps(o.lat!, o.lng!),
      ),
      if (o.role == 'provider') ...[
        const SizedBox(height: 10),
        LoadingButton(label: 'Open Google Maps directions', icon: Icons.directions, variant: ButtonVariant.outlined, onPressed: () => LocationService.openDirections(o.lat!, o.lng!)),
      ],
    ]);
  }

  List<Widget> _actions(OrderModel o) {
    final w = <Widget>[];
    void add(Widget b) => w.addAll([b, const SizedBox(height: 10)]);

    if (o.chatOpen) {
      add(LoadingButton(
        label: 'Open chat',
        icon: Icons.chat_bubble_outline,
        onPressed: () async {
          await push(context, ChatScreen(orderId: o.id, title: o.role == 'provider' ? o.customerName : o.providerName));
        },
      ));
    }

    if (o.role == 'provider') {
      if (o.status == 'Pending') {
        add(LoadingButton(
          label: 'Accept order',
          icon: Icons.check_circle_outline,
          variant: ButtonVariant.success,
          onPressed: () async {
            final ok = await inputDialog(context,
                title: 'Accept order',
                label: 'Quoted amount in PKR (optional)',
                required: false,
                keyboardType: TextInputType.number,
                submit: 'Accept',
                helper: 'You can add your quoted price now or when you complete the job.',
                onSubmit: (v) => OrderRepository.accept(o.id, amount: num.tryParse(v.replaceAll(',', ''))));
            if (ok && mounted) {
              showSuccess(context, 'Order accepted. Chat is now open.');
              _reload();
            }
          },
        ));
        add(LoadingButton(
          label: 'Reject order',
          icon: Icons.cancel_outlined,
          variant: ButtonVariant.outlined,
          color: AppColors.danger,
          onPressed: () async {
            final ok = await inputDialog(context, title: 'Reject order', label: 'Reason', submit: 'Reject', danger: true, onSubmit: (v) => OrderRepository.reject(o.id, v));
            if (ok && mounted) _reload();
          },
        ));
      }
      if (o.status == 'Accepted') {
        add(LoadingButton(
          label: 'Start service',
          icon: Icons.play_circle_outline,
          successMessage: 'Customer notified that you started',
          onPressed: () async {
            await OrderRepository.start(o.id);
            await _reload();
          },
        ));
      }
      if (o.status == 'InProgress') {
        add(LoadingButton(
          label: 'Mark as completed',
          icon: Icons.task_alt,
          variant: ButtonVariant.success,
          onPressed: () async {
            final ok = await inputDialog(context,
                title: 'Complete order',
                label: 'Final amount (PKR)',
                initial: o.amount?.toString(),
                keyboardType: TextInputType.number,
                helper: 'Platform commission is calculated on this amount and deducted from your wallet (not in free mode).',
                submit: 'Complete',
                onSubmit: (v) async {
                  final n = num.tryParse(v.replaceAll(',', ''));
                  if (n == null || n < 0) throw Exception('Enter a valid amount');
                  final r = await OrderRepository.complete(o.id, n);
                  final split = r['split'] as Map?;
                  if (split != null && mounted) {
                    showSuccess(context, 'Completed. Commission: ${pkr(toNum(split['commission']))} • You keep ${pkr(toNum(split['providerAmount']))}');
                  }
                });
            if (ok && mounted) _reload();
          },
        ));
      }
    }

    final canCancel = (o.role == 'customer' && ['Pending', 'Accepted'].contains(o.status)) || (o.role == 'provider' && o.status == 'Accepted');
    if (canCancel) {
      add(LoadingButton(
        label: 'Cancel order',
        icon: Icons.block,
        variant: ButtonVariant.text,
        color: AppColors.danger,
        onPressed: () async {
          final ok = await inputDialog(context, title: 'Cancel order', label: 'Reason (optional)', required: false, submit: 'Cancel order', danger: true, onSubmit: (v) => OrderRepository.cancel(o.id, v));
          if (ok && mounted) _reload();
        },
      ));
    }

    if (o.role == 'customer' && o.status == 'Completed' && !o.reviewed) {
      add(LoadingButton(
        label: 'Rate & review',
        icon: Icons.star_outline_rounded,
        onPressed: () async {
          final ok = await showDialog<bool>(context: context, builder: (_) => _ReviewDialog(orderId: o.id));
          if (ok == true && mounted) {
            showSuccess(context, 'Thank you for your review!');
            _reload();
          }
        },
      ));
    }

    add(OutlinedButton.icon(
      onPressed: () => push(context, NewComplaintScreen(orderId: o.id)),
      icon: const Icon(Icons.report_gmailerrorred_outlined),
      label: const Text('Report a problem'),
    ));
    return w;
  }
}

class _ReviewDialog extends StatefulWidget {
  final int orderId;
  const _ReviewDialog({required this.orderId});
  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  int _stars = 5;
  final _c = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.white,
      title: const Text('Rate this service'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            5,
            (i) => IconButton(
              onPressed: () => setState(() => _stars = i + 1),
              icon: Icon(i < _stars ? Icons.star_rounded : Icons.star_border_rounded, size: 36, color: const Color(0xFFF5B301)),
            ),
          ),
        ),
        TextField(controller: _c, maxLines: 3, decoration: const InputDecoration(labelText: 'Write a review (optional)')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        SizedBox(
          width: 130,
          child: LoadingButton(
            label: 'Submit',
            height: 44,
            onPressed: () async {
              await OrderRepository.review(widget.orderId, _stars, _c.text.trim());
              if (context.mounted) Navigator.pop(context, true);
            },
          ),
        ),
      ],
    );
  }
}
