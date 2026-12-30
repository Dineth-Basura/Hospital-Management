import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/auth/auth_state.dart';
import 'core/network/api_client.dart';
import 'core/server_settings.dart';
import 'services/api_services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient();
  runApp(MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<ServerSettings>(create: (_) => ServerSettings(api)),
      Provider<Services>.value(value: Services(api)),
      ChangeNotifierProvider<AuthState>(create: (_) => AuthState(api)),
    ],
    child: const HmsApp(),
  ));
}
