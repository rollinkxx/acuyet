import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../api.dart';
import '../app_state.dart';
import '../theme.dart';
import 'chat.dart';

Color _statusColor(String s) {
  switch (s) {
    case 'running':
      return AppTheme.accent;
    case 'finished':
    case 'idle':
      return Colors.greenAccent.shade400;
    case 'error':
    case 'stuck':
      return Colors.redAccent;
    default:
      return Colors.grey;
  }
}

class HomeScreen extends StatefulWidget {
  final AppState state;
  const HomeScreen({super.key, required this.state});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Conversation>? _items;
  Object? _error;
  bool _loading = false;
  bool _introPlayed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Silent refresh: keeps the current list on screen instead of a spinner.
  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final r = await widget.state.api.conversations();
      if (!mounted) return;
      setState(() {
        _items = r;
        _error = null;
      });
    } catch (e) {
      if (mounted && _items == null) setState(() => _error = e);
    } finally {
      _loading = false;
    }
  }

  Future<void> _newChat() async {
    final msgCtrl = TextEditingController();
    final repoCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 8, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Percakapan baru', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
              controller: msgCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                  hintText: 'Apa yang ingin Anda bangun?')),
          const SizedBox(height: 12),
          TextField(
              controller: repoCtrl,
              decoration: const InputDecoration(
                  hintText: 'Repo (opsional): owner/nama')),
          const SizedBox(height: 16),
          SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Mulai'))),
        ]),
      ),
    );
    if (ok != true || msgCtrl.text.trim().isEmpty) return;
    try {
      final id = await widget.state.api
          .createConversation(msgCtrl.text.trim(), repo: repoCtrl.text.trim());
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ChatScreen(
                  state: widget.state, id: id, title: 'Percakapan baru')));
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Gagal membuat percakapan')));
      }
    }
  }

  Future<void> _toggleBiometric(bool v) async {
    if (v) {
      final auth = LocalAuthentication();
      final can = await auth.isDeviceSupported();
      if (!can) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Perangkat tidak mendukung biometrik')));
        }
        return;
      }
    }
    await widget.state.setBiometric(v);
  }

  void _settings() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: widget.state,
        builder: (_, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          SwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title: const Text('Kunci biometrik'),
              value: widget.state.biometricEnabled,
              onChanged: _toggleBiometric),
          ListTile(
              leading: const Icon(Icons.brightness_6_rounded),
              title: const Text('Ganti tema'),
              onTap: widget.state.toggleTheme),
          ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Keluar'),
              onTap: () {
                Navigator.pop(ctx);
                widget.state.logout();
              }),
          const SizedBox(height: 16),
        ]),
      ),
    );
  }

  Widget _body() {
    final items = _items;
    if (items == null) {
      if (_error != null) {
        return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Gagal memuat percakapan'),
          TextButton(onPressed: _load, child: const Text('Coba lagi')),
        ]));
      }
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return const Center(child: Text('Belum ada percakapan'));
    }
    // The intro animation plays once, only for the first screenful.
    final intro = !_introPlayed;
    if (intro) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _introPlayed = true);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final c = items[i];
          final color = _statusColor(c.status);
          final card = Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18)),
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: Container(
                  width: 10,
                  height: 10,
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: color)),
              title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                  [c.repo, c.status]
                      .where((e) => e != null && e.isNotEmpty)
                      .join(' · '),
                  maxLines: 1),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ChatScreen(
                            state: widget.state, id: c.id, title: c.title)));
                _load();
              },
            ),
          );
          if (!intro || i > 7) return RepaintBoundary(child: card);
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 250 + i * 50),
            builder: (_, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(
                    offset: Offset(0, 20 * (1 - v)), child: child)),
            child: card,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Hero(
              tag: 'logo',
              child: Icon(Icons.hub_rounded, color: AppTheme.accent)),
          const SizedBox(width: 10),
          const Text('OpenHands',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
          IconButton(onPressed: _settings, icon: const Icon(Icons.tune_rounded)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _newChat,
          icon: const Icon(Icons.add),
          label: const Text('Baru')),
      body: _body(),
    );
  }
}
