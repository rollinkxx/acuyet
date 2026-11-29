import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class Notifier {
  Notifier._();
  static final instance = Notifier._();
  final _plugin = FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    const init = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'));
    await _plugin.initialize(init);
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  Future<void> agentDone(String title) async {
    const d = NotificationDetails(
        android: AndroidNotificationDetails('agent_done', 'Agent selesai',
            channelDescription: 'Notifikasi saat agent selesai',
            importance: Importance.high,
            priority: Priority.high));
    await _plugin.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        'Agent selesai',
        title,
        d);
  }
}
