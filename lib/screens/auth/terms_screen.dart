import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../providers/auth_provider.dart';
import '../../repositories/repositories.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';

/// Shows the current Customer or Provider Terms (loaded from the backend, editable by admin).
/// When [viewOnly] is false the user must accept them; acceptance version + time are stored server-side.
class TermsScreen extends StatefulWidget {
  final String audience; // customer | provider
  final bool viewOnly;
  const TermsScreen({super.key, required this.audience, this.viewOnly = false});
  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  bool _checked = false;

  @override
  Widget build(BuildContext context) {
    final title = widget.audience == 'provider' ? 'Provider Terms' : 'Customer Terms';
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(title: Text(title)),
      body: AsyncLoader<Map<String, dynamic>>(
        load: () => CatalogRepository.terms(widget.audience),
        loading: const LoadingView(),
        builder: (context, t, _) => Column(children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Version ${t['Version']}', style: const TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 12),
                Text(t['Content'] ?? '', style: const TextStyle(height: 1.5)),
              ]),
            ),
          ),
          if (!widget.viewOnly)
            SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(color: AppColors.white, border: Border(top: BorderSide(color: AppColors.border))),
                child: Column(children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _checked,
                    onChanged: (v) => setState(() => _checked = v ?? false),
                    title: const Text('I have read and accept these Terms and Conditions'),
                  ),
                  LoadingButton(
                    label: 'Accept and continue',
                    onPressed: _checked
                        ? () async {
                            await context.read<AuthProvider>().acceptTerms(widget.audience);
                            if (context.mounted) Navigator.pop(context, true);
                          }
                        : null,
                  ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
