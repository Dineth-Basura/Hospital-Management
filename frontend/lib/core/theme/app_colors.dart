import 'package:flutter/material.dart';

/// Single source of truth for the application's colour palette.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF009DFF);
  static const Color primaryDark = Color(0xFF0070C9);
  static const Color primaryLight = Color(0xFFE6F5FF);
  static const Color accent = Color(0xFF5DB2FF);
  static const Color accentLight = Color(0xFFE3F1FF);

  static const Color background = Color(0xFFF5F9FF);
  static const Color surface = Colors.white;
  static const Color border = Color(0xFFE4ECF5);

  static const Color textPrimary = Color(0xFF1F1F1F);
  static const Color textSecondary = Color(0xFF5C6573);
  static const Color textMuted = Color(0xFF919191);

  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFDC2626);
  static const Color info = Color(0xFF4F46E5);
  static const Color purple = Color(0xFF7C3AED);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [primaryDark, primary, accent],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sidebarGradient = LinearGradient(
    colors: [Color(0xFF1C2733), Color(0xFF1F1F1F)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  /// Dark tone of the public site footer and sidebar.
  static const Color ink = Color(0xFF1F1F1F);

  /// Soft blue used for the information strips on the public site.
  static const Color sky = Color(0xFF7CC4FF);

  /// Chart / category colours (in palette order).
  static const List<Color> series = [primary, Color(0xFF14B8A6), info, warning, purple, success, danger];
}
