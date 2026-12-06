import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';

/* ============================ complaints ============================ */
class AdminComplaintsScreen extends StatefulWidget {
  const AdminComplaintsScreen({super.key});
  @override
  State<AdminComplaintsScreen> createState() => _AdminComplaintsScreenState();
}

class _AdminComplaintsScreenState extends State<AdminComplaintsScreen> {
  static const _statuses = ['Submitted', 'UnderReview', 'InProgress', 'Resolved', 'Rejected'];
  String? _filter;
  final _key = GlobalKey<AsyncLoaderState<List<Map<String, dynamic>>>>();

  Future<void> _update(Map<String, dynamic> c) async {
    String status = c['Status'];
    final note = TextEditingController(text: c['AdminNote'] ?? '');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(sheet).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Complaint #${c['Id']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: _statuses.map((s) => ChoiceChip(label: Text(humanize(s)), selected: status == s, onSelected: (_) => set(() => status = s))).toList()),
            const SizedBox(height: 12),
            AppTextField(controller: note, label: 'Note to the user', maxLines: 3),
            LoadingButton(
              label: 'Update & notify user',
              color: AppColors.indigo,
              onPressed: () async {
                await AdminRepository.updateComplaint(toInt(c['Id']), status, note.text.trim());
                if (sheet.mounted) Navigator.pop(sheet, true);
              },
            ),
          ]),
        ),
      ),
    );
    if (ok == true) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), children: [
          for (final s in <String?>[null, ..._statuses])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(s == null ? 'All' : humanize(s)),
                selected: _filter == s,
                onSelected: (_) {
                  setState(() => _filter = s);
                  WidgetsBinding.instance.addPostFrameCallback((_) => _key.currentState?.reload());
                },
              ),
            ),
        ]),
      ),
      Expanded(
        child: AsyncLoader<List<Map<String, dynamic>>>(
          key: _key,
          load: () => AdminRepository.complaints(status: _filter),
          builder: (context, list, reload) {
            if (list.isEmpty) return const EmptyView(icon: Icons.support_agent, title: 'No complaints');
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final c = list[i];
                  return AppCard(
                    onTap: () => _update(c),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('#${c['Id']} • ${c['Subject']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                        StatusChip(c['Status'] ?? ''),
                      ]),
                      Text('${c['UserName']} • ${c['UserEmail']}${c['OrderId'] != null ? ' • Order #${c['OrderId']}' : ''}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                      const SizedBox(height: 6),
                      Text(c['Description'] ?? ''),
                      if (c['ImagePath'] != null) ...[
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: () => openImage(context, c['ImagePath'], admin: true),
                          child: ClipRRect(borderRadius: BorderRadius.circular(10), child: AuthImage(c['ImagePath'], height: 120, width: 160, admin: true)),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(fmtDateTime(c['CreatedAt']), style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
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

/* ============================ orders ============================ */
class AdminOrdersScreen extends StatelessWidget {
  const AdminOrdersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return AsyncLoader<List<Map<String, dynamic>>>(
      load: AdminRepository.orders,
      builder: (context, list, reload) {
        if (list.isEmpty) return const EmptyView(icon: Icons.receipt_long, title: 'No orders yet');
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (_, i) {
              final o = list[i];
              return ListTile(
                title: Text('#${o['Id']} • ${o['CategoryName']}'),
                subtitle: Text('${o['CustomerName']} → ${o['ProviderName']}\n${fmtDate(o['BookingDate'])}${o['Amount'] != null ? ' • ${pkr(toNum(o['Amount']))}' : ''}'),
                isThreeLine: true,
                trailing: StatusChip(o['Status'] ?? ''),
              );
            },
          ),
        );
      },
    );
  }
}

/* ============================ moderation logs ============================ */
class AdminModerationLogsScreen extends StatelessWidget {
  const AdminModerationLogsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return AsyncLoader<List<Map<String, dynamic>>>(
      load: AdminRepository.moderationLogs,
      builder: (context, list, reload) {
        if (list.isEmpty) return const EmptyView(icon: Icons.shield_outlined, title: 'No blocked messages', message: 'Attempts to share contact details will be listed here.');
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (_, i) {
              final m = list[i];
              return ListTile(
                leading: const Icon(Icons.block, color: AppColors.danger),
                title: Text(m['BlockedText'] ?? ''),
                subtitle: Text('${m['FullName']} (${m['ViolationCount']} violations) • ${m['Reasons']}\n${fmtDateTime(m['CreatedAt'])}'),
                isThreeLine: true,
              );
            },
          ),
        );
      },
    );
  }
}

/* ============================ audit log ============================ */
class AdminAuditLogScreen extends StatelessWidget {
  const AdminAuditLogScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return AsyncLoader<List<Map<String, dynamic>>>(
      load: AdminRepository.auditLogs,
      builder: (context, list, reload) {
        if (list.isEmpty) return const EmptyView(icon: Icons.history, title: 'No admin actions yet');
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (_, i) {
              final l = list[i];
              return ListTile(
                dense: true,
                leading: const Icon(Icons.history_toggle_off, color: AppColors.indigo),
                title: Text(l['Action'] ?? ''),
                subtitle: Text('${l['AdminName'] ?? 'System'}${l['TargetType'] != null ? ' • ${l['TargetType']} #${l['TargetId'] ?? ''}' : ''} • ${fmtDateTime(l['CreatedAt'])}'),
              );
            },
          ),
        );
      },
    );
  }
}

/* ============================ terms ============================ */
class AdminTermsScreen extends StatefulWidget {
  const AdminTermsScreen({super.key});
  @override
  State<AdminTermsScreen> createState() => _AdminTermsScreenState();
}

class _AdminTermsScreenState extends State<AdminTermsScreen> {
  String _audience = 'customer';
  final _version = TextEditingController();
  final _content = TextEditingController();
  String? _loadedFor;

  Future<void> _load() async {
    final t = await CatalogRepository.terms(_audience);
    _content.text = t['Content'] ?? '';
    final v = double.tryParse('${t['Version']}') ?? 1.0;
    _version.text = (v + 0.1).toStringAsFixed(1);
    setState(() => _loadedFor = _audience);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      SegmentedButton<String>(
        segments: const [ButtonSegment(value: 'customer', label: Text('Customer terms')), ButtonSegment(value: 'provider', label: Text('Provider terms'))],
        selected: {_audience},
        onSelectionChanged: (s) => setState(() {
          _audience = s.first;
          _loadedFor = null;
        }),
      ),
      const SizedBox(height: 12),
      if (_loadedFor != _audience)
        LoadingButton(label: 'Load current $_audience terms', icon: Icons.download, variant: ButtonVariant.outlined, color: AppColors.indigo, onPressed: _load)
      else ...[
        AppTextField(controller: _version, label: 'New version number', icon: Icons.tag),
        AppTextField(controller: _content, label: 'Terms content', maxLines: 18),
        const Text('Publishing a new version asks users to accept it again the next time they choose this role.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 10),
        LoadingButton(
          label: 'Publish new version',
          color: AppColors.indigo,
          successMessage: 'Terms published',
          onPressed: () => AdminRepository.publishTerms(_audience, _version.text.trim(), _content.text.trim()),
        ),
      ],
    ]);
  }
}
