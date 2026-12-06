import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';
import '../../repositories/repositories.dart';
import '../../widgets/common.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/loading_button.dart';

/// AI Construction Assistant (customer + provider). Talks to the backend only;
/// the AI API key stays on the server. History is kept on the device.
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});
  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  static const _historyKey = 'ss_ai_history';
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, String>> _messages = [];
  bool _loading = false;
  bool _demo = false;

  static const _examples = [
    'How much cement is needed for a 10x12 room?',
    'How many tiles are needed for an 8x6 bathroom?',
    'What materials are needed for a boundary wall?',
    'What is the estimated cost of kitchen renovation?',
  ];

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_historyKey);
    if (raw == null) return;
    try {
      final list = (jsonDecode(raw) as List).map((e) => Map<String, String>.from(e as Map)).toList();
      if (mounted) setState(() => _messages = list);
      _scrollDown();
    } catch (_) {}
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_historyKey, jsonEncode(_messages.length > 60 ? _messages.sublist(_messages.length - 60) : _messages));
  }

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      });

  Future<void> _ask([String? preset]) async {
    final q = (preset ?? _text.text).trim();
    if (q.isEmpty || _loading) return;
    _text.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': q});
      _loading = true;
    });
    _scrollDown();
    try {
      final r = await AiRepository.ask(_messages);
      setState(() {
        _messages.add({'role': 'assistant', 'content': r.answer});
        _demo = r.demo;
      });
      await _save();
    } catch (e) {
      if (mounted) {
        setState(() => _messages.removeLast());
        _text.text = q;
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
      _scrollDown();
    }
  }

  Future<void> _clear() async {
    final ok = await confirmDialog(context, title: 'Clear chat?', message: 'This deletes the conversation history on this phone.', confirm: 'Clear', danger: true);
    if (!ok) return;
    setState(() => _messages.clear());
    await _save();
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [Icon(Icons.auto_awesome, color: AppColors.blue), SizedBox(width: 8), Text('AI Construction Assistant')]),
        actions: [IconButton(tooltip: 'Clear chat', onPressed: _messages.isEmpty ? null : _clear, icon: const Icon(Icons.delete_sweep_outlined))],
      ),
      body: Column(children: [
        if (_demo)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFF7E0),
            padding: const EdgeInsets.all(8),
            child: const Text('Demo mode — built-in estimator. Configure an AI API key on the server for full answers.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
          ),
        Expanded(
          child: _messages.isEmpty
              ? ListView(padding: const EdgeInsets.all(20), children: [
                  const SizedBox(height: 20),
                  const EmptyView(icon: Icons.construction, title: 'Ask anything about building & renovation', message: 'Materials, quantities, costs, maintenance tips and more.'),
                  ..._examples.map((e) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(onTap: () => _ask(e), child: Row(children: [const Icon(Icons.lightbulb_outline, color: AppColors.blue), const SizedBox(width: 10), Expanded(child: Text(e))])),
                      )),
                ])
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: _messages.length + (_loading ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (i == _messages.length) {
                      return const Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.all(12),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
                            SizedBox(width: 10),
                            Text('Thinking…', style: TextStyle(color: AppColors.textMuted)),
                          ]),
                        ),
                      );
                    }
                    final m = _messages[i];
                    final mine = m['role'] == 'user';
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 5),
                        padding: const EdgeInsets.all(12),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
                        decoration: BoxDecoration(
                          color: mine ? AppColors.blue : AppColors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: mine ? null : Border.all(color: AppColors.border),
                        ),
                        child: SelectableText(m['content'] ?? '', style: TextStyle(color: mine ? Colors.white : AppColors.text, height: 1.4)),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(color: AppColors.white, border: Border(top: BorderSide(color: AppColors.border))),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _ask(),
                  decoration: const InputDecoration(hintText: 'Ask about cement, tiles, costs…', contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: AppColors.blue),
                  onPressed: _loading ? null : () => _ask(),
                  icon: _loading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : const Icon(Icons.send_rounded, color: Colors.white),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
