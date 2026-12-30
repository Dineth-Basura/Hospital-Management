import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/server_settings.dart';
import '../../core/theme/app_colors.dart';

/// Shown while the last session is restored, and when the server cannot be reached.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final offline = auth.status == AuthStatus.offline;
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Container(
        decoration: const BoxDecoration(gradient: AppColors.brandGradient),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(32),
        child: offline
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.cloud_off_rounded, size: 60, color: Colors.white),
                const SizedBox(height: 18),
                const Text('Cannot reach the hospital server',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text('Check that this phone is connected to the right network.\n${context.watch<ServerSettings>().address}',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.5)),
                const SizedBox(height: 26),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryDark),
                  onPressed: auth.restore,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () => context.go('/server'),
                  icon: const Icon(Icons.dns_rounded),
                  label: const Text('Change server address'),
                ),
              ])
            : Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.local_hospital_rounded, size: 64, color: Colors.white)
                    .animate(onPlay: (c) => c.repeat(reverse: true))
                    .scale(begin: const Offset(0.9, 0.9), end: const Offset(1.05, 1.05), duration: 700.ms),
                const SizedBox(height: 18),
                const Text('Connecting to the hospital...', style: TextStyle(color: Colors.white)),
              ]),
        ),
      ),
    );
  }
}
