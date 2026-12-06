import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});
  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  String _q = '';
  bool _reported = false;
  final _key = GlobalKey<AsyncLoaderState<List<Map<String, dynamic>>>>();
  void _reload() => WidgetsBinding.instance.addPostFrameCallback((_) => _key.currentState?.reload());

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: TextField(
          decoration: const InputDecoration(hintText: 'Search name, email or phone', prefixIcon: Icon(Icons.search)),
          onSubmitted: (v) {
            setState(() => _q = v.trim());
            _reload();
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          ChoiceChip(label: const Text('All users'), selected: !_reported, onSelected: (_) {
            setState(() => _reported = false);
            _reload();
          }),
          const SizedBox(width: 8),
          ChoiceChip(label: const Text('Reported accounts'), selected: _reported, onSelected: (_) {
            setState(() => _reported = true);
            _reload();
          }),
        ]),
      ),
      Expanded(
        child: AsyncLoader<List<Map<String, dynamic>>>(
          key: _key,
          load: () => AdminRepository.users(q: _q, reported: _reported),
          builder: (context, list, reload) {
            if (list.isEmpty) return const EmptyView(icon: Icons.people_outline, title: 'No users found');
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final u = list[i];
                  return AppCard(
                    onTap: () async {
                      await push(context, AdminUserDetailScreen(userId: toInt(u['Id'])));
                      reload();
                    },
                    child: Row(children: [
                      Avatar(path: u['ProfilePicture'], name: u['FullName'] ?? '', admin: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Flexible(child: Text(u['FullName'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                            if (toBool(u['IsProvider'])) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.engineering, size: 16, color: AppColors.teal)),
                            if (toBool(u['IsReported'])) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.flag, size: 16, color: AppColors.danger)),
                          ]),
                          Text(u['Email'] ?? '', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          Text('Violations: ${u['ViolationCount']} • Joined ${fmtDate(u['CreatedAt'])}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                        ]),
                      ),
                      StatusChip(u['Status'] ?? ''),
                    ]),
                  );
                },
              ),
            );
          },
        ),
      ),
    ]);
  }
}

class AdminUserDetailScreen extends StatefulWidget {
  final int userId;
  const AdminUserDetailScreen({super.key, required this.userId});
  @override
  State<AdminUserDetailScreen> createState() => _AdminUserDetailScreenState();
}

class _AdminUserDetailScreenState extends State<AdminUserDetailScreen> {
  final _key = GlobalKey<AsyncLoaderState<Map<String, dynamic>>>();

  Future<void> _status(String s) async {
    final ok = await confirmDialog(context, title: '$s account?', message: 'Change this account status to $s?', confirm: s, danger: s != 'Active');
    if (!ok) return;
    await AdminRepository.setUserStatus(widget.userId, s);
    if (mounted) showSuccess(context, 'Account is now $s');
    await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('User account')),
      body: AsyncLoader<Map<String, dynamic>>(
        key: _key,
        load: () => AdminRepository.user(widget.userId),
        builder: (context, d, reload) {
          final u = Map<String, dynamic>.from(d['user']);
          final orders = (d['orders'] as List).cast<Map>();
          final violations = (d['violations'] as List).cast<Map>();
          final status = u['Status'] as String;
          return ListView(padding: const EdgeInsets.all(16), children: [
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(path: u['ProfilePicture'], name: u['FullName'] ?? '', size: 56, admin: true),
                  const SizedBox(width: 12),
                  Expanded(child: Text(u['FullName'] ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                  StatusChip(status),
                ]),
                const Divider(height: 24),
                Text('Email: ${u['Email']} ${toBool(u['EmailVerified']) ? '(verified)' : '(not verified)'}'),
                Text('Phone: ${u['Phone'] ?? '—'}'),
                Text('Joined: ${fmtDateTime(u['CreatedAt'])}'),
                Text('Last login: ${fmtDateTime(u['LastLoginAt'])}'),
                Text('Chat violations: ${u['ViolationCount']}${u['ChatBlockedUntil'] != null ? ' • chat restricted until ${fmtDateTime(u['ChatBlockedUntil'])}' : ''}'),
              ]),
            ),
            const SectionTitle('Actions'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (status != 'Active') SizedBox(width: 150, child: LoadingButton(label: 'Activate', variant: ButtonVariant.success, height: 44, onPressed: () => _status('Active'))),
              if (status != 'Suspended') SizedBox(width: 150, child: LoadingButton(label: 'Suspend', variant: ButtonVariant.outlined, color: AppColors.warning, height: 44, onPressed: () => _status('Suspended'))),
              if (status != 'Blocked') SizedBox(width: 150, child: LoadingButton(label: 'Block', variant: ButtonVariant.danger, height: 44, onPressed: () => _status('Blocked'))),
              if (toBool(u['IsReported']))
                SizedBox(
                  width: 240,
                  child: LoadingButton(
                    label: 'Mark report reviewed + lift chat limit',
                    height: 44,
                    variant: ButtonVariant.outlined,
                    onPressed: () async {
                      await AdminRepository.reviewReport(widget.userId, lift: true);
                      await reload();
                    },
                  ),
                ),
            ]),
            const SectionTitle('Blocked chat messages'),
            if (violations.isEmpty) const Text('None', style: TextStyle(color: AppColors.textMuted)),
            ...violations.map((v) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.shield_outlined, color: AppColors.danger),
                  title: Text(v['BlockedText'] ?? ''),
                  subtitle: Text('${v['Reasons']} • ${fmtDateTime(v['CreatedAt'])}'),
                )),
            const SectionTitle('Recent orders'),
            if (orders.isEmpty) const Text('None', style: TextStyle(color: AppColors.textMuted)),
            ...orders.map((o) => ListTile(
                  dense: true,
                  title: Text('Order #${o['Id']} • ${fmtDate(o['BookingDate'])}'),
                  subtitle: Text(o['Amount'] == null ? '' : pkr(toNum(o['Amount']))),
                  trailing: StatusChip(o['Status'] ?? ''),
                )),
          ]);
        },
      ),
    );
  }
}
