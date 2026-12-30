import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/auth/auth_state.dart';
import 'core/config.dart';
import 'core/router/app_router.dart';
import 'core/server_settings.dart';
import 'core/theme/app_theme.dart';
import 'widgets/pdf_viewer.dart';

class HmsApp extends StatefulWidget {
  const HmsApp({super.key});

  @override
  State<HmsApp> createState() => _HmsAppState();
}

class _HmsAppState extends State<HmsApp> {
  late final AuthState _auth;
  late final GoRouter _router;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthState>();
    _router = buildRouter(_auth, rootNavigatorKey);
    _auth.addListener(_onAuth);
    _lifecycle = AppLifecycleListener(onHide: _auth.paused, onShow: _auth.resumed);
    _start(context.read<ServerSettings>());
  }

  Future<void> _start(ServerSettings server) async {
    await server.load();
    await _auth.restore();
  }

  /// Signed out (also automatically): close dialogs, menus and documents that still show patient data.
  void _onAuth() {
    if (_auth.status == AuthStatus.unauthenticated) {
      rootNavigatorKey.currentState?.popUntil((route) => route.settings is Page);
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuth);
    _lifecycle.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        // Any touch resets the inactivity timer.
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _auth.touch(),
        child: MaterialApp.router(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          routerConfig: _router,
          // Dark status bar icons, unless a page asks for white ones.
          builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.dark, child: child!),
        ),
      );
}
