import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Fingerprint / Face unlock. Only a yes/no result comes back from the OS —
/// no biometric data is ever read or stored by the app or the backend.
class BiometricService {
  BiometricService._();
  static final _auth = LocalAuthentication();

  static Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> authenticate({String reason = 'Unlock Smart Serve'}) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
    } on PlatformException {
      return false;
    }
  }
}
