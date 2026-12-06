import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';

/// Complaint tracking list.
class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({super.key});
  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  final key = GlobalKey<AsyncLoaderState<List<Map<String, dynamic>>>>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My complaints')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.blue,
        foregroundColor: Colors.white,
        onPressed: () async {
          await push(context, const NewComplaintScreen());
          key.currentState?.reload();
        },
        icon: const Icon(Icons.add),
        label: const Text('New complaint'),
      ),
      body: AsyncLoader<List<Map<String, dynamic>>>(
        key: key,
        load: ComplaintRepository.mine,
        builder: (context, list, reload) {
          if (list.isEmpty) return const EmptyView(icon: Icons.support_agent, title: 'No complaints', message: 'If something goes wrong, report it here.');
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final c = list[i];
                return AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('#${c['Id']} • ${c['Subject']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                      StatusChip(c['Status'] ?? ''),
                    ]),
                    const SizedBox(height: 6),
                    Text(c['Description'] ?? '', maxLines: 3, overflow: TextOverflow.ellipsis),
                    if (c['AdminNote'] != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: AppColors.lightBlue, borderRadius: BorderRadius.circular(10)),
                        child: Text('Admin: ${c['AdminNote']}'),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text('${c['OrderId'] != null ? 'Order #${c['OrderId']} • ' : ''}${fmtDateTime(c['CreatedAt'])}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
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

class NewComplaintScreen extends StatefulWidget {
  final int? orderId;
  const NewComplaintScreen({super.key, this.orderId});
  @override
  State<NewComplaintScreen> createState() => _NewComplaintScreenState();
}

class _NewComplaintScreenState extends State<NewComplaintScreen> {
  final _form = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _desc = TextEditingController();
  XFile? _image;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.orderId == null ? 'New complaint' : 'Report order #${widget.orderId}')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          AppTextField(controller: _subject, label: 'Subject', icon: Icons.title, validator: (v) => (v ?? '').trim().length < 3 ? 'Enter a subject' : null),
          AppTextField(controller: _desc, label: 'Describe the problem', maxLines: 5, validator: (v) => (v ?? '').trim().length < 10 ? 'Please add more detail (10+ characters)' : null),
          AppCard(
            onTap: () async {
              final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 1600);
              if (x != null) setState(() => _image = x);
            },
            child: Row(children: [
              _image == null
                  ? const Icon(Icons.attach_file, color: AppColors.blue)
                  : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(File(_image!.path), width: 48, height: 48, fit: BoxFit.cover)),
              const SizedBox(width: 12),
              Expanded(child: Text(_image == null ? 'Attach an image (optional)' : 'Image attached — tap to change')),
            ]),
          ),
          const SizedBox(height: 20),
          LoadingButton(
            label: 'Submit complaint',
            icon: Icons.send,
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              await ComplaintRepository.submit(subject: _subject.text.trim(), description: _desc.text.trim(), orderId: widget.orderId, imagePath: _image?.path);
              if (!context.mounted) return;
              showSuccess(context, 'Complaint submitted. You will be notified about updates.');
              Navigator.pop(context);
            },
          ),
        ]),
      ),
    );
  }
}
