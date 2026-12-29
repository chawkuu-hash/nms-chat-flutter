import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'features/auth/auth_screen.dart';
import 'features/main_shell/main_shell.dart';
import 'state/app_state.dart';

class NmsApp extends StatelessWidget {
  const NmsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final seed = const Color(0xFF6750A4);
    final lightTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.light,
      ),
      cardTheme: const CardThemeData(margin: EdgeInsets.zero, elevation: 0),
      navigationBarTheme: NavigationBarThemeData(
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
    final darkTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.dark,
      ),
      cardTheme: const CardThemeData(margin: EdgeInsets.zero, elevation: 0),
      navigationBarTheme: NavigationBarThemeData(
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
    return MaterialApp(
      title: 'NMS Social',
      debugShowCheckedModeBanner: false,
      themeMode: state.themeMode,
      theme: lightTheme,
      darkTheme: darkTheme,
      home: state.isRestoring
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : state.isAuthenticated
          ? const MainShell()
          : const AuthScreen(),
    );
  }
}
