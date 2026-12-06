import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../repositories/repositories.dart';
import '../../services/socket_service.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';

/// Real-time order chat with timestamps, delivery/read receipts, images and
/// server-side contact-sharing moderation (blocked messages are never delivered).
class ChatScreen extends StatefulWidget {
  final int orderId;
  final String title;
  const ChatScreen({super.key, required this.orderId, required this.title});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMessage> _messages = [];
  final List<StreamSubscription> _subs = [];
  int? _chatId;
  bool _loading = true;
  bool _canSend = true;
  bool _sending = false;
  bool _otherTyping = false;
  Object? _error;
  Timer? _typingTimer;
  Timer? _poll;
  DateTime _lastTypingSent = DateTime(2000);

  int get _me => context.read<AuthProvider>().user!.id;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final r = await ChatRepository.messages(widget.orderId);
      _chatId = toInt(r['chatId']);
      _canSend = r['canSend'] == true;
      _messages.addAll((r['messages'] as List).map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m))));
      await SocketService.instance.joinChat(widget.orderId);
      _subs.add(SocketService.instance.messages.listen(_onMessage));
      _subs.add(SocketService.instance.status.listen(_onStatus));
      _subs.add(SocketService.instance.typing.listen((t) {
        if (toInt(t['chatId']) != _chatId || toInt(t['userId']) == _me) return;
        setState(() => _otherTyping = true);
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _otherTyping = false);
        });
      }));
      // fallback polling in case the socket is blocked by the network
      _poll = Timer.periodic(const Duration(seconds: 15), (_) => _fetchNew());
      await ChatRepository.markRead(widget.orderId);
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _loading = false);
    _scrollDown();
  }

  Future<void> _fetchNew() async {
    try {
      final after = _messages.isEmpty ? 0 : _messages.last.id;
      final r = await ChatRepository.messages(widget.orderId, after: after);
      final fresh = (r['messages'] as List).map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m))).toList();
      if (fresh.isNotEmpty) {
        for (final m in fresh) {
          _addUnique(m);
        }
        ChatRepository.markRead(widget.orderId).catchError((_) {});
      }
    } catch (_) {}
  }

  void _addUnique(ChatMessage m) {
    if (_messages.any((x) => x.id == m.id)) return;
    setState(() => _messages.add(m));
    _scrollDown();
  }

  void _onMessage(Map<String, dynamic> d) {
    if (toInt(d['ChatId']) != _chatId || !mounted) return;
    final m = ChatMessage.fromJson(d);
    _addUnique(m);
    if (m.senderId != _me) {
      SocketService.instance.markDelivered(_chatId!, m.id);
      ChatRepository.markRead(widget.orderId).catchError((_) {});
    }
  }

  void _onStatus(Map<String, dynamic> d) {
    final ids = (d['ids'] as List? ?? []).map((e) => toInt(e)).toSet();
    final st = d['status']?.toString() ?? '';
    if (!mounted) return;
    setState(() {
      for (final m in _messages) {
        if (ids.contains(m.id) && !(m.status == 'Read' && st == 'Delivered')) m.status = st;
      }
    });
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  Future<void> _send({String? imagePath}) async {
    final body = _text.text.trim();
    if (_sending || (body.isEmpty && imagePath == null)) return;
    setState(() => _sending = true);
    try {
      final m = await ChatRepository.send(widget.orderId, body: body.isEmpty ? null : body, imagePath: imagePath);
      _text.clear();
      _addUnique(m);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && (e.code == 'CONTACT_BLOCKED' || e.code == 'CHAT_RESTRICTED')) {
        await showDialog(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: AppColors.white,
            icon: const Icon(Icons.shield_outlined, color: AppColors.danger, size: 40),
            title: const Text('Message not sent'),
            content: Text(e.message),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
          ),
        );
      } else {
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 1600);
    if (x != null) await _send(imagePath: x.path);
  }

  void _onTyping(String _) {
    if (_chatId == null) return;
    if (DateTime.now().difference(_lastTypingSent).inSeconds >= 2) {
      _lastTypingSent = DateTime.now();
      SocketService.instance.sendTyping(_chatId!);
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    if (_chatId != null) SocketService.instance.leaveChat(_chatId!);
    _typingTimer?.cancel();
    _poll?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title),
          Text(_otherTyping ? 'typing…' : 'Order #${widget.orderId}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w400)),
        ]),
      ),
      body: _loading
          ? const SkeletonList(count: 6, height: 52)
          : _error != null
              ? ErrorView(error: _error!, onRetry: () async {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  await _init();
                })
              : Column(children: [
                  Container(
                    width: double.infinity,
                    color: AppColors.lightBlue,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: const Text('🔒 For your safety, phone numbers, emails and social media links are blocked in chat.',
                        style: TextStyle(fontSize: 12, color: AppColors.navy)),
                  ),
                  Expanded(
                    child: _messages.isEmpty
                        ? const EmptyView(icon: Icons.waving_hand_outlined, title: 'Start the conversation', message: 'Discuss the job details here.')
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.all(12),
                            itemCount: _messages.length,
                            itemBuilder: (_, i) => _bubble(_messages[i]),
                          ),
                  ),
                  _composer(),
                ]),
    );
  }

  Widget _bubble(ChatMessage m) {
    final mine = m.senderId == _me;
    IconData tick = Icons.check;
    Color tickColor = AppColors.textMuted;
    if (m.status == 'Delivered') tick = Icons.done_all;
    if (m.status == 'Read') {
      tick = Icons.done_all;
      tickColor = AppColors.blue;
    }
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: mine ? AppColors.blue : AppColors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
          border: mine ? null : Border.all(color: AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (m.imagePath != null)
            GestureDetector(
              onTap: () => openImage(context, m.imagePath!),
              child: ClipRRect(borderRadius: BorderRadius.circular(10), child: AuthImage(m.imagePath!, width: 200, height: 160)),
            ),
          if (m.body != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(m.body!, style: TextStyle(color: mine ? Colors.white : AppColors.text, fontSize: 15)),
            ),
          const SizedBox(height: 4),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(fmtTime(m.createdAt.toIso8601String()), style: TextStyle(fontSize: 10.5, color: mine ? Colors.white70 : AppColors.textMuted)),
            if (mine) ...[const SizedBox(width: 4), Icon(tick, size: 14, color: m.status == 'Read' ? Colors.white : (tickColor == AppColors.textMuted ? Colors.white70 : tickColor))],
          ]),
        ]),
      ),
    );
  }

  Widget _composer() {
    if (!_canSend) {
      return const SafeArea(child: Padding(padding: EdgeInsets.all(16), child: Text('This chat is closed.', style: TextStyle(color: AppColors.textMuted))));
    }
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        decoration: const BoxDecoration(color: AppColors.white, border: Border(top: BorderSide(color: AppColors.border))),
        child: Row(children: [
          IconButton(onPressed: _sending ? null : _pickImage, icon: const Icon(Icons.image_outlined, color: AppColors.blue)),
          Expanded(
            child: TextField(
              controller: _text,
              minLines: 1,
              maxLines: 4,
              onChanged: _onTyping,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Type a message', contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: AppColors.blue),
              onPressed: _sending ? null : () => _send(),
              icon: _sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Icon(Icons.send_rounded, color: Colors.white),
            ),
          ),
        ]),
      ),
    );
  }
}
