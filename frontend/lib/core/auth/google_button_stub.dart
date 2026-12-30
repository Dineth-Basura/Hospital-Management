import 'package:flutter/widgets.dart';

/// Outside the browser Google sign-in is not offered.
bool get googleSignInSupported => false;

class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.clientId, required this.signUp, required this.onCredential});

  final String clientId;
  final bool signUp;
  final ValueChanged<String> onCredential;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
