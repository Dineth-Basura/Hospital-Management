import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_identity_services_web/id.dart' as gis;
import 'package:google_identity_services_web/loader.dart' as gis;

bool get googleSignInSupported => true;

/// Loads Google's script the first time a sign-in page is opened, so no other page contacts Google for it.
class _Gis {
  static Future<void>? _ready;
  static ValueChanged<String>? listener;

  static Future<void> ready(String clientId) => _ready ??= gis.loadWebSdk().then((_) {
        gis.id.initialize(gis.IdConfiguration(
          client_id: clientId,
          auto_select: false,
          callback: (gis.CredentialResponse response) {
            final credential = response.credential;
            if (credential != null) listener?.call(credential);
          },
        ));
      });
}

/// The button is drawn by Google; [onCredential] receives the ID token, which only the server can verify.
class GoogleButton extends StatefulWidget {
  const GoogleButton({super.key, required this.clientId, required this.signUp, required this.onCredential});

  final String clientId;
  final bool signUp;
  final ValueChanged<String> onCredential;

  @override
  State<GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<GoogleButton> {
  late final Future<void> _ready;

  void _onCredential(String credential) {
    if (mounted) widget.onCredential(credential);
  }

  @override
  void initState() {
    super.initState();
    _Gis.listener = _onCredential;
    // Google's script gives no error when it is blocked or offline, so stop waiting after a while.
    _ready = _Gis.ready(widget.clientId).timeout(const Duration(seconds: 10));
  }

  @override
  void dispose() {
    if (_Gis.listener == _onCredential) _Gis.listener = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: FutureBuilder<void>(
          future: _ready,
          builder: (context, snap) {
            if (snap.hasError) {
              return const Center(child: Text('Google sign-in could not be loaded. Check your internet connection.'));
            }
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)));
            }
            return LayoutBuilder(builder: (context, c) {
              final width = min(c.maxWidth, 400.0).floorToDouble(); // Google's maximum
              return Center(
                child: SizedBox(
                  width: width,
                  child: HtmlElementView.fromTagName(
                    key: ValueKey(width),
                    tagName: 'div',
                    onElementCreated: (element) => gis.id.renderButton(
                      element,
                      gis.GsiButtonConfiguration(
                        type: gis.ButtonType.standard,
                        theme: gis.ButtonTheme.outline,
                        size: gis.ButtonSize.large,
                        shape: gis.ButtonShape.rectangular,
                        text: widget.signUp ? gis.ButtonText.signup_with : gis.ButtonText.signin_with,
                        width: width,
                      ),
                    ),
                  ),
                ),
              );
            });
          },
        ),
      );
}
