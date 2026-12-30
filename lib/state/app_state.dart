import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/api_client.dart';

class AppState extends ChangeNotifier {
  AppState(this.api) {
    _restoreTheme();
  }

  final ApiClient api;
  bool isRestoring = true;
  ThemeMode themeMode = ThemeMode.system;
  static const _themeKey = 'nms_theme_mode';
  final _themeStorage = const FlutterSecureStorage();
  bool get isAuthenticated => user != null;
  Map<String, dynamic>? user;

  void updateUser(Map<String, dynamic> value) {
    user = value;
    notifyListeners();
  }

  Future<void> _restoreTheme() async {
    final value = await _themeStorage.read(key: _themeKey);
    if (value == 'light') {
      themeMode = ThemeMode.light;
    } else if (value == 'dark') {
      themeMode = ThemeMode.dark;
    } else {
      themeMode = ThemeMode.system;
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    await _themeStorage.write(
      key: _themeKey,
      value: switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      },
    );
    notifyListeners();
  }

  Future<void> restoreSession() async {
    try {
      final token = await api.getToken();
      if (token != null) {
        final data = await api.get('/auth/me');
        user = Map<String, dynamic>.from(data['user'] as Map);
      }
    } on ApiException {
      await api.clearToken();
      user = null;
    } finally {
      isRestoring = false;
      notifyListeners();
    }
  }

  Future<void> login(String phone, String password) async {
    final data = await api.post(
      '/auth/login',
      data: {'phone': phone, 'password': password, 'device_name': 'Flutter'},
    );
    await api.saveToken(data['token'] as String);
    user = Map<String, dynamic>.from(data['user'] as Map);
    notifyListeners();
  }

  Future<void> register(String username, String phone, String password) async {
    final data = await api.post(
      '/auth/register',
      data: {
        'username': username,
        'phone': phone,
        'password': password,
        'device_name': 'Flutter',
      },
    );
    await api.saveToken(data['token'] as String);
    user = Map<String, dynamic>.from(data['user'] as Map);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await api.post('/auth/logout');
    } catch (_) {}
    await api.clearToken();
    user = null;
    notifyListeners();
  }
}
