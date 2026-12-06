import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import 'chat_screen.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chats'), automaticallyImplyLeading: Navigator.canPop(context)),
      body: AsyncLoader<List<Map<String, dynamic>>>(
        load: ChatRepository.chats,
        builder: (context, chats, reload) {
          if (chats.isEmpty) {
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(children: const [
                SizedBox(height: 80),
                EmptyView(
                  icon: Icons.forum_outlined,
                  title: 'No chats yet',
                  message: 'A chat opens automatically when a provider accepts an order.',
                ),
              ]),
            );
          }
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: chats.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final c = chats[i];
                final unread = toInt(c['Unread']);
                return AppCard(
                  onTap: () async {
                    await push(context, ChatScreen(orderId: toInt(c['OrderId']), title: c['OtherName'] ?? ''));
                    reload();
                  },
                  child: Row(children: [
                    Avatar(path: c['OtherPicture'], name: c['OtherName'] ?? ''),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c['OtherName'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${c['CategoryName']} • Order #${c['OrderId']}', style: const TextStyle(color: AppColors.blue, fontSize: 12)),
                        const SizedBox(height: 2),
                        Text(c['LastMessage'] ?? 'Say hello 👋', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.textMuted)),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(timeAgo(c['LastAt']), style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                      const SizedBox(height: 6),
                      if (unread > 0) Badge(label: Text('$unread'), backgroundColor: AppColors.blue),
                    ]),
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
