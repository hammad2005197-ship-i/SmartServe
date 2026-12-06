import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';

/// Admin: add / edit / delete services (categories) with the provider TOP-UP PRICE.
class AdminServicesScreen extends StatefulWidget {
  const AdminServicesScreen({super.key});
  @override
  State<AdminServicesScreen> createState() => _AdminServicesScreenState();
}

class _AdminServicesScreenState extends State<AdminServicesScreen> {
  final _key = GlobalKey<AsyncLoaderState<List<ServiceCategory>>>();

  Future<void> _edit([ServiceCategory? c]) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ServiceForm(category: c),
    );
    if (ok == true) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.indigo,
        foregroundColor: Colors.white,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add new service'),
      ),
      body: AsyncLoader<List<ServiceCategory>>(
        key: _key,
        load: AdminRepository.categories,
        builder: (context, list, reload) => RefreshIndicator(
          onRefresh: reload,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            itemCount: list.length + 1,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              if (i == 0) {
                return const Text(
                  'The provider top-up price is the activation fee a provider pays from their wallet to receive orders for that service. It is waived while Free Mode is on.',
                  style: TextStyle(color: AppColors.textMuted),
                );
              }
              final c = list[i - 1];
              return AppCard(
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppColors.indigo.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                    child: Icon(categoryIcon(c.iconName), color: c.isActive ? AppColors.indigo : AppColors.textMuted),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: TextStyle(fontWeight: FontWeight.w700, color: c.isActive ? AppColors.navy : AppColors.textMuted)),
                      Text('Provider top-up: ${pkr(c.providerTopUpPrice)} • ${c.providerCount} providers', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      if (!c.isActive) const Text('Hidden from app', style: TextStyle(fontSize: 12, color: AppColors.danger)),
                    ]),
                  ),
                  IconButton(onPressed: () => _edit(c), icon: const Icon(Icons.edit_outlined)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                    onPressed: () async {
                      final sure = await confirmDialog(context, title: 'Delete "${c.name}"?', message: 'If providers or orders use this service it will be hidden instead of deleted.', confirm: 'Delete', danger: true);
                      if (!sure) return;
                      try {
                        final r = await AdminRepository.deleteCategory(c.id);
                        if (context.mounted) showSuccess(context, r['message']?.toString() ?? 'Service deleted');
                        reload();
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    },
                  ),
                ]),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ServiceForm extends StatefulWidget {
  final ServiceCategory? category;
  const _ServiceForm({this.category});
  @override
  State<_ServiceForm> createState() => _ServiceFormState();
}

class _ServiceFormState extends State<_ServiceForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late final _desc = TextEditingController(text: widget.category?.description ?? '');
  late final _price = TextEditingController(text: widget.category == null ? '0' : widget.category!.providerTopUpPrice.toString());
  late final _sort = TextEditingController(text: '${widget.category?.sortOrder ?? 100}');
  late String _icon = widget.category?.iconName ?? 'build';
  late bool _active = widget.category?.isActive ?? true;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.category == null ? 'Add new service' : 'Edit service', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            AppTextField(controller: _name, label: 'Service name', icon: Icons.home_repair_service_outlined, validator: (v) => (v ?? '').trim().length < 2 ? 'Enter a service name' : null),
            AppTextField(
              controller: _price,
              label: 'Provider top-up price (PKR)',
              icon: Icons.payments_outlined,
              keyboardType: TextInputType.number,
              validator: (v) {
                final n = num.tryParse(v ?? '');
                return n == null || n < 0 ? 'Enter 0 or more' : null;
              },
            ),
            AppTextField(controller: _desc, label: 'Short description (optional)', maxLines: 2),
            AppTextField(controller: _sort, label: 'Display order', keyboardType: TextInputType.number),
            const Text('Icon', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: categoryIconNames
                  .map((n) => ChoiceChip(
                        label: Icon(categoryIcon(n), size: 20),
                        selected: _icon == n,
                        onSelected: (_) => setState(() => _icon = n),
                      ))
                  .toList(),
            ),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Visible in the app'), value: _active, onChanged: (v) => setState(() => _active = v)),
            LoadingButton(
              label: 'Save service',
              color: AppColors.indigo,
              successMessage: 'Service saved',
              onPressed: () async {
                if (!_form.currentState!.validate()) return;
                await AdminRepository.saveCategory(id: widget.category?.id, body: {
                  'name': _name.text.trim(),
                  'description': _desc.text.trim(),
                  'iconName': _icon,
                  'providerTopUpPrice': num.parse(_price.text),
                  'isActive': _active,
                  'sortOrder': int.tryParse(_sort.text) ?? 100,
                });
                if (context.mounted) Navigator.pop(context, true);
              },
            ),
          ]),
        ),
      ),
    );
  }
}
