import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';

/// FREE MODE for providers, commission percentage and platform rules.
class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});
  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  final _key = GlobalKey<AsyncLoaderState<Map<String, dynamic>>>();
  DateTime? _until;
  final _days = TextEditingController();
  final _limit = TextEditingController();
  final _hours = TextEditingController();
  bool _filled = false;

  @override
  Widget build(BuildContext context) {
    return AsyncLoader<Map<String, dynamic>>(
      key: _key,
      load: AdminRepository.settings,
      builder: (context, d, reload) {
        final s = Map<String, dynamic>.from(d['settings']);
        final history = (d['commissionHistory'] as List).cast<Map>();
        final freeOn = s['freeModeActive'] == true;
        if (!_filled) {
          _days.text = '${s['ServiceActivationDays'] ?? 30}';
          _limit.text = '${s['ChatViolationLimit'] ?? 3}';
          _hours.text = '${s['ChatBlockHours'] ?? 24}';
          _filled = true;
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            /* ---------------- FREE MODE ---------------- */
            AppCard(
              color: freeOn ? const Color(0xFFE6F6EE) : AppColors.white,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.celebration_outlined, color: freeOn ? AppColors.success : AppColors.indigo, size: 28),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('Free mode for providers', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                  StatusChip(freeOn ? 'Active' : 'Off'),
                ]),
                const SizedBox(height: 8),
                const Text(
                  'When ON, providers use the app for free: no service top-up/activation fee is needed to receive orders, and no commission is deducted on completed orders. All providers are notified.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
                if (freeOn && (s['FreeModeUntil'] ?? '') != '') ...[
                  const SizedBox(height: 6),
                  Text('Ends automatically on ${fmtDateTime(s['FreeModeUntil'])}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 12),
                if (!freeOn) ...[
                  OutlinedButton.icon(
                    onPressed: () async {
                      final now = DateTime.now();
                      final dt = await showDatePicker(context: context, firstDate: now.add(const Duration(days: 1)), lastDate: now.add(const Duration(days: 730)), initialDate: _until ?? now.add(const Duration(days: 30)));
                      setState(() => _until = dt);
                    },
                    icon: const Icon(Icons.event),
                    label: Text(_until == null ? 'Optional end date: until I turn it off' : 'Ends on ${DateFormat('d MMM yyyy').format(_until!)}'),
                  ),
                  const SizedBox(height: 10),
                ],
                LoadingButton(
                  label: freeOn ? 'Turn OFF free mode' : 'Make app FREE for providers',
                  icon: freeOn ? Icons.money_off_csred_outlined : Icons.celebration,
                  variant: freeOn ? ButtonVariant.danger : ButtonVariant.success,
                  onPressed: () async {
                    final ok = await withAdminPassword(context, freeOn ? 'Turn off free mode' : 'Turn on free mode',
                        (pw) => AdminRepository.setFreeMode(!freeOn, _until == null ? null : DateTime(_until!.year, _until!.month, _until!.day, 23, 59).toUtc().toIso8601String(), pw));
                    if (ok && context.mounted) {
                      showSuccess(context, freeOn ? 'Free mode turned off' : 'The app is now free for providers');
                      _until = null;
                      reload();
                    }
                  },
                ),
              ]),
            ),
            const SizedBox(height: 14),
            /* ---------------- COMMISSION ---------------- */
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.percent, color: AppColors.indigo),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('Platform commission', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                  Text('${s['CommissionPercent']}%', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.indigo)),
                ]),
                const SizedBox(height: 6),
                Text('Example: order PKR 10,000 → commission ${pkr(10000 * toNum(s['CommissionPercent']) / 100)}, provider keeps ${pkr(10000 - 10000 * toNum(s['CommissionPercent']) / 100)}.',
                    style: const TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 12),
                LoadingButton(
                  label: 'Change commission %',
                  variant: ButtonVariant.outlined,
                  color: AppColors.indigo,
                  onPressed: () async {
                    String? pct;
                    final ok = await inputDialog(context, title: 'New commission %', label: 'Percentage (0-100)', keyboardType: const TextInputType.numberWithOptions(decimal: true), initial: '${s['CommissionPercent']}', submit: 'Next', onSubmit: (v) async {
                      final n = num.tryParse(v);
                      if (n == null || n < 0 || n > 100) throw Exception('Enter a number from 0 to 100');
                      pct = v;
                    });
                    if (!ok || !context.mounted) return;
                    final done = await withAdminPassword(context, 'Confirm commission change', (pw) => AdminRepository.setCommission(num.parse(pct!), pw));
                    if (done && context.mounted) {
                      showSuccess(context, 'Commission updated to $pct%');
                      reload();
                    }
                  },
                ),
                if (history.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('History', style: TextStyle(fontWeight: FontWeight.w600)),
                  ...history.take(5).map((h) => Text('• ${h['Percentage']}% — ${h['AdminName'] ?? 'Initial'} — ${fmtDate(h['CreatedAt'])}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
                ],
              ]),
            ),
            const SizedBox(height: 14),
            /* ---------------- RULES ---------------- */
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Platform rules', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                AppTextField(controller: _days, label: 'Service activation validity (days)', keyboardType: TextInputType.number),
                AppTextField(controller: _limit, label: 'Chat violations before restriction', keyboardType: TextInputType.number),
                AppTextField(controller: _hours, label: 'Chat restriction duration (hours)', keyboardType: TextInputType.number),
                LoadingButton(
                  label: 'Save settings',
                  color: AppColors.indigo,
                  successMessage: 'Settings saved',
                  onPressed: () async {
                    await AdminRepository.setGeneral({
                      'serviceActivationDays': int.tryParse(_days.text),
                      'chatViolationLimit': int.tryParse(_limit.text),
                      'chatBlockHours': int.tryParse(_hours.text),
                    });
                    reload();
                  },
                ),
              ]),
            ),
          ]),
        );
      },
    );
  }
}
