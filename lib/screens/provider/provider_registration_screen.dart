import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../repositories/repositories.dart';
import '../../services/location_service.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import '../auth/terms_screen.dart';
import 'provider_status_screen.dart';

/// Formats digits as 12345-1234567-1 while typing.
class CnicFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final d = newValue.text.replaceAll(RegExp(r'\D'), '');
    final b = StringBuffer();
    for (var i = 0; i < d.length && i < 13; i++) {
      if (i == 5 || i == 12) b.write('-');
      b.write(d[i]);
    }
    final s = b.toString();
    return TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}

/// Detailed provider registration with CNIC images + live selfie, reviewed by the admin.
/// The account email was already verified with a code on sign-up (replaces phone OTP).
class ProviderRegistrationScreen extends StatefulWidget {
  const ProviderRegistrationScreen({super.key});
  @override
  State<ProviderRegistrationScreen> createState() => _ProviderRegistrationScreenState();
}

class _ProviderRegistrationScreenState extends State<ProviderRegistrationScreen> {
  int _step = 0;
  final _k1 = GlobalKey<FormState>();
  final _k3 = GlobalKey<FormState>();
  final _cnic = TextEditingController();
  final _location = TextEditingController();
  final _desc = TextEditingController();
  XFile? _front, _back, _selfie, _avatar;
  int? _categoryId;
  String? _experience;
  double? _lat, _lng;
  bool _accept = false;
  List<ServiceCategory> _categories = [];
  bool _freeMode = false;

  @override
  void initState() {
    super.initState();
    CatalogRepository.categories().then((r) {
      if (mounted) {
        setState(() {
          _categories = r.categories;
          _freeMode = r.freeMode;
        });
      }
    }).catchError((e) {
      if (mounted) showError(context, e);
    });
  }

  Future<XFile?> _pick(ImageSource src, {bool front = false}) =>
      ImagePicker().pickImage(source: src, imageQuality: 75, maxWidth: 1600, preferredCameraDevice: front ? CameraDevice.front : CameraDevice.rear);

  Future<void> _choose(void Function(XFile) set) async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.white,
      builder: (c) => SafeArea(
        child: Wrap(children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take photo'), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    if (src == null) return;
    final x = await _pick(src);
    if (x != null) setState(() => set(x));
  }

  Future<void> _useGps() async {
    final p = await LocationService.current();
    setState(() {
      _lat = p.latitude;
      _lng = p.longitude;
    });
  }

  void _next() {
    if (_step == 0 && !_k1.currentState!.validate()) return;
    if (_step == 0 && context.read<AuthProvider>().user?.phone == null) {
      showError(context, Exception('Please add your phone number in Profile → Edit profile first'));
      return;
    }
    if (_step == 1) {
      final missing = [if (_front == null) 'CNIC front', if (_back == null) 'CNIC back', if (_selfie == null) 'live selfie', if (_avatar == null) 'profile picture'];
      if (missing.isNotEmpty) {
        showError(context, Exception('Please add: ${missing.join(', ')}'));
        return;
      }
    }
    if (_step == 2 && !_k3.currentState!.validate()) return;
    setState(() => _step++);
  }

  Future<void> _submit() async {
    if (!_accept) throw Exception('Please accept the Provider Terms and Conditions');
    await ProviderRepository.register(
      fields: {
        'cnicNumber': _cnic.text.trim(),
        'categoryId': '$_categoryId',
        'experience': _experience!,
        'serviceLocation': _location.text.trim(),
        'description': _desc.text.trim(),
        'acceptTerms': 'true',
        if (_lat != null) 'latitude': '$_lat',
        if (_lng != null) 'longitude': '$_lng',
      },
      cnicFront: _front!.path,
      cnicBack: _back!.path,
      selfie: _selfie!.path,
      profilePicture: _avatar?.path,
    );
    if (!mounted) return;
    await context.read<AuthProvider>().refreshMe();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(fadeRoute(const ProviderStatusScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthProvider>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Become a provider')),
      body: Column(children: [
        LinearProgressIndicator(value: (_step + 1) / 4, backgroundColor: AppColors.lightBlue, color: AppColors.teal, minHeight: 4),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(['1. Personal & CNIC', '2. Identity documents', '3. Professional details', '4. Review & submit'][_step],
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            if (_step == 0) _personal(u),
            if (_step == 1) _documents(),
            if (_step == 2) _professional(),
            if (_step == 3) _review(),
          ]),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              if (_step > 0)
                Expanded(child: OutlinedButton(onPressed: () => setState(() => _step--), child: const Text('Back'))),
              if (_step > 0) const SizedBox(width: 12),
              Expanded(
                child: _step < 3
                    ? ElevatedButton(onPressed: _next, child: const Text('Next'))
                    : LoadingButton(label: 'Submit for verification', loadingText: 'Uploading...', color: AppColors.teal, onPressed: _submit),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _personal(AppUser u) => Form(
        key: _k1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _info(Icons.person_outline, 'Full name', u.fullName),
              _info(Icons.mail_outline, 'Email', u.email, trailing: const Chip(label: Text('Verified ✓'), backgroundColor: Color(0xFFE6F6EE))),
              _info(Icons.phone_outlined, 'Phone', u.phone ?? 'Add a phone number in your profile'),
              const Text('Your login password is the one you created when signing up.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _cnic,
            label: 'CNIC number',
            hint: '12345-1234567-1',
            icon: Icons.badge_outlined,
            keyboardType: TextInputType.number,
            inputFormatters: [CnicFormatter()],
            validator: Validators.cnic,
          ),
          if (u.phone == null)
            const Text('⚠ A phone number is required for providers. Add it from Profile → Edit profile.', style: TextStyle(color: AppColors.danger)),
        ]),
      );

  Widget _info(IconData i, String l, String v, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Icon(i, color: AppColors.teal),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)), Text(v)])),
          if (trailing != null) trailing,
        ]),
      );

  Widget _documents() => Column(children: [
        _docTile('CNIC front image', _front, Icons.credit_card, () => _choose((x) => _front = x)),
        _docTile('CNIC back image', _back, Icons.credit_card_outlined, () => _choose((x) => _back = x)),
        _docTile('Live selfie (front camera)', _selfie, Icons.face_retouching_natural, () async {
          final x = await _pick(ImageSource.camera, front: true); // camera only: must be a live photo
          if (x != null) setState(() => _selfie = x);
        }),
        _docTile('Profile picture', _avatar, Icons.account_circle_outlined, () => _choose((x) => _avatar = x)),
        const SizedBox(height: 8),
        const Text('🔒 CNIC images and selfie are stored in private storage. Only authorised administrators can view them.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ]);

  Widget _docTile(String label, XFile? f, IconData icon, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          onTap: onTap,
          child: Row(children: [
            f == null
                ? Container(width: 64, height: 64, decoration: BoxDecoration(color: AppColors.lightBlue, borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: AppColors.teal))
                : ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(f.path), width: 64, height: 64, fit: BoxFit.cover)),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
            Icon(f == null ? Icons.add_a_photo_outlined : Icons.check_circle, color: f == null ? AppColors.textMuted : AppColors.success),
          ]),
        ),
      );

  Widget _professional() {
    final selected = _categories.where((c) => c.id == _categoryId).firstOrNull;
    return Form(
      key: _k3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DropdownButtonFormField<int>(
          initialValue: _categoryId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Service category', prefixIcon: Icon(Icons.category_outlined)),
          items: _categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
          onChanged: (v) => setState(() => _categoryId = v),
          validator: (v) => v == null ? 'Select your service' : null,
        ),
        if (selected != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _freeMode || selected.providerTopUpPrice == 0
                  ? '🎉 No activation fee for this service right now.'
                  : 'Service activation fee after approval: ${pkr(selected.providerTopUpPrice)} (paid from your wallet).',
              style: const TextStyle(color: AppColors.teal, fontSize: 13),
            ),
          ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _experience,
          decoration: const InputDecoration(labelText: 'Years of experience', prefixIcon: Icon(Icons.workspace_premium_outlined)),
          items: experienceOptions.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
          onChanged: (v) => setState(() => _experience = v),
          validator: (v) => v == null ? 'Select your experience' : null,
        ),
        const SizedBox(height: 14),
        AppTextField(controller: _location, label: 'Service location (city / areas)', hint: 'e.g. Lahore — DHA, Gulberg', icon: Icons.location_on_outlined, validator: (v) => Validators.minLength(v, 3, 'Service location')),
        LoadingButton(
          label: _lat == null ? 'Save my GPS location (for nearby search)' : 'GPS saved ✓ (${_lat!.toStringAsFixed(3)}, ${_lng!.toStringAsFixed(3)})',
          icon: Icons.my_location,
          variant: ButtonVariant.outlined,
          color: AppColors.teal,
          onPressed: _useGps,
        ),
        const SizedBox(height: 14),
        AppTextField(controller: _desc, label: 'Professional description', hint: 'Your skills, tools, past projects...', maxLines: 4, validator: (v) => Validators.minLength(v, 20, 'Description')),
      ]),
    );
  }

  Widget _review() {
    final cat = _categories.where((c) => c.id == _categoryId).map((c) => c.name).firstOrNull ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _info(Icons.badge_outlined, 'CNIC', _cnic.text),
          _info(Icons.category_outlined, 'Service', cat),
          _info(Icons.workspace_premium_outlined, 'Experience', _experience ?? ''),
          _info(Icons.location_on_outlined, 'Location', _location.text),
          _info(Icons.photo_library_outlined, 'Documents', 'CNIC front, CNIC back, selfie, profile picture'),
        ]),
      ),
      const SizedBox(height: 12),
      CheckboxListTile(
        value: _accept,
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: (v) => setState(() => _accept = v ?? false),
        title: const Text('I accept the Provider Terms and Conditions'),
        subtitle: GestureDetector(
          onTap: () => push(context, const TermsScreen(audience: 'provider', viewOnly: true)),
          child: const Text('Read the provider terms', style: TextStyle(color: AppColors.blue)),
        ),
      ),
      const Text('After you submit, an administrator will verify your identity. You will get a notification when your account is approved.',
          style: TextStyle(color: AppColors.textMuted)),
    ]);
  }
}
