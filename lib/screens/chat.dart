import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../api.dart';
import '../app_state.dart';
import '../notifier.dart';
import '../theme.dart';

class _Item {
  final String kind; // user | agent | action | obs
  final String label;
  final String text;
  _Item(this.kind, this.label, this.text);
}

String _texts(dynamic c) {
  if (c is String) return c;
  if (c is List) {
    return c
        .map((e) => e is Map ? (e['text'] ?? '').toString() : e.toString())
        .where((s) => s.isNotEmpty)
        .join('\n');
  }
  return '';
}

_Item? _normalize(Map<String, dynamic> e) {
  final kind = (e['kind'] ?? '').toString();
  final source = (e['source'] ?? '').toString();
  switch (kind) {
    case 'MessageEvent':
      final m = e['llm_message'];
      final text = m is Map ? _texts(m['content']) : _texts(e['message']);
      if (text.isEmpty) return null;
      return _Item(source == 'user' ? 'user' : 'agent', '', text);
    case 'ActionEvent':
      final tool = (e['tool_name'] ?? 'action').toString();
      final a = e['action'];
      String body = '';
      final thought = _texts(e['thought']);
      if (a is Map) {
        body = (a['command'] ?? a['message'] ?? a['path'] ?? jsonEncode(a))
            .toString();
      }
      final full = [if (thought.isNotEmpty) thought, body].join('\n\n');
      if (full.trim().isEmpty) return null;
      return _Item('action', tool, full);
    case 'ObservationEvent':
      final tool = (e['tool_name'] ?? 'result').toString();
      final o = e['observation'];
      String body = '';
      if (o is Map) {
        body = _texts(o['content']);
        if (body.isEmpty) {
          body = (o['output'] ?? o['stdout'] ?? jsonEncode(o)).toString();
        }
      } else if (o != null) {
        body = o.toString();
      }
      if (body.trim().isEmpty) return null;
      return _Item('obs', tool, body);
    case 'AgentErrorEvent':
    case 'ErrorEvent':
      return _Item('obs', 'error',
          (e['error'] ?? e['detail'] ?? jsonEncode(e)).toString());
  }
  return null;
}

class ChatScreen extends StatefulWidget {
  final AppState state;
  final String id;
  final String title;
  const ChatScreen(
      {super.key, required this.state, required this.id, required this.title});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<_Item> _items = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  Timer? _timer;
  String? _convId;
  ConvInfo? _info;
  String _exec = '';
  String? _error;
  bool _starting = true;
  int _lastCount = 0;

  bool get _working => _exec == 'running' || _starting;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      String? id;
      for (var i = 0; i < 60 && mounted; i++) {
        id = await widget.state.api.resolveStartTask(widget.id);
        if (id != null) break;
        await Future.delayed(const Duration(seconds: 2));
      }
      if (id == null || !mounted) {
        if (mounted) {
          setState(() {
            _error = 'Sandbox belum siap. Coba buka lagi sebentar lagi.';
            _starting = false;
          });
        }
        return;
      }
      _convId = id;
      await _poll();
      if (mounted) setState(() => _starting = false);
      _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Gagal memuat: $e';
          _starting = false;
        });
      }
    }
  }

  Future<void> _poll() async {
    final id = _convId;
    if (id == null) return;
    try {
      final info = await widget.state.api.info(id);
      final ev = await widget.state.api.events(id);
      final items = ev.map(_normalize).whereType<_Item>().toList();
      if (!mounted) return;
      final prev = _exec;
      final now = info?.executionStatus ?? prev;
      setState(() {
        _info = info ?? _info;
        _exec = now;
        _items = items;
        _error = null;
      });
      if (prev == 'running' &&
          (now == 'finished' ||
              now == 'idle' ||
              now == 'waiting_for_confirmation' ||
              now == 'error' ||
              now == 'stuck')) {
        Notifier.instance.agentDone(widget.title);
      }
      if (items.length != _lastCount) {
        _lastCount = items.length;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(_scroll.position.maxScrollExtent,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut);
          }
        });
      }
    } catch (e) {
      if (mounted && _items.isEmpty) setState(() => _error = 'Gagal memuat: $e');
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final id = _convId;
    if (text.isEmpty || id == null) return;
    final info = _info ?? await widget.state.api.info(id);
    if (info == null) return;
    _input.clear();
    try {
      await widget.state.api.sendMessage(id, info, text);
      setState(() => _exec = 'running');
      _poll();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Gagal mengirim. Sandbox mungkin sedang tidur.')));
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
                child: Text(_exec,
                    style: const TextStyle(fontSize: 12, color: Colors.grey))),
          )
        ],
      ),
      body: Column(children: [
        if (_error != null)
          Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error))),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            itemCount: _items.length,
            itemBuilder: (_, i) => _Bubble(item: _items[i]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: _working
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: _Thinking())
              : const SizedBox(width: double.infinity),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Row(children: [
              Expanded(
                  child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          hintText: 'Kirim pesan ke agent...'))),
              const SizedBox(width: 8),
              IconButton.filled(
                  onPressed: _send, icon: const Icon(Icons.arrow_upward_rounded)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  final _Item item;
  const _Bubble({required this.item});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (item.kind == 'action' || item.kind == 'obs') {
      final isObs = item.kind == 'obs';
      final t = item.text;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: Container(
            decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: .4),
                borderRadius: BorderRadius.circular(14)),
            child: ExpansionTile(
              dense: true,
              leading: Icon(
                  isObs ? Icons.terminal_rounded : Icons.bolt_rounded,
                  size: 18,
                  color: AppTheme.accent),
              title: Text(item.label.toUpperCase(),
                  style: const TextStyle(fontSize: 12, letterSpacing: 1)),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                      t.length > 4000 ? '${t.substring(0, 4000)}…' : t,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 12)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isUser = item.kind == 'user';
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      builder: (_, v, child) => Opacity(
          opacity: v,
          child: Transform.translate(
              offset: Offset(0, 14 * (1 - v)), child: child)),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          constraints:
              BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .86),
          decoration: BoxDecoration(
            color: isUser
                ? AppTheme.accent.withValues(alpha: .22)
                : scheme.surfaceContainerHighest.withValues(alpha: .6),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isUser ? 18 : 4),
              bottomRight: Radius.circular(isUser ? 4 : 18),
            ),
          ),
          child: MarkdownBody(data: item.text, selectable: true),
        ),
      ),
    );
  }
}

class _Thinking extends StatefulWidget {
  const _Thinking();
  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(3, (i) {
          final t = ((_c.value - i * .2) % 1.0).clamp(0.0, 1.0);
          final s = 6 + 6 * (t < .5 ? t * 2 : (1 - t) * 2);
          return Container(
              margin: const EdgeInsets.all(3),
              width: s,
              height: s,
              decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: AppTheme.accent));
        }),
      ),
    );
  }
}
