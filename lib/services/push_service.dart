import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../config/app_config.dart';
import '../core/api_client.dart';
import 'socket_service.dart';

FirebaseOptions get _firebaseOptions => const FirebaseOptions(
      apiKey: AppConfig.firebaseApiKey,
      appId: AppConfig.firebaseAppId,
      messagingSenderId: AppConfig.firebaseSenderId,
      projectId: AppConfig.firebaseProjectId,
    );

/// Background/terminated FCM handler (must be top-level).
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  if (AppConfig.firebaseEnabled && Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: _firebaseOptions);
  }
  // Notification messages are shown by Android automatically in the tray / lock screen.
}

/// Push notifications:
///  * FCM (when Firebase values are provided) -> works in foreground, background, tray and lock screen.
///  * Without Firebase, live socket notifications are still shown as local notifications while the app runs.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  final _local = FlutterLocalNotificationsPlugin();
  bool _firebaseReady = false;
  String? _fcmToken;
  StreamSubscription? _socketSub;
  final ValueNotifier<int> unreadBadge = ValueNotifier<int>(0);

  static const _channel = AndroidNotificationChannel(
    'smartserve_default',
    'Smart Serve',
    description: 'Orders, messages, wallet and account updates',
    importance: Importance.high,
  );

  String? get fcmToken => _fcmToken;

  Future<void> init() async {
    try {
      await _local.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      await _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_channel);
    } catch (e) {
      debugPrint('[push] local notifications init failed: $e');
    }

    if (!AppConfig.firebaseEnabled) {
      debugPrint('[push] Firebase values not provided — FCM disabled (demo).');
      return;
    }
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _firebaseOptions);
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n != null) show(n.title ?? 'Smart Serve', n.body ?? '');
      });
      _firebaseReady = true;
    } catch (e) {
      debugPrint('[push] Firebase init failed: $e');
    }
  }

  /// Asks for notification permission (Android 13+) and registers the device token with the backend.
  Future<void> registerForUser() async {
    _socketSub?.cancel();
    _socketSub = SocketService.instance.notifications.listen((n) {
      unreadBadge.value = unreadBadge.value + 1;
      if (!_firebaseReady) show(n['Title']?.toString() ?? 'Smart Serve', n['Body']?.toString() ?? '');
    });
    if (!_firebaseReady) {
      await _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      return;
    }
    try {
      await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      _fcmToken = await FirebaseMessaging.instance.getToken();
      if (_fcmToken != null) await ApiClient.instance.post('/auth/device-token', body: {'token': _fcmToken});
      FirebaseMessaging.instance.onTokenRefresh.listen((t) {
        _fcmToken = t;
        ApiClient.instance.post('/auth/device-token', body: {'token': t}).catchError((_) => <String, dynamic>{});
      });
    } catch (e) {
      debugPrint('[push] token registration failed: $e');
    }
  }

  void stop() {
    _socketSub?.cancel();
    _socketSub = null;
  }

  Future<void> show(String title, String body) async {
    try {
      await _local.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000 % 100000,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            visibility: NotificationVisibility.public,
          ),
        ),
      );
    } catch (e) {
      debugPrint('[push] show failed: $e');
    }
  }
}
