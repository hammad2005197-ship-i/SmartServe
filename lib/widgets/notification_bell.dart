import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../navigation/app_router.dart';
import '../repositories/repositories.dart';
import '../screens/common/notifications_screen.dart';
import '../services/push_service.dart';

/// Bell icon with live unread badge -> in-app notification centre.
class NotificationBell extends StatefulWidget {
  final Color color;
  const NotificationBell({super.key, this.color = AppColors.navy});
  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final r = await NotificationRepository.list();
      PushService.instance.unreadBadge.value = r.unread;
    } catch (_) {/* badge is best-effort */}
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: PushService.instance.unreadBadge,
      builder: (_, n, __) => IconButton(
        tooltip: 'Notifications',
        onPressed: () async {
          await push(context, const NotificationsScreen());
          _refresh();
        },
        icon: Badge(
          isLabelVisible: n > 0,
          label: Text(n > 99 ? '99+' : '$n'),
          child: Icon(Icons.notifications_none_rounded, color: widget.color, size: 28),
        ),
      ),
    );
  }
}
