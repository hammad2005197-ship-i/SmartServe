import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'loading_button.dart';

/// Yes/No confirmation. Returns true if confirmed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Confirm',
  bool danger = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: danger ? AppColors.danger : AppColors.blue),
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r == true;
}

/// Asks for a text value (reason, amount...). The async [onSubmit] runs inside a LoadingButton;
/// the dialog closes only when it succeeds.
Future<bool> inputDialog(
  BuildContext context, {
  required String title,
  required String label,
  required Future<void> Function(String value) onSubmit,
  String submit = 'Submit',
  String? initial,
  bool required = true,
  bool obscure = false,
  TextInputType? keyboardType,
  int maxLines = 1,
  String? helper,
  bool danger = false,
}) async {
  final ctrl = TextEditingController(text: initial);
  final formKey = GlobalKey<FormState>();
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title),
      content: Form(
        key: formKey,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (helper != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(helper, style: const TextStyle(color: AppColors.textMuted))),
          TextFormField(
            controller: ctrl,
            autofocus: true,
            obscureText: obscure,
            keyboardType: keyboardType,
            maxLines: obscure ? 1 : maxLines,
            decoration: InputDecoration(labelText: label),
            validator: (v) => required && (v == null || v.trim().isEmpty) ? '$label is required' : null,
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        SizedBox(
          width: 140,
          child: LoadingButton(
            label: submit,
            height: 44,
            variant: danger ? ButtonVariant.danger : ButtonVariant.primary,
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              await onSubmit(ctrl.text.trim());
              if (c.mounted) Navigator.pop(c, true);
            },
          ),
        ),
      ],
    ),
  );
  return r == true;
}

/// Admin re-authentication before sensitive changes. Runs [action] with the typed password.
Future<bool> withAdminPassword(BuildContext context, String title, Future<void> Function(String password) action, {bool danger = false}) {
  return inputDialog(
    context,
    title: title,
    label: 'Admin password',
    helper: 'For security, confirm your admin password to continue.',
    obscure: true,
    submit: 'Confirm',
    danger: danger,
    onSubmit: action,
  );
}
