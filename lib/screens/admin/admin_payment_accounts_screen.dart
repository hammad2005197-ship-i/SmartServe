import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';

/// PAYMENT ACCOUNT MANAGEMENT — receiving accounts shown live on the provider top-up screen.
/// Every change requires the admin password and is written to the change history + audit log.
class AdminPaymentAccountsScreen extends StatefulWidget {
  const AdminPaymentAccountsScreen({super.key});
  @override
  State<AdminPaymentAccountsScreen> createState() => _AdminPaymentAccountsScreenState();
}

class _AdminPaymentAccountsScreenState extends State<AdminPaymentAccountsScreen> {
  final _key = GlobalKey<AsyncLoaderState<List<PaymentAccount>>>();
  Future<void> _reload() async => _key.currentState?.reload();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.indigo,
        foregroundColor: Colors.white,
        onPressed: () async {
          final ok = await push<bool>(context, const PaymentAccountFormScreen());
          if (ok == true) _reload();
        },
        icon: const Icon(Icons.add),
        label: const Text('Add account'),
      ),
      body: AsyncLoader<List<PaymentAccount>>(
        key: _key,
        load: AdminRepository.paymentAccounts,
        builder: (context, list, reload) => RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
            Row(children: [
              const Expanded(child: Text('Providers always see the active accounts below. Changes apply instantly — no app update needed.', style: TextStyle(color: AppColors.textMuted))),
              TextButton.icon(onPressed: () => push(context, const _HistoryScreen()), icon: const Icon(Icons.history), label: const Text('History')),
            ]),
            const SizedBox(height: 8),
            if (list.isEmpty) const EmptyView(icon: Icons.account_balance_outlined, title: 'No receiving accounts', message: 'Add EasyPaisa, JazzCash, SadaPay, NayaPay or bank accounts.'),
            ...list.map((a) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(a.methodLabel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(width: 8),
                        if (a.isDefault) const Chip(label: Text('Default'), visualDensity: VisualDensity.compact),
                        const Spacer(),
                        StatusChip(a.isActive ? 'Active' : 'Inactive'),
                      ]),
                      const SizedBox(height: 6),
                      Text(a.holder, style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (a.accountNumber != null) Text('A/C: ${a.accountNumber}'),
                      if (a.mobile != null) Text('Mobile: ${a.mobile}'),
                      if (a.bank != null) Text('Bank: ${a.bank}${a.branch != null ? ' • ${a.branch}' : ''}'),
                      if (a.iban != null) Text('IBAN: ${a.iban}'),
                      if (a.qr != null) const Text('QR code attached', style: TextStyle(color: AppColors.textMuted)),
                      const Divider(height: 20),
                      Wrap(spacing: 4, children: [
                        TextButton.icon(
                          onPressed: () async {
                            final ok = await push<bool>(context, PaymentAccountFormScreen(account: a));
                            if (ok == true) _reload();
                          },
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final ok = await withAdminPassword(context, a.isActive ? 'Deactivate account' : 'Activate account', (pw) => AdminRepository.setAccountActive(a.id, !a.isActive, pw));
                            if (ok) _reload();
                          },
                          icon: Icon(a.isActive ? Icons.toggle_on : Icons.toggle_off_outlined),
                          label: Text(a.isActive ? 'Deactivate' : 'Activate'),
                        ),
                        if (!a.isDefault && a.isActive)
                          TextButton.icon(
                            onPressed: () async {
                              final ok = await withAdminPassword(context, 'Set as default', (pw) => AdminRepository.setAccountDefault(a.id, pw));
                              if (ok) _reload();
                            },
                            icon: const Icon(Icons.star_outline),
                            label: const Text('Make default'),
                          ),
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                          onPressed: () async {
                            final sure = await confirmDialog(context, title: 'Delete account?', message: 'Providers will no longer see ${a.methodLabel} • ${a.holder}.', confirm: 'Delete', danger: true);
                            if (!sure || !context.mounted) return;
                            final ok = await withAdminPassword(context, 'Delete payment account', (pw) => AdminRepository.deleteAccount(a.id, pw), danger: true);
                            if (ok) _reload();
                          },
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Delete'),
                        ),
                      ]),
                    ]),
                  ),
                )),
          ]),
        ),
      ),
    );
  }
}

class PaymentAccountFormScreen extends StatefulWidget {
  final PaymentAccount? account;
  const PaymentAccountFormScreen({super.key, this.account});
  @override
  State<PaymentAccountFormScreen> createState() => _PaymentAccountFormScreenState();
}

class _PaymentAccountFormScreenState extends State<PaymentAccountFormScreen> {
  final _form = GlobalKey<FormState>();
  static const _methods = ['EasyPaisa', 'JazzCash', 'SadaPay', 'NayaPay', 'BankTransfer', 'Other'];
  late String _method = widget.account?.method ?? 'EasyPaisa';
  late final _holder = TextEditingController(text: widget.account?.holder);
  late final _number = TextEditingController(text: widget.account?.accountNumber);
  late final _mobile = TextEditingController(text: widget.account?.mobile);
  late final _bank = TextEditingController(text: widget.account?.bank);
  late final _iban = TextEditingController(text: widget.account?.iban);
  late final _branch = TextEditingController(text: widget.account?.branch);
  late final _instructions = TextEditingController(text: widget.account?.instructions);
  late bool _active = widget.account?.isActive ?? true;
  XFile? _qr;

  bool get _wallet => ['EasyPaisa', 'JazzCash', 'SadaPay', 'NayaPay'].contains(_method);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.account == null ? 'Add receiving account' : 'Edit receiving account')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<String>(
            initialValue: _method,
            decoration: const InputDecoration(labelText: 'Payment method', prefixIcon: Icon(Icons.account_balance_wallet_outlined)),
            items: _methods.map((m) => DropdownMenuItem(value: m, child: Text(m == 'BankTransfer' ? 'Bank Transfer' : m))).toList(),
            onChanged: (v) => setState(() => _method = v!),
          ),
          const SizedBox(height: 14),
          AppTextField(controller: _holder, label: 'Account holder name', icon: Icons.person_outline, validator: (v) => (v ?? '').trim().length < 3 ? 'Required' : null),
          if (_wallet) AppTextField(controller: _mobile, label: 'Mobile number', icon: Icons.phone_android, keyboardType: TextInputType.phone),
          AppTextField(controller: _number, label: _wallet ? 'Account number (optional)' : 'Account number', icon: Icons.numbers),
          if (!_wallet) ...[
            AppTextField(controller: _bank, label: 'Bank name', icon: Icons.account_balance_outlined, validator: (v) => _method == 'BankTransfer' && (v ?? '').trim().isEmpty ? 'Bank name is required' : null),
            AppTextField(controller: _iban, label: 'IBAN (PK..)', icon: Icons.credit_card),
            AppTextField(controller: _branch, label: 'Branch information', icon: Icons.location_city_outlined),
          ],
          AppTextField(controller: _instructions, label: 'Payment instructions for providers', maxLines: 3),
          AppCard(
            onTap: () async {
              final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90);
              if (x != null) setState(() => _qr = x);
            },
            child: Row(children: [
              _qr != null
                  ? Image.file(File(_qr!.path), width: 56, height: 56)
                  : widget.account?.qr != null
                      ? AuthImage(widget.account!.qr!, width: 56, height: 56, admin: true)
                      : const Icon(Icons.qr_code_2, size: 40, color: AppColors.indigo),
              const SizedBox(width: 12),
              const Expanded(child: Text('QR code image (optional) — tap to choose')),
            ]),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active (visible to providers)'), value: _active, onChanged: (v) => setState(() => _active = v)),
          const SizedBox(height: 8),
          LoadingButton(
            label: widget.account == null ? 'Add account' : 'Update account',
            color: AppColors.indigo,
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              final ok = await withAdminPassword(context, 'Confirm payment account change', (pw) {
                return AdminRepository.savePaymentAccount(
                  id: widget.account?.id,
                  password: pw,
                  qrPath: _qr?.path,
                  fields: {
                    'method': _method,
                    'accountHolderName': _holder.text.trim(),
                    'accountNumber': _number.text.trim(),
                    'mobileNumber': _wallet ? _mobile.text.trim() : '',
                    'bankName': _wallet ? '' : _bank.text.trim(),
                    'iban': _wallet ? '' : _iban.text.trim(),
                    'branchInfo': _wallet ? '' : _branch.text.trim(),
                    'instructions': _instructions.text.trim(),
                    'isActive': '$_active',
                  },
                );
              });
              if (ok && context.mounted) {
                showSuccess(context, 'Payment account saved. Providers will see it immediately.');
                Navigator.pop(context, true);
              }
            },
          ),
        ]),
      ),
    );
  }
}

class _HistoryScreen extends StatelessWidget {
  const _HistoryScreen();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payment account change history')),
      body: AsyncLoader<List<Map<String, dynamic>>>(
        load: AdminRepository.paymentAccountHistory,
        builder: (context, list, reload) {
          if (list.isEmpty) return const EmptyView(icon: Icons.history, title: 'No changes yet');
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (_, i) {
              final h = list[i];
              return ListTile(
                leading: const Icon(Icons.edit_note, color: AppColors.indigo),
                title: Text('${h['Action']} • account #${h['AccountId']}'),
                subtitle: Text('${h['AdminName']} • ${fmtDateTime(h['CreatedAt'])}'),
              );
            },
          );
        },
      ),
    );
  }
}
