import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../api.dart';
import '../app_state.dart';
import '../notifier.dart';
import '../theme.dart';

class _Item {
  final String id;
  final String kind; // user | agent | action | obs
  final String label;
  final String text;
  _Item(this.id, this.kind, this.label, this.text);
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
  final id = (e['id'] ?? '').toString();
  final kind = (e['kind'] ?? '').toString();
  final source = (e['source'] ?? '').toString();
  switch (kind) {
    case 'MessageEvent':
      final m = e['llm_message'];
      final text = m is Map ? _texts(m['content']) : _texts(e['message']);
      if (text.isEmpty) return null;
      return _Item(id, source == 'user' ? 'user' : 'agent', '', text);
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
      return _Item(id, 'action', tool, full);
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
      // Keep memory and layout cost low for huge command output.
      if (body.length > 4000) body = '${body.substring(0, 4000)}…';
      return _Item(id, 'obs', tool, body);
    case 'AgentErrorEvent':
    case 'ErrorEvent':
      return _Item(id, 'obs', 'error',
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
  final List<_Item> _pending = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  Timer? _timer;
  String? _convId;
  ConvInfo? _info;
  String _exec = '';
  String? _error;
  bool _starting = true;
  bool _polling = false;
  String _sig = '';
  int _baseline = -1; // items present at first load: shown without animation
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
      _schedule();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Gagal memuat: $e';
          _starting = false;
        });
      }
    }
  }

  // One-shot timer: fast while the agent works, slow when idle.
  void _schedule() {
    _timer?.cancel();
    if (!mounted) return;
    _timer = Timer(Duration(seconds: _working ? 2 : 6), () async {
      await _poll();
      _schedule();
    });
  }

  void _scrollToEnd({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (animate) {
        _scroll.animateTo(max,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      } else {
        _scroll.jumpTo(max);
      }
    });
  }

  Future<void> _poll() async {
    final id = _convId;
    if (id == null || _polling) return;
    _polling = true;
    try {
      final r = await Future.wait<Object?>(
          [widget.state.api.info(id), widget.state.api.events(id)]);
      final info = r[0] as ConvInfo?;
      final ev = r[1] as List<Map<String, dynamic>>;
      if (!mounted) return;

      final last = ev.isEmpty
          ? ''
          : (ev.last['id'] ?? ev.last['timestamp'] ?? '').toString();
      final sig = '${ev.length}:$last';
      final prev = _exec;
      final now = info?.executionStatus ?? prev;
      final eventsChanged = sig != _sig;

      // Rebuild only when something actually changed.
      if (eventsChanged || now != prev || _error != null || info != null) {
        final items = eventsChanged
            ? ev.map(_normalize).whereType<_Item>().toList()
            : _items;
        final firstLoad = _baseline < 0;
        setState(() {
          _info = info ?? _info;
          _exec = now;
          if (eventsChanged) {
            _items = items;
            _sig = sig;
            _pending.removeWhere((p) => items.any(
                (i) => i.kind == 'user' && i.text.trim() == p.text.trim()));
          }
          if (firstLoad) _baseline = items.length;
          _error = null;
        });
        if (eventsChanged && _items.length != _lastCount) {
          _lastCount = _items.length;
          _scrollToEnd(animate: !firstLoad);
        }
      }

      if (prev == 'running' &&
          (now == 'finished' ||
              now == 'idle' ||
              now == 'waiting_for_confirmation' ||
              now == 'error' ||
              now == 'stuck')) {
        Notifier.instance.agentDone(widget.title);
      }
    } catch (e) {
      if (mounted && _items.isEmpty) setState(() => _error = 'Gagal memuat: $e');
    } finally {
      _polling = false;
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final id = _convId;
    if (text.isEmpty || id == null) return;
    HapticFeedback.lightImpact();
    _input.clear();
    final local = _Item(
        'local-${DateTime.now().microsecondsSinceEpoch}', 'user', '', text);
    // Show the message instantly instead of waiting for the next poll.
    setState(() {
      _pending.add(local);
      _exec = 'running';
    });
    _scrollToEnd(animate: true);
    try {
      final info = _info ?? await widget.state.api.info(id);
      if (info == null) throw Exception('no info');
      await widget.state.api.sendMessage(id, info, text);
      _poll();
      _schedule();
    } catch (e) {
      if (!mounted) return;
      setState(() => _pending.remove(local));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Gagal mengirim. Sandbox mungkin sedang tidur.')));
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
    final shown = [..._items, ..._pending];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: _StatusChip(status: _exec))),
        ],
      ),
      body: Column(children: [
        if (_error != null)
          Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error))),
        Expanded(
          child: SelectionArea(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(16),
              itemCount: shown.length,
              itemBuilder: (_, i) {
                final it = shown[i];
                return RepaintBoundary(
                  key: ValueKey(it.id.isEmpty ? 'i$i' : it.id),
                  child: _Bubble(
                      item: it, animate: _baseline >= 0 && i >= _baseline),
                );
              },
            ),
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

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final Color color;
    final String label;
    switch (status) {
      case 'running':
        color = AppTheme.accent;
        label = 'Bekerja';
        break;
      case 'finished':
      case 'idle':
        color = Colors.greenAccent.shade400;
        label = 'Selesai';
        break;
      case 'error':
      case 'stuck':
        color = Colors.redAccent;
        label = 'Error';
        break;
      case 'waiting_for_confirmation':
        color = Colors.orangeAccent;
        label = 'Menunggu';
        break;
      default:
        color = Colors.grey;
        label = status.isEmpty ? '...' : status;
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: color.withValues(alpha: .15),
          borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
        const SizedBox(width: 6),
        Text(label,
            style: TextStyle(
                fontSize: 12, color: color, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  final _Item item;
  final bool animate;
  const _Bubble({required this.item, required this.animate});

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
                  child: Text(t.length > 4000 ? '${t.substring(0, 4000)}…' : t,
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
    final bubble = Align(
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
        // Markdown parsing is costly: only the agent needs it.
        child: isUser ? Text(item.text) : MarkdownBody(data: item.text),
      ),
    );

    if (!animate) return bubble;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      builder: (_, v, child) => Opacity(
          opacity: v,
          child: Transform.translate(
              offset: Offset(0, 14 * (1 - v)), child: child)),
      child: bubble,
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
    return RepaintBoundary(
      child: AnimatedBuilder(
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
      ),
    );
  }
}
