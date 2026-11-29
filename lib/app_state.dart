import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'api.dart';

class AppState extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  final Api api = Api();
  String? token;
  bool biometricEnabled = false;
  ThemeMode themeMode = ThemeMode.dark;

  bool get loggedIn => token != null && token!.isNotEmpty;

  Future<void> load() async {
    token = await _storage.read(key: 'api_key');
    biometricEnabled = (await _storage.read(key: 'biometric')) == '1';
    final t = await _storage.read(key: 'theme');
    if (t == 'light') themeMode = ThemeMode.light;
    api.token = token;
  }

  Future<void> login(String key) async {
    api.token = key.trim();
    await api.verify();
    token = key.trim();
    await _storage.write(key: 'api_key', value: token);
    notifyListeners();
  }

  Future<void> logout() async {
    token = null;
    api.token = null;
    await _storage.delete(key: 'api_key');
    notifyListeners();
  }

  Future<void> setBiometric(bool v) async {
    biometricEnabled = v;
    await _storage.write(key: 'biometric', value: v ? '1' : '0');
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    themeMode =
        themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await _storage.write(
        key: 'theme', value: themeMode == ThemeMode.dark ? 'dark' : 'light');
    notifyListeners();
  }
}
