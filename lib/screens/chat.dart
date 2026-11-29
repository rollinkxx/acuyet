import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../api.dart';
import '../app_state.dart';
import '../notifier.dart';
import '../theme.dart';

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
  final List<Map<String, dynamic>> _events = [];
  final _seen = <dynamic>{};
  final _input = TextEditingController();
  final _scroll = ScrollController();
  io.Socket? _socket;
  String _agentState = 'loading';
  bool _connected = false;

  bool get _working => _agentState == 'running';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ev = await widget.state.api.events(widget.id);
      for (final e in ev) {
        _add(e, notify: false);
      }
    } catch (_) {}
    _connect();
  }

  void _connect() {
    final lastId = _events.isEmpty ? -1 : (_events.last['id'] ?? -1);
    _socket = io.io(
      Api.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setPath('/socket.io')
          .setQuery({
            'conversation_id': widget.id,
            'latest_event_id': lastId,
            'providers_set': '',
          })
          .setExtraHeaders({'Authorization': 'Bearer ${widget.state.token}'})
          .disableAutoConnect()
          .build(),
    );
    _socket!
      ..onConnect((_) => setState(() => _connected = true))
      ..onDisconnect((_) => setState(() => _connected = false))
      ..on('oh_event', (data) {
        if (data is Map) _add(Map<String, dynamic>.from(data));
      })
      ..connect();
  }

  void _add(Map<String, dynamic> e, {bool notify = true}) {
    final id = e['id'];
    if (id != null && !_seen.add(id)) return;
    if (!mounted) return;
    setState(() {
      _events.add(e);
      final extras = e['extras'];
      if (e['observation'] == 'agent_state_changed' && extras is Map) {
        final prev = _agentState;
        _agentState = (extras['agent_state'] ?? '').toString();
        if (notify &&
            prev == 'running' &&
            (_agentState == 'awaiting_user_input' ||
                _agentState == 'finished')) {
          Notifier.instance.agentDone(widget.title);
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
    });
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty || _socket == null) return;
    _socket!.emit('oh_user_action', {
      'action': 'message',
      'args': {
        'content': text,
        'image_urls': [],
        'file_urls': [],
        'timestamp': DateTime.now().toIso8601String(),
      },
    });
    _input.clear();
  }

  @override
  void dispose() {
    _socket?.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _events.where(_isVisible).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Icon(Icons.circle,
                size: 12, color: _connected ? Colors.green : Colors.orange),
          )
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            itemCount: visible.length,
            itemBuilder: (_, i) => _Bubble(event: visible[i]),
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

  static bool _isVisible(Map<String, dynamic> e) {
    if (e['observation'] == 'agent_state_changed') return false;
    if (e['action'] == 'system' || e['action'] == 'change_agent_state') {
      return false;
    }
    return (e['message'] ?? '').toString().isNotEmpty ||
        (e['content'] ?? '').toString().isNotEmpty;
  }
}

class _Bubble extends StatelessWidget {
  final Map<String, dynamic> event;
  const _Bubble({required this.event});

  @override
  Widget build(BuildContext context) {
    final isUser = event['source'] == 'user';
    final isMessage = event['action'] == 'message';
    final text = (event['message'] ?? event['content'] ?? '').toString();
    final scheme = Theme.of(context).colorScheme;

    if (!isMessage) {
      final isObs = event['observation'] != null;
      final label =
          (event['action'] ?? event['observation'] ?? 'event').toString();
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: Container(
            decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withOpacity(.4),
                borderRadius: BorderRadius.circular(14)),
            child: ExpansionTile(
              dense: true,
              leading: Icon(
                  isObs ? Icons.terminal_rounded : Icons.bolt_rounded,
                  size: 18,
                  color: AppTheme.accent),
              title: Text(label.toUpperCase(),
                  style: const TextStyle(fontSize: 12, letterSpacing: 1)),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                      text.length > 4000 ? '${text.substring(0, 4000)}…' : text,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 12)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final content = (event['args'] is Map
            ? (event['args']['content'] ?? text)
            : text)
        .toString();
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
                ? AppTheme.accent.withOpacity(.22)
                : scheme.surfaceContainerHighest.withOpacity(.6),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isUser ? 18 : 4),
              bottomRight: Radius.circular(isUser ? 4 : 18),
            ),
          ),
          child: MarkdownBody(data: content, selectable: true),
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
