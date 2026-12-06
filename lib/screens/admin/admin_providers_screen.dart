import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';

class AdminProvidersScreen extends StatefulWidget {
  const AdminProvidersScreen({super.key});
  @override
  State<AdminProvidersScreen> createState() => _AdminProvidersScreenState();
}

class _AdminProvidersScreenState extends State<AdminProvidersScreen> {
  String? _status = 'Pending';
  String _q = '';
  final _key = GlobalKey<AsyncLoaderState<List<Map<String, dynamic>>>>();
  static const _statuses = [null, 'Pending', 'Approved', 'Rejected', 'Suspended', 'TemporarilyBlocked', 'PermanentlyBlocked'];

  void _reload() => WidgetsBinding.instance.addPostFrameCallback((_) => _key.currentState?.reload());

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: TextField(
          decoration: const InputDecoration(hintText: 'Search name, email or CNIC', prefixIcon: Icon(Icons.search)),
          onSubmitted: (v) {
            setState(() => _q = v.trim());
            _reload();
          },
        ),
      ),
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
                        _reload();
                      },
                    ),
                  ))
              .toList(),
        ),
      ),
      Expanded(
        child: AsyncLoader<List<Map<String, dynamic>>>(
          key: _key,
          load: () => AdminRepository.providers(status: _status, q: _q),
          builder: (context, list, reload) {
            if (list.isEmpty) return const EmptyView(icon: Icons.engineering_outlined, title: 'No providers in this list');
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final p = list[i];
                  return AppCard(
                    onTap: () async {
                      await push(context, AdminProviderDetailScreen(providerId: toInt(p['Id'])));
                      reload();
                    },
                    child: Row(children: [
                      Avatar(path: p['ProfilePicture'], name: p['FullName'] ?? '', admin: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p['FullName'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${p['CategoryName']} • ${p['Experience']}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          Text('${p['Email']} • ${fmtDate(p['CreatedAt'])}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                        ]),
                      ),
                      StatusChip(p['Status'] ?? ''),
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

class AdminProviderDetailScreen extends StatefulWidget {
  final int providerId;
  const AdminProviderDetailScreen({super.key, required this.providerId});
  @override
  State<AdminProviderDetailScreen> createState() => _AdminProviderDetailScreenState();
}

class _AdminProviderDetailScreenState extends State<AdminProviderDetailScreen> {
  final _key = GlobalKey<AsyncLoaderState<Map<String, dynamic>>>();

  Future<void> _setStatus(String status, {bool days = false}) async {
    if (status == 'Approved') {
      await AdminRepository.setProviderStatus(widget.providerId, status);
      if (mounted) showSuccess(context, 'Provider approved');
      await _key.currentState?.reload();
      return;
    }
    int? blockDays;
    if (days) {
      String? d;
      final ok = await inputDialog(context, title: 'Block for how many days?', label: 'Days (1-365)', keyboardType: TextInputType.number, onSubmit: (v) async {
        final n = int.tryParse(v);
        if (n == null || n < 1 || n > 365) throw Exception('Enter 1 to 365');
        d = v;
      });
      if (!ok) return;
      blockDays = int.parse(d!);
    }
    if (!mounted) return;
    final ok = await inputDialog(context,
        title: humanize(status),
        label: 'Reason (shown to the provider)',
        submit: humanize(status),
        danger: true,
        maxLines: 3,
        onSubmit: (reason) => AdminRepository.setProviderStatus(widget.providerId, status, reason: reason, blockDays: blockDays));
    if (ok && mounted) {
      showSuccess(context, 'Provider ${humanize(status).toLowerCase()}');
      await _key.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Provider verification')),
      body: AsyncLoader<Map<String, dynamic>>(
        key: _key,
        load: () => AdminRepository.provider(widget.providerId),
        builder: (context, d, reload) {
          final p = Map<String, dynamic>.from(d['provider']);
          final docs = (d['documents'] as List).cast<Map>();
          final hist = (d['history'] as List).cast<Map>();
          final status = p['Status'] as String;
          String? doc(String t) => docs.where((x) => x['DocType'] == t).map((x) => x['BlobPath'] as String).firstOrNull;
          Widget docTile(String label, String? path) => Expanded(
                child: Column(children: [
                  GestureDetector(
                    onTap: path == null ? null : () => openImage(context, path, admin: true),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: path == null
                          ? Container(height: 110, color: AppColors.lightBlue, child: const Center(child: Text('Missing')))
                          : AuthImage(path, height: 110, width: double.infinity, admin: true),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(label, style: const TextStyle(fontSize: 12)),
                ]),
              );
          return ListView(padding: const EdgeInsets.all(16), children: [
            AppCard(
              child: Row(children: [
                Avatar(path: p['ProfilePicture'], name: p['FullName'] ?? '', size: 60, admin: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p['FullName'] ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(p['Email'] ?? '', style: const TextStyle(color: AppColors.textMuted)),
                    Text(p['Phone'] ?? '', style: const TextStyle(color: AppColors.textMuted)),
                  ]),
                ),
                StatusChip(status),
              ]),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _kv('CNIC', p['CnicNumber']),
                _kv('Service', p['CategoryName']),
                _kv('Experience', p['Experience']),
                _kv('Location', p['ServiceLocation']),
                _kv('Email verified', toBool(p['EmailVerified']) ? 'Yes' : 'No'),
                _kv('Rating', '${toNum(p['Rating']).toStringAsFixed(1)} (${p['Reviews']} reviews)'),
                _kv('Wallet', pkr(toNum(p['Balance']))),
                _kv('Service active until', fmtDate(p['ServiceActiveUntil'])),
                if (p['BlockedUntil'] != null) _kv('Blocked until', fmtDateTime(p['BlockedUntil'])),
                const Divider(height: 20),
                Text(p['Description'] ?? ''),
              ]),
            ),
            const SectionTitle('Identity documents (private)'),
            Row(children: [
              docTile('CNIC front', doc('CnicFront')),
              const SizedBox(width: 8),
              docTile('CNIC back', doc('CnicBack')),
              const SizedBox(width: 8),
              docTile('Live selfie', doc('Selfie')),
            ]),
            const SectionTitle('Actions'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (status != 'Approved')
                SizedBox(width: 160, child: LoadingButton(label: 'Approve', icon: Icons.check, variant: ButtonVariant.success, height: 44, onPressed: () => _setStatus('Approved'))),
              if (status == 'Pending')
                SizedBox(width: 160, child: LoadingButton(label: 'Reject', icon: Icons.close, variant: ButtonVariant.danger, height: 44, onPressed: () => _setStatus('Rejected'))),
              if (status != 'Suspended' && status != 'Pending')
                SizedBox(width: 160, child: LoadingButton(label: 'Suspend', icon: Icons.pause, variant: ButtonVariant.outlined, color: AppColors.warning, height: 44, onPressed: () => _setStatus('Suspended'))),
              if (status != 'TemporarilyBlocked')
                SizedBox(width: 160, child: LoadingButton(label: 'Temp. block', icon: Icons.timer_off_outlined, variant: ButtonVariant.outlined, color: AppColors.danger, height: 44, onPressed: () => _setStatus('TemporarilyBlocked', days: true))),
              if (status != 'PermanentlyBlocked')
                SizedBox(width: 160, child: LoadingButton(label: 'Perm. block', icon: Icons.block, variant: ButtonVariant.outlined, color: AppColors.danger, height: 44, onPressed: () => _setStatus('PermanentlyBlocked'))),
            ]),
            const SizedBox(height: 12),
            LoadingButton(
              label: 'Permanently delete account',
              icon: Icons.delete_forever,
              variant: ButtonVariant.danger,
              onPressed: () async {
                final sure = await confirmDialog(context,
                    title: 'Delete permanently?',
                    message: 'This removes the provider, their CNIC/selfie files and personal data. If they have orders, the account is anonymised to keep order history. This cannot be undone.',
                    confirm: 'Delete',
                    danger: true);
                if (!sure || !context.mounted) return;
                final ok = await withAdminPassword(context, 'Confirm deletion', (pw) => AdminRepository.deleteProvider(widget.providerId, pw), danger: true);
                if (ok && context.mounted) {
                  showSuccess(context, 'Provider deleted');
                  Navigator.pop(context);
                }
              },
            ),
            const SectionTitle('Verification history'),
            ...hist.map((h) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.history),
                  title: Text('${h['OldStatus'] ?? '—'} → ${h['NewStatus']}'),
                  subtitle: Text('${h['Reason'] ?? ''}\n${h['AdminName'] ?? 'System'} • ${fmtDateTime(h['CreatedAt'])}'),
                  isThreeLine: true,
                )),
          ]);
        },
      ),
    );
  }

  Widget _kv(String k, dynamic v) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 140, child: Text(k, style: const TextStyle(color: AppColors.textMuted))),
          Expanded(child: Text('${v ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w500))),
        ]),
      );
}
