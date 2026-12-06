import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tokens live in the Android Keystore-backed secure storage, never in plain prefs.
class SessionStorage {
  SessionStorage._();
  static const _secure = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));

  static const _kToken = 'ss_user_token';
  static const _kBiometric = 'ss_biometric_enabled';
  static const _kLastRole = 'ss_last_role';

  static Future<String?> readToken() => _secure.read(key: _kToken);
  static Future<void> saveToken(String token) => _secure.write(key: _kToken, value: token);
  static Future<void> clearToken() => _secure.delete(key: _kToken);

  static Future<bool> biometricEnabled() async => (await SharedPreferences.getInstance()).getBool(_kBiometric) ?? false;
  static Future<void> setBiometricEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kBiometric, v);

  /* ---- Fingerprint quick-login (token kept in Keystore-backed storage, only released after a biometric check) ---- */
  static const _kBioToken = 'ss_bio_token';
  static const _kBioEmail = 'ss_bio_email';
  static const _kBioName = 'ss_bio_name';

  static Future<void> saveBio({required String token, required String email, required String name}) async {
    await _secure.write(key: _kBioToken, value: token);
    await _secure.write(key: _kBioEmail, value: email.toLowerCase());
    await _secure.write(key: _kBioName, value: name);
    await setBiometricEnabled(true);
  }

  static Future<({String token, String email, String name})?> readBio() async {
    if (!await biometricEnabled()) return null;
    final t = await _secure.read(key: _kBioToken);
    final e = await _secure.read(key: _kBioEmail);
    if (t == null || e == null) return null;
    return (token: t, email: e, name: await _secure.read(key: _kBioName) ?? '');
  }

  static Future<void> clearBio() async {
    await _secure.delete(key: _kBioToken);
    await _secure.delete(key: _kBioEmail);
    await _secure.delete(key: _kBioName);
    await setBiometricEnabled(false);
  }

  static Future<String?> lastRole() async => (await SharedPreferences.getInstance()).getString(_kLastRole);
  static Future<void> setLastRole(String role) async => (await SharedPreferences.getInstance()).setString(_kLastRole, role);
}
