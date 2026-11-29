import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../api.dart';
import '../app_state.dart';
import '../theme.dart';
import 'chat.dart';

class HomeScreen extends StatefulWidget {
  final AppState state;
  const HomeScreen({super.key, required this.state});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Conversation>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.state.api.conversations();
  }

  void _refresh() =>
      setState(() => _future = widget.state.api.conversations());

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
          Text('Percakapan baru',
              style: Theme.of(ctx).textTheme.titleLarge),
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
      _refresh();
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
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
          IconButton(onPressed: _settings, icon: const Icon(Icons.tune_rounded)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _newChat,
          icon: const Icon(Icons.add),
          label: const Text('Baru')),
      body: FutureBuilder<List<Conversation>>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Gagal memuat percakapan'),
              TextButton(onPressed: _refresh, child: const Text('Coba lagi')),
            ]));
          }
          final items = snap.data!;
          if (items.isEmpty) {
            return const Center(child: Text('Belum ada percakapan'));
          }
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final c = items[i];
                return TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 300 + i * 60),
                  builder: (_, v, child) => Opacity(
                      opacity: v,
                      child: Transform.translate(
                          offset: Offset(0, 20 * (1 - v)), child: child)),
                  child: Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      title: Text(c.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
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
                                    state: widget.state,
                                    id: c.id,
                                    title: c.title)));
                        _refresh();
                      },
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
