import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState(api)..restoreSession(),
      child: const NmsApp(),
    ),
  );
}
