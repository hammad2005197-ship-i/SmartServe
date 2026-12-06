import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../repositories/repositories.dart';
import '../../utils/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';

/// Wallet top-up with manual verification.
/// Receiving accounts are fetched LIVE from the backend — nothing is hard-coded in the app,
/// so admin changes appear immediately without an app update.
class TopUpScreen extends StatefulWidget {
  const TopUpScreen({super.key});
  @override
  State<TopUpScreen> createState() => _TopUpScreenState();
}

class _TopUpScreenState extends State<TopUpScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _txn = TextEditingController();
  PaymentAccount? _selected;
  XFile? _receipt;

  Future<void> _submit(List<PaymentAccount> accounts) async {
    if (_selected == null) throw Exception('Select a payment method');
    if (!_form.currentState!.validate()) return;
    if (_receipt == null) throw Exception('Upload your payment receipt screenshot');
    final r = await WalletRepository.submitTopUp(
      accountId: _selected!.id,
      amount: num.parse(_amount.text.replaceAll(',', '')),
      transactionId: _txn.text.trim(),
      receiptPath: _receipt!.path,
    );
    if (!mounted) return;
    showSuccess(context, r['message']?.toString() ?? 'Top-up request submitted');
    Navigator.pop(context, true);
  }

  Widget _copyRow(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        SizedBox(width: 120, child: Text(label, style: const TextStyle(color: AppColors.textMuted))),
        Expanded(child: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w700))),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: value));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$label copied')));
          },
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add funds')),
      body: AsyncLoader<List<PaymentAccount>>(
        load: WalletRepository.paymentAccounts,
        builder: (context, accounts, reload) {
          if (accounts.isEmpty) {
            return const EmptyView(icon: Icons.account_balance_outlined, title: 'No payment accounts yet', message: 'The admin has not added receiving accounts. Please try later.');
          }
          _selected = accounts.where((x) => x.id == _selected?.id).firstOrNull ??
              accounts.firstWhere((x) => x.isDefault, orElse: () => accounts.first);
          final a = _selected!;
          return Form(
            key: _form,
            child: RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                const Text('1. Choose payment method', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: accounts
                      .map((x) => ChoiceChip(
                            label: Text('${x.methodLabel}${accounts.where((y) => y.method == x.method).length > 1 ? ' • ${x.holder.split(' ').first}' : ''}'),
                            selected: x.id == a.id,
                            onSelected: (_) => setState(() => _selected = x),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 16),
                const Text('2. Send money to this account', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 10),
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _copyRow('Method', a.methodLabel),
                    _copyRow('Account holder', a.holder),
                    _copyRow('Account number', a.accountNumber),
                    _copyRow('Mobile number', a.mobile),
                    _copyRow('Bank', a.bank),
                    _copyRow('IBAN', a.iban),
                    _copyRow('Branch', a.branch),
                    if (a.qr != null) ...[
                      const SizedBox(height: 8),
                      Center(child: GestureDetector(onTap: () => openImage(context, a.qr!), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: AuthImage(a.qr!, width: 180, height: 180, fit: BoxFit.contain)))),
                    ],
                    if (a.instructions != null && a.instructions!.isNotEmpty) ...[
                      const Divider(height: 24),
                      Text(a.instructions!, style: const TextStyle(height: 1.4)),
                    ],
                  ]),
                ),
                const SizedBox(height: 16),
                const Text('3. Submit proof', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 10),
                AppTextField(controller: _amount, label: 'Amount sent (PKR)', icon: Icons.payments_outlined, keyboardType: TextInputType.number, validator: (v) => Validators.amount(v, min: 100)),
                AppTextField(controller: _txn, label: 'Transaction ID / TID', icon: Icons.confirmation_number_outlined, validator: (v) => Validators.minLength(v, 4, 'Transaction ID')),
                AppCard(
                  onTap: () async {
                    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80, maxWidth: 1800);
                    if (x != null) setState(() => _receipt = x);
                  },
                  child: Row(children: [
                    _receipt == null
                        ? const Icon(Icons.upload_file, color: AppColors.teal, size: 32)
                        : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(File(_receipt!.path), width: 56, height: 56, fit: BoxFit.cover)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_receipt == null ? 'Upload payment receipt (screenshot)' : 'Receipt attached — tap to change')),
                  ]),
                ),
                const SizedBox(height: 12),
                const Text('Your wallet is credited only after an administrator verifies this transaction.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                const SizedBox(height: 16),
                LoadingButton(label: 'Submit top-up request', icon: Icons.send, color: AppColors.teal, loadingText: 'Processing...', onPressed: () => _submit(accounts)),
                const SizedBox(height: 24),
              ]),
            ),
          );
        },
      ),
    );
  }
}
