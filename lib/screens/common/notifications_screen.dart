import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../services/push_service.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import '../chat/chat_screen.dart';
import '../orders/order_detail_screen.dart';

/// In-app notification centre.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _key = GlobalKey<AsyncLoaderState<List<AppNotification>>>();

  IconData _icon(String type) {
    if (type.startsWith('ORDER') || type == 'NEW_ORDER') return Icons.receipt_long_outlined;
    if (type == 'NEW_MESSAGE') return Icons.chat_bubble_outline;
    if (type.startsWith('WALLET') || type.startsWith('COMMISSION')) return Icons.account_balance_wallet_outlined;
    if (type.startsWith('ACCOUNT')) return Icons.verified_user_outlined;
    if (type.startsWith('COMPLAINT')) return Icons.support_agent;
    return Icons.notifications_none;
  }

  Future<void> _open(AppNotification n) async {
    if (!n.isRead) {
      NotificationRepository.markRead(n.id).catchError((_) {});
      setState(() => n.isRead = true);
      if (PushService.instance.unreadBadge.value > 0) PushService.instance.unreadBadge.value--;
    }
    if (n.refId == null) return;
    if (n.type == 'NEW_MESSAGE') {
      await push(context, ChatScreen(orderId: n.refId!, title: 'Chat'));
    } else if (n.type.contains('ORDER') || n.type == 'NEW_ORDER') {
      await push(context, OrderDetailScreen(orderId: n.refId!));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications'), actions: [
        SizedBox(
          width: 130,
          child: LoadingButton(
            label: 'Mark all read',
            variant: ButtonVariant.text,
            height: 40,
            expand: false,
            onPressed: () async {
              await NotificationRepository.markAllRead();
              PushService.instance.unreadBadge.value = 0;
              await _key.currentState?.reload();
            },
          ),
        ),
      ]),
      body: AsyncLoader<List<AppNotification>>(
        key: _key,
        load: () async => (await NotificationRepository.list()).items,
        builder: (context, items, reload) {
          if (items.isEmpty) {
            return const EmptyView(icon: Icons.notifications_off_outlined, title: 'No notifications', message: 'Order, chat and wallet updates will appear here.');
          }
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final n = items[i];
                return AppCard(
                  color: n.isRead ? AppColors.white : AppColors.lightBlue,
                  onTap: () => _open(n),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CircleAvatar(backgroundColor: AppColors.white, child: Icon(_icon(n.type), color: AppColors.blue)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(n.body, style: const TextStyle(color: AppColors.textMuted)),
                        const SizedBox(height: 4),
                        Text(timeAgo(n.createdAt), style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                      ]),
                    ),
                  ]),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
