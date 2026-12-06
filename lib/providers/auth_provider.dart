import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config/app_config.dart';
import '../core/api_client.dart';
import '../models/models.dart';
import '../services/push_service.dart';
import '../services/session_storage.dart';
import '../services/socket_service.dart';

/// Holds the logged-in user session (customer/provider) and the separate admin session.
class AuthProvider extends ChangeNotifier {
  final _api = ApiClient.instance;

  AppUser? user;
  String? _token;
  int? demoCode; // only filled by the backend in DEMO_MODE when no email server is configured
  bool emailSent = false;
  String? emailError;

  // admin session (kept in memory only; expires after 8h on the server)
  Map<String, dynamic>? admin;

  bool get isLoggedIn => _token != null && user != null;
  bool get isAdmin => admin != null;

  /// Restores a saved session. Returns true if a valid session exists.
  Future<bool> restore() async {
    final t = await SessionStorage.readToken();
    if (t == null) return false;
    _setToken(t);
    try {
      await refreshMe();
      return true;
    } catch (e) {
      if (e is ApiException && (e.status == 401 || e.status == 403)) await _clear();
      return false;
    }
  }

  void _setToken(String? t) {
    _token = t;
    _api.userToken = t;
  }

  Future<void> _onSession(Map<String, dynamic> r) async {
    final t = r['token'] as String;
    _setToken(t);
    await SessionStorage.saveToken(t);
    user = AppUser.fromJson(Map<String, dynamic>.from(r['user']));
    demoCode = r['demoCode'] == null ? null : int.tryParse(r['demoCode'].toString());
    emailSent = r['emailSent'] == true;
    emailError = r['emailError']?.toString();
    // keep the fingerprint quick-login token fresh for the same account
    final bio = await SessionStorage.readBio();
    if (bio != null && bio.email == user!.email.toLowerCase()) {
      await SessionStorage.saveBio(token: t, email: user!.email, name: user!.fullName);
    }
    if (user!.emailVerified) await _startRealtime();
    notifyListeners();
  }

  /* ---------------- fingerprint / face quick login ---------------- */
  Future<void> enableBiometric() async {
    final t = _token;
    if (t == null || user == null) throw ApiException('Please log in first');
    await SessionStorage.saveBio(token: t, email: user!.email, name: user!.fullName);
  }

  Future<void> loginWithBiometric() async {
    final bio = await SessionStorage.readBio();
    if (bio == null) throw ApiException('Fingerprint login is not set up on this phone');
    _setToken(bio.token);
    try {
      await refreshMe();
    } catch (e) {
      _setToken(null);
      user = null;
      if (e is ApiException && (e.status == 401 || e.status == 403)) {
        await SessionStorage.clearBio();
        throw ApiException('Fingerprint login has expired. Please log in with your password once and turn it on again in Profile.');
      }
      rethrow;
    }
    await SessionStorage.saveToken(bio.token);
    notifyListeners();
  }

  Future<void> _startRealtime() async {
    if (_token == null) return;
    SocketService.instance.connect(_token!);
    await PushService.instance.registerForUser();
  }

  Future<void> refreshMe() async {
    final r = await _api.get('/auth/me');
    user = AppUser.fromJson(Map<String, dynamic>.from(r['user']));
    if (user!.emailVerified) await _startRealtime();
    notifyListeners();
  }

  /* ---------------- email + password ---------------- */
  Future<void> login(String email, String password) async {
    final r = await _api.post('/auth/login', body: {'email': email.trim(), 'password': password});
    await _onSession(r);
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final r = await _api.post('/auth/register', body: {
      'fullName': fullName.trim(),
      'email': email.trim(),
      'phone': phone.trim(),
      'password': password,
      'acceptTerms': true,
    });
    await _onSession(r);
  }

  /* ---------------- Google ---------------- */
  Future<void> signInWithGoogle() async {
    if (!AppConfig.googleSignInEnabled) {
      throw ApiException(
          'Google Sign-In is not configured yet. Add GOOGLE_SERVER_CLIENT_ID to run_config.json (see README).');
    }
    final google = GoogleSignIn(scopes: const ['email', 'profile'], serverClientId: AppConfig.googleServerClientId);
    await google.signOut(); // always show the account picker
    final account = await google.signIn();
    if (account == null) throw ApiException('Google sign-in was cancelled');
    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null) throw ApiException('Google did not return an ID token. Check the OAuth client setup.');
    final r = await _api.post('/auth/google', body: {'idToken': idToken});
    await _onSession(r);
  }

  /* ---------------- email verification (replaces phone OTP) ---------------- */
  Future<void> verifyEmail(String code) async {
    final r = await _api.post('/auth/verify-email', body: {'code': code.trim()});
    user = AppUser.fromJson(Map<String, dynamic>.from(r['user']));
    demoCode = null;
    await _startRealtime();
    notifyListeners();
  }

  Future<void> resendCode() async {
    final r = await _api.post('/auth/send-code');
    demoCode = r['demoCode'] == null ? null : int.tryParse(r['demoCode'].toString());
    emailSent = r['emailSent'] == true;
    emailError = r['emailError']?.toString();
    notifyListeners();
  }

  Future<int?> forgotPassword(String email) async {
    final r = await _api.post('/auth/forgot-password', body: {'email': email.trim()});
    return r['demoCode'] == null ? null : int.tryParse(r['demoCode'].toString());
  }

  Future<void> resetPassword(String email, String code, String newPassword) =>
      _api.post('/auth/reset-password', body: {'email': email.trim(), 'code': code.trim(), 'newPassword': newPassword});

  Future<void> acceptTerms(String audience) async {
    final r = await _api.post('/auth/accept-terms', body: {'audience': audience});
    user = AppUser.fromJson(Map<String, dynamic>.from(r['user']));
    notifyListeners();
  }

  void updateUser(AppUser u) {
    user = u;
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await _api.post('/auth/logout', body: {'deviceToken': PushService.instance.fcmToken});
    } catch (_) {/* offline logout is fine */}
    // Normal logout keeps the fingerprint quick-login for this phone (button on the login page).
    await _clear(keepBiometric: true);
  }

  Future<void> _clear({bool keepBiometric = false}) async {
    SocketService.instance.disconnect();
    PushService.instance.stop();
    await SessionStorage.clearToken();
    if (!keepBiometric) {
      // session became invalid: drop the quick-login too if it used this same token
      final bio = await SessionStorage.readBio();
      if (bio != null && bio.token == _token) await SessionStorage.clearBio();
    }
    _setToken(null);
    user = null;
    notifyListeners();
  }

  /// Called by ApiClient when the server says the session is invalid.
  Future<void> forceLogout() => _clear();

  /* ---------------- admin ---------------- */
  Future<void> adminLogin(String email, String password) async {
    final r = await _api.post('/auth/admin/login', body: {'email': email.trim(), 'password': password}, admin: true);
    _api.adminToken = r['token'] as String;
    admin = Map<String, dynamic>.from(r['admin']);
    notifyListeners();
  }

  void adminLogout() {
    _api.adminToken = null;
    admin = null;
    notifyListeners();
  }
}
