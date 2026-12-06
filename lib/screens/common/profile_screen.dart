import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../services/biometric_service.dart';
import '../../services/session_storage.dart';
import '../../utils/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import '../auth/auth_screen.dart';
import '../auth/role_selection_screen.dart';
import '../auth/terms_screen.dart';
import 'complaints_screen.dart';

/// Profile + settings for both customers and providers.
class ProfileScreen extends StatefulWidget {
  final String role;
  const ProfileScreen({super.key, required this.role});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _bioAvailable = false;
  bool _bioEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadBio();
  }

  Future<void> _loadBio() async {
    final me = context.read<AuthProvider>().user?.email.toLowerCase();
    final a = await BiometricService.isAvailable();
    final bio = await SessionStorage.readBio();
    final e = bio != null && bio.email == me;
    if (mounted) {
      setState(() {
        _bioAvailable = a;
        _bioEnabled = e;
      });
    }
  }

  Future<void> _toggleBio(bool v) async {
    if (v) {
      final ok = await BiometricService.authenticate(reason: 'Confirm to enable biometric login');
      if (!ok) {
        if (mounted) showError(context, ApiException('Biometric confirmation failed'));
        return;
      }
    }
    if (!mounted) return;
    if (v) {
      await context.read<AuthProvider>().enableBiometric();
    } else {
      await SessionStorage.clearBio();
    }
    if (mounted) setState(() => _bioEnabled = v);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final u = auth.user;
    if (u == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: const Text('Profile'), automaticallyImplyLeading: Navigator.canPop(context)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AppCard(
          child: Row(children: [
            Avatar(path: u.profilePicture, name: u.fullName, size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.fullName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text(u.email, style: const TextStyle(color: AppColors.textMuted)),
                if (u.phone != null) Text(u.phone!, style: const TextStyle(color: AppColors.textMuted)),
              ]),
            ),
            IconButton(onPressed: () => push(context, const EditProfileScreen()), icon: const Icon(Icons.edit_outlined, color: AppColors.blue)),
          ]),
        ),
        const SectionTitle('Account'),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.swap_horiz, color: AppColors.blue),
              title: Text(widget.role == 'provider' ? 'Switch to User mode' : 'Switch to Provider mode'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => goRoot(context, const RoleSelectionScreen()),
            ),
            if (_bioAvailable)
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint, color: AppColors.blue),
                title: const Text('Fingerprint / Face unlock'),
                subtitle: const Text('Unlock the app without typing your password'),
                value: _bioEnabled,
                onChanged: _toggleBio,
              ),
            if (u.hasPassword)
              ListTile(
                leading: const Icon(Icons.lock_outline, color: AppColors.blue),
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => push(context, const ChangePasswordScreen()),
              ),
            ListTile(
              leading: const Icon(Icons.support_agent, color: AppColors.blue),
              title: const Text('Complaints & support'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push(context, const ComplaintsScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined, color: AppColors.blue),
              title: Text(widget.role == 'provider' ? 'Provider Terms & Conditions' : 'Terms & Conditions'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push(context, TermsScreen(audience: widget.role == 'provider' ? 'provider' : 'customer', viewOnly: true)),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        LoadingButton(
          label: 'Log out',
          icon: Icons.logout,
          variant: ButtonVariant.outlined,
          color: AppColors.danger,
          onPressed: () async {
            await context.read<AuthProvider>().logout();
            if (context.mounted) goRoot(context, const AuthScreen());
          },
        ),
      ]),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final AppUser _u = context.read<AuthProvider>().user!;
  late final _name = TextEditingController(text: _u.fullName);
  late final _phone = TextEditingController(text: _u.phone ?? '');
  XFile? _pic;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Center(
            child: GestureDetector(
              onTap: () async {
                final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 75, maxWidth: 800);
                if (x != null) setState(() => _pic = x);
              },
              child: Stack(children: [
                _pic == null
                    ? Avatar(path: _u.profilePicture, name: _u.fullName, size: 96)
                    : CircleAvatar(radius: 48, backgroundImage: FileImage(File(_pic!.path))),
                const Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 16, backgroundColor: AppColors.blue, child: Icon(Icons.camera_alt, size: 16, color: Colors.white))),
              ]),
            ),
          ),
          const SizedBox(height: 20),
          AppTextField(controller: _name, label: 'Full name', icon: Icons.person_outline, validator: (v) => Validators.minLength(v, 3, 'Full name')),
          AppTextField(controller: _phone, label: 'Phone number', icon: Icons.phone_outlined, keyboardType: TextInputType.phone, validator: Validators.phone),
          const SizedBox(height: 8),
          LoadingButton(
            label: 'Save changes',
            icon: Icons.save_outlined,
            successMessage: 'Profile updated',
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              final r = await ApiClient.instance.multipart('PUT', '/users/me',
                  fields: {'fullName': _name.text.trim(), 'phone': _phone.text.trim()},
                  files: [if (_pic != null) UploadFile('profilePicture', _pic!.path)]);
              if (!context.mounted) return;
              context.read<AuthProvider>().updateUser(AppUser.fromJson(Map<String, dynamic>.from(r['user'])));
              Navigator.pop(context);
            },
          ),
        ]),
      ),
    );
  }
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _cur = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          AppTextField(controller: _cur, label: 'Current password', icon: Icons.lock_outline, obscure: true, validator: (v) => Validators.required(v, 'Current password')),
          AppTextField(controller: _new, label: 'New password', icon: Icons.lock_reset, obscure: true, validator: Validators.password),
          AppTextField(controller: _confirm, label: 'Confirm new password', icon: Icons.lock_reset, obscure: true, validator: (v) => v != _new.text ? 'Passwords do not match' : null),
          LoadingButton(
            label: 'Update password',
            successMessage: 'Password updated',
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              await ApiClient.instance.post('/users/me/password', body: {'currentPassword': _cur.text, 'newPassword': _new.text});
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ]),
      ),
    );
  }
}
