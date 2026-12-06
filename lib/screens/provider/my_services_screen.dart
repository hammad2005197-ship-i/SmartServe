import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';

/// Provider manages their own service prices.
class MyServicesScreen extends StatefulWidget {
  const MyServicesScreen({super.key});
  @override
  State<MyServicesScreen> createState() => _MyServicesScreenState();
}

class _MyServicesScreenState extends State<MyServicesScreen> {
  final _key = GlobalKey<AsyncLoaderState<List<Map<String, dynamic>>>>();

  Future<void> _edit([Map<String, dynamic>? s]) async {
    final title = TextEditingController(text: s?['Title'] ?? '');
    final price = TextEditingController(text: s == null ? '' : toNum(s['Price']).toString());
    final unit = TextEditingController(text: s?['Unit'] ?? 'per job');
    bool active = s == null ? true : toBool(s['IsActive']);
    final form = GlobalKey<FormState>();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s == null ? 'Add service' : 'Edit service', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              AppTextField(controller: title, label: 'Service title', hint: 'e.g. Ceiling fan installation', validator: (v) => (v ?? '').trim().length < 2 ? 'Enter a title' : null),
              AppTextField(controller: price, label: 'Price (PKR)', keyboardType: TextInputType.number, validator: (v) => num.tryParse(v ?? '') == null ? 'Enter a valid price' : null),
              AppTextField(controller: unit, label: 'Unit', hint: 'per job / per sq ft / per day'),
              if (s != null) SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Visible to customers'), value: active, onChanged: (v) => set(() => active = v)),
              LoadingButton(
                label: 'Save',
                color: AppColors.teal,
                onPressed: () async {
                  if (!form.currentState!.validate()) return;
                  if (s == null) {
                    await ProviderRepository.addService(title.text.trim(), num.parse(price.text), unit.text.trim());
                  } else {
                    await ProviderRepository.updateService(toInt(s['Id']), title.text.trim(), num.parse(price.text), unit.text.trim(), active);
                  }
                  if (c.mounted) Navigator.pop(c, true);
                },
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok == true) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My services & prices')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.teal,
        foregroundColor: Colors.white,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add service'),
      ),
      body: AsyncLoader<List<Map<String, dynamic>>>(
        key: _key,
        load: ProviderRepository.services,
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return const EmptyView(icon: Icons.sell_outlined, title: 'No services yet', message: 'Add the services you offer with your prices.');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final s = list[i];
              return AppCard(
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s['Title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${pkr(toNum(s['Price']))} • ${s['Unit']}', style: const TextStyle(color: AppColors.teal)),
                      if (!toBool(s['IsActive'])) const Text('Hidden', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    ]),
                  ),
                  IconButton(onPressed: () => _edit(s), icon: const Icon(Icons.edit_outlined)),
                  IconButton(
                    onPressed: () async {
                      final ok = await confirmDialog(context, title: 'Delete service?', message: 'Remove "${s['Title']}"?', confirm: 'Delete', danger: true);
                      if (!ok) return;
                      try {
                        await ProviderRepository.deleteService(toInt(s['Id']));
                        reload();
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    },
                    icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}
