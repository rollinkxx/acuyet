import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../app_state.dart';
import 'login.dart';
import 'home.dart';

/// Decides between login, biometric lock, and home.
class Gate extends StatefulWidget {
  final AppState state;
  const Gate({super.key, required this.state});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> with WidgetsBindingObserver {
  final _auth = LocalAuthentication();
  bool _unlocked = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tryUnlock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused && widget.state.biometricEnabled) {
      setState(() => _unlocked = false);
    }
    if (s == AppLifecycleState.resumed && !_unlocked) _tryUnlock();
  }

  Future<void> _tryUnlock() async {
    if (_busy) return;
    if (!widget.state.loggedIn || !widget.state.biometricEnabled) {
      setState(() => _unlocked = true);
      return;
    }
    _busy = true;
    try {
      final ok = await _auth.authenticate(
          localizedReason: 'Buka Acuyet',
          options: const AuthenticationOptions(stickyAuth: true));
      if (mounted) setState(() => _unlocked = ok);
    } catch (_) {
      if (mounted) setState(() => _unlocked = false);
    }
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (_, __) {
        Widget child;
        if (!widget.state.loggedIn) {
          child = LoginScreen(key: const ValueKey('login'), state: widget.state);
        } else if (!_unlocked) {
          child = Scaffold(
            key: const ValueKey('lock'),
            body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_rounded, size: 64),
                const SizedBox(height: 16),
                FilledButton.icon(
                    onPressed: _tryUnlock,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Buka kunci')),
              ]),
            ),
          );
        } else {
          child = HomeScreen(key: const ValueKey('home'), state: widget.state);
        }
        return AnimatedSwitcher(
            duration: const Duration(milliseconds: 450), child: child);
      },
    );
  }
}
