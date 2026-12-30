import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/common.dart';

/// Split layout shared by the sign-in and registration pages: brand panel on wide screens, form on the right.
class AuthSplitLayout extends StatelessWidget {
  const AuthSplitLayout({super.key, required this.child, this.maxFormWidth = 420, this.panel = const AuthBrandPanel()});

  final Widget child;
  final double maxFormWidth;
  final Widget panel;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final wide = w >= 950;
    return Scaffold(
      body: Row(children: [
        if (wide) Expanded(flex: w >= 1800 ? 6 : 5, child: panel),
        Expanded(
          flex: 4,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: w < 400 ? 18 : 28, vertical: 28),
              child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxFormWidth), child: child),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class AuthBanner extends StatelessWidget {
  const AuthBanner({super.key, required this.text, required this.color, required this.icon});

  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600))),
        ]),
      ).animate().shakeX(hz: 3, amount: reduceMotion(context) ? 0 : 3, duration: 400.ms);
}

/// Photo + animated brand gradient panel shown beside the sign-in and registration forms on wide screens.
class AuthBrandPanel extends StatelessWidget {
  const AuthBrandPanel({super.key, this.headline = 'Care, coordinated.', this.body = _defaultBody, this.points = _defaultPoints});

  static const _defaultBody =
      'Patients, appointments, records, laboratory, pharmacy and billing in one secure workspace for every member of your hospital team.';
  static const _defaultPoints = [
    (Icons.lock_rounded, 'Role-based access for staff and patients'),
    (Icons.enhanced_encryption_rounded, 'Medical data encrypted at rest (AES-256)'),
    (Icons.history_rounded, 'Full audit trail of every change'),
  ];

  final String headline;
  final String body;
  final List<(IconData, String)> points;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.primary,
      child: Stack(fit: StackFit.expand, children: [
        if (reduceMotion(context))
          const FadeImage('hero_banner.jpg')
        else
          const FadeImage('hero_banner.jpg')
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scale(begin: const Offset(1, 1), end: const Offset(1.06, 1.06), duration: 14.seconds),
        const AnimatedBrandGradient(),
        Positioned(top: -80, right: -60, child: _circle(260, 0.08)),
        Padding(
          padding: const EdgeInsets.all(56),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            const Row(children: [
              BrandMark(size: 42),
              SizedBox(width: 12),
              Text(AppConfig.appName, style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 40),
            Text(headline,
                style: const TextStyle(color: Colors.white, fontSize: 46, fontWeight: FontWeight.w600, height: 1.15)),
            const SizedBox(height: 16),
            Text(body, style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.5)),
            const SizedBox(height: 36),
            for (final (i, t) in points.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
                    child: Icon(t.$1, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Flexible(child: Text(t.$2, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500))),
                ]),
              ).animate().fadeIn(delay: (200 + 120 * i).ms, duration: 400.ms).slideX(begin: -0.1, end: 0),
          ]),
        ),
      ]),
    );
  }

  Widget _circle(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
      );
}
