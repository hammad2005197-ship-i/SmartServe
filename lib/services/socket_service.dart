import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../core/api_client.dart';

/// Single Socket.IO connection for live chat messages, receipts, typing and in-app notifications.
class SocketService {
  SocketService._();
  static final SocketService instance = SocketService._();

  io.Socket? _socket;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _status = StreamController<Map<String, dynamic>>.broadcast();
  final _typing = StreamController<Map<String, dynamic>>.broadcast();
  final _notifications = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get messages => _messages.stream;
  Stream<Map<String, dynamic>> get status => _status.stream;
  Stream<Map<String, dynamic>> get typing => _typing.stream;
  Stream<Map<String, dynamic>> get notifications => _notifications.stream;

  Map<String, dynamic> _map(dynamic d) => d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};

  void connect(String token) {
    disconnect();
    final s = io.io(
      ApiClient.instance.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .enableReconnection()
          .disableAutoConnect()
          .build(),
    );
    s.on('message', (d) => _messages.add(_map(d)));
    s.on('status', (d) => _status.add(_map(d)));
    s.on('typing', (d) => _typing.add(_map(d)));
    s.on('notification', (d) => _notifications.add(_map(d)));
    s.connect();
    _socket = s;
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
  }

  Future<int?> joinChat(int orderId) {
    final c = Completer<int?>();
    final s = _socket;
    if (s == null) return Future.value(null);
    s.emitWithAck('join_chat', {'orderId': orderId}, ack: (dynamic d) {
      final m = _map(d);
      if (!c.isCompleted) c.complete(m['ok'] == true ? (m['chatId'] as num?)?.toInt() : null);
    });
    return c.future.timeout(const Duration(seconds: 8), onTimeout: () => null);
  }

  void leaveChat(int chatId) => _socket?.emit('leave_chat', {'chatId': chatId});
  void sendTyping(int chatId) => _socket?.emit('typing', {'chatId': chatId});
  void markDelivered(int chatId, int messageId) => _socket?.emit('delivered', {'chatId': chatId, 'messageId': messageId});
}
