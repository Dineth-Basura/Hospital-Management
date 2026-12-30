import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../widgets/feedback.dart';

/// Shows Google's own account chooser and returns the ID token, which only the hospital server checks. The token is
/// made for the web client ID the server knows; Google recognises this app by its package name and signing key.
class GoogleSignInService {
  GoogleSignInService._();

  /// iOS needs its own client ID in the project first.
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void>? _ready;

  /// Null when the person closes the chooser.
  static Future<String?> credential(String serverClientId) async {
    final google = GoogleSignIn.instance;
    try {
      await (_ready ??= google.initialize(serverClientId: serverClientId));
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      // Ask which account to use every time: a phone can be shared.
      await google.signOut();
      if (token == null) throw const UserMessage('Google did not confirm your account. Please try again.');
      return token;
    } on GoogleSignInException catch (e) {
      if (kDebugMode) debugPrint('Google sign-in: ${e.code.name} ${e.description}');
      final message = messageFor(e.code, e.description);
      if (message == null) return null;
      throw UserMessage(message);
    }
  }

  @visibleForTesting
  static String? messageFor(GoogleSignInExceptionCode code, [String? description]) => switch (code) {
        // Android reports an app that Google does not know as cancelled too, with code 16.
        GoogleSignInExceptionCode.canceled when !(description ?? '').contains('[16]') => null,
        GoogleSignInExceptionCode.canceled ||
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          'Google sign-in is not set up for this app yet. Sign in with your username and password.',
        _ => 'Google sign-in did not finish. Check your connection and that a Google account is on this phone.',
      };
}
