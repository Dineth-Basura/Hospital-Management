import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/auth/auth_state.dart';
import 'core/config.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

class HmsApp extends StatefulWidget {
  const HmsApp({super.key});

  @override
  State<HmsApp> createState() => _HmsAppState();
}

class _HmsAppState extends State<HmsApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthState>();
    _router = buildRouter(auth);
    HardwareKeyboard.instance.addHandler(_onKey);
    auth.restore();
  }

  // Any key activity resets the inactivity timer (never consumes the event).
  bool _onKey(KeyEvent event) {
    context.read<AuthState>().touch();
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthState>();
    // Any pointer activity resets the inactivity timer.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => auth.touch(),
      onPointerSignal: (_) => auth.touch(),
      child: MaterialApp.router(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        routerConfig: _router,
      ),
    );
  }
}
