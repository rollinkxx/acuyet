import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'notifier.dart';
import 'theme.dart';
import 'screens/gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
  ));
  await Notifier.instance.init();
  final state = AppState();
  await state.load();
  runApp(AcuyetApp(state: state));
}

class AcuyetApp extends StatelessWidget {
  final AppState state;
  const AcuyetApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (_, __) => MaterialApp(
        title: 'Acuyet',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: state.themeMode,
        home: Gate(state: state),
      ),
    );
  }
}
