import 'package:flutter/foundation.dart';

/// Build-time configuration.
///
/// The release build is served by the Spring Boot server (http://localhost:8080), so by default it calls the API
/// on its own origin. `flutter run` in debug mode (dev server on port 5000) calls http://localhost:8080/api.
/// On Android the default is the emulator's address for the PC (10.0.2.2).
/// Either can be overridden with `--dart-define=API_BASE_URL=http://server:8080/api`.
class AppConfig {
  static const String _override = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_override.isNotEmpty) return _override;
    if (kIsWeb && !kDebugMode) return '${Uri.base.origin}/api';
    // The Android emulator reaches the PC's localhost at 10.0.2.2. A real phone needs the PC's network
    // address instead: --dart-define=API_BASE_URL=http://192.168.x.x:8080/api
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8080/api';
    return 'http://localhost:8080/api';
  }

  static const String appName = 'MediCare HMS';
  static const String hospitalName = 'MediCare General Hospital';
  static const String currency = 'LKR';

  /// Client-side inactivity timeout (the server also expires idle sessions).
  static const Duration idleTimeout = Duration(minutes: 15);
}
