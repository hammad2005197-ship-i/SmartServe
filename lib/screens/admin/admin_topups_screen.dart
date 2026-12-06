import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';

/// Admin verifies manual wallet top-ups. Wallets are credited only on approval.
class AdminTopUpsScreen extends StatefulWidget {
  const AdminTopUpsScreen({super.key});
  @override
  State<AdminTopUpsScreen> createState() => _AdminTopUpsScreenState();
}

class _AdminTopUpsScreenState extends State<AdminTopUpsScreen> {
  String _status = 'Pending';
  final _key = GlobalKey<AsyncLoaderState<List<Map<String, dynamic>>>>();

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Row(
          children: ['Pending', 'Approved', 'Rejected']
              .map((s) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s),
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
        child: AsyncLoader<List<Map<String, dynamic>>>(
          key: _key,
          load: () => AdminRepository.topups(_status),
          builder: (context, list, reload) {
            if (list.isEmpty) return EmptyView(icon: Icons.add_card, title: 'No ${_status.toLowerCase()} top-ups');
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final t = list[i];
                  final id = toInt(t['Id']);
                  return AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(pkr(toNum(t['Amount'])), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                        StatusChip(t['Status'] ?? ''),
                      ]),
                      const SizedBox(height: 6),
                      Text('Provider: ${t['ProviderName']} (ID ${t['ProviderId']})'),
                      Text('Method: ${t['Method']} → ${t['AccountHolderName']} ${t['MobileNumber'] ?? t['AccountNumber'] ?? t['IBAN'] ?? ''}'),
                      Text('Transaction ID: ${t['TransactionId']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('Submitted: ${fmtDateTime(t['CreatedAt'])}', style: const TextStyle(color: AppColors.textMuted)),
                      if (t['RejectReason'] != null) Text('Reason: ${t['RejectReason']}', style: const TextStyle(color: AppColors.danger)),
                      if (t['ReviewedByName'] != null) Text('Reviewed by ${t['ReviewedByName']} • ${fmtDateTime(t['ReviewedAt'])}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: () => openImage(context, t['ReceiptPath'], admin: true),
                        child: ClipRRect(borderRadius: BorderRadius.circular(12), child: AuthImage(t['ReceiptPath'], height: 160, width: double.infinity, admin: true)),
                      ),
                      if (t['Status'] == 'Pending') ...[
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger, side: const BorderSide(color: AppColors.danger)),
                              onPressed: () async {
                                String? reason;
                                final ok = await inputDialog(context, title: 'Reject top-up', label: 'Reason (required)', maxLines: 2, submit: 'Next', onSubmit: (v) async {
                                  if (v.length < 5) throw Exception('Please give a clear reason');
                                  reason = v;
                                });
                                if (!ok || !context.mounted) return;
                                final done = await withAdminPassword(context, 'Confirm rejection', (pw) => AdminRepository.rejectTopUp(id, reason!, pw), danger: true);
                                if (done) reload();
                              },
                              icon: const Icon(Icons.close),
                              label: const Text('Reject'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                              onPressed: () async {
                                final sure = await confirmDialog(context,
                                    title: 'Approve ${pkr(toNum(t['Amount']))}?',
                                    message: 'Only approve after you have checked that the money arrived in your ${t['Method']} account with transaction ID ${t['TransactionId']}.',
                                    confirm: 'I verified it');
                                if (!sure || !context.mounted) return;
                                final done = await withAdminPassword(context, 'Confirm approval', (pw) => AdminRepository.approveTopUp(id, pw));
                                if (done && context.mounted) {
                                  showSuccess(context, 'Wallet credited');
                                  reload();
                                }
                              },
                              icon: const Icon(Icons.check),
                              label: const Text('Approve'),
                            ),
                          ),
                        ]),
                      ],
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
