import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/auth/auth_state.dart';
import '../core/auth/role.dart';
import '../core/router/navigation.dart';
import '../core/theme/app_colors.dart';
import 'assistant.dart';
import 'global_search.dart';
import 'mobile_shell.dart';
import 'notification_bell.dart';

export 'page_body.dart';

/// Signed-in staff area. The bottom bar holds the four pages a role uses most; the rest is under "More".
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.uri, required this.child});

  final Uri uri;
  final Widget child;

  static const _tabs = <Role, List<String>>{
    Role.admin: ['/app/dashboard', '/app/patients', '/app/appointments', '/app/billing'],
    Role.doctor: ['/app/dashboard', '/app/appointments', '/app/patients', '/app/lab'],
    Role.nurse: ['/app/dashboard', '/app/patients', '/app/admissions', '/app/lab'],
    Role.receptionist: ['/app/dashboard', '/app/appointments', '/app/patients', '/app/payments'],
    Role.labStaff: ['/app/dashboard', '/app/lab', '/app/patients', '/app/reports'],
    Role.pharmacist: ['/app/dashboard', '/app/pharmacy', '/app/patients', '/app/reports'],
    Role.accountant: ['/app/dashboard', '/app/billing', '/app/payments', '/app/reports'],
  };

  static const _short = {
    '/app/dashboard': 'Home',
    '/app/appointments': 'Visits',
    '/app/lab': 'Lab',
  };

  static List<String> tabsFor(Role role) => _tabs[role] ?? const ['/app/dashboard'];

  @override
  Widget build(BuildContext context) {
    // While signing out the user is already null but the router has not redirected yet: never build
    // the role-specific page without a user.
    final user = context.watch<AuthState>().user;
    if (user == null || !user.role.isStaff) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final items = {
      for (final i in itemsFor(user.role))
        i.path: ShellLink(i.path, i.label, i.icon, shortLabel: _short[i.path], section: i.section),
    };
    final tabs = tabsFor(user.role);
    return MobileShell(
      uri: uri,
      title: titleFor(uri.path),
      roleLabel: user.role.label,
      tabs: [for (final t in tabs) items[t]!],
      more: [for (final e in items.entries) if (!tabs.contains(e.key)) e.value],
      actions: [
        IconButton(
            tooltip: 'Search', onPressed: () => showGlobalSearch(context), icon: const Icon(Icons.search_rounded)),
        IconButton(
          tooltip: 'AI assistant',
          onPressed: () => showStaffAssistant(context),
          icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary),
        ),
        const NotificationBell(),
      ],
      child: child,
    );
  }
}
