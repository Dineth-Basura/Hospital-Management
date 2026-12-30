import 'package:flutter/foundation.dart';

/// Fixed settings of the app. The server address is chosen in the app (see ServerSettings).
class AppConfig {
  AppConfig._();

  /// Address the app starts with. Build with `--dart-define=HMS_SERVER=https://hms.example.com` to give everyone the
  /// right one from the start.
  static const String _builtIn = String.fromEnvironment('HMS_SERVER');

  static String get defaultServer {
    if (_builtIn.isNotEmpty) return _builtIn;
    // The Android emulator reaches the PC it runs on at 10.0.2.2.
    return defaultTargetPlatform == TargetPlatform.android ? 'http://10.0.2.2:8080' : 'http://localhost:8080';
  }

  static const String appName = 'MediCare HMS';
  static const String hospitalName = 'MediCare General Hospital';
  static const String currency = 'LKR';

  /// Client-side inactivity timeout (the server also expires idle sessions).
  static const Duration idleTimeout = Duration(minutes: 15);
}
