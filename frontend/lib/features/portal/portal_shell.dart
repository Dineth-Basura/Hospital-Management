import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import 'portal_pages.dart' show PortalNoticeCard;

class PortalLink {
  const PortalLink(this.path, this.label, this.icon, {this.inBar = true});

  /// Links that are also in the account menu stay out of the top bar.
  final bool inBar;

  final String path;
  final String label;
  final IconData icon;
}

const portalLinks = [
  PortalLink('/portal', 'Overview', Icons.space_dashboard_rounded),
  PortalLink('/portal/appointments', 'Appointments', Icons.event_available_rounded),
  PortalLink('/portal/prescriptions', 'Prescriptions', Icons.medication_rounded),
  PortalLink('/portal/lab-results', 'Lab tests', Icons.biotech_rounded),
  PortalLink('/portal/documents', 'Documents', Icons.folder_rounded),
  PortalLink('/portal/payments', 'Payments', Icons.payments_rounded),
  PortalLink('/portal/profile', 'My profile', Icons.person_rounded, inBar: false),
];

/// Patient-portal layout: a light top navigation bar (drawer on narrow screens) in the public site style.
class PortalShell extends StatelessWidget {
  const PortalShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user;
    // Signing out or a staff account: the router is about to redirect, never build patient pages.
    if (user == null || user.role.isStaff) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final wide = MediaQuery.sizeOf(context).width >= 1100 * MediaQuery.textScalerOf(context).scale(1);
    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: wide ? null : Drawer(width: 290, child: _DrawerNav(location: location)),
      body: Column(children: [
        _TopNav(location: location, wide: wide),
        Expanded(child: child),
      ]),
    );
  }
}

class _TopNav extends StatelessWidget {
  const _TopNav({required this.location, required this.wide});

  final String location;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user!;
    final w = MediaQuery.sizeOf(context).width;
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: EdgeInsets.symmetric(horizontal: w < 600 ? 8 : 24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(bottom: BorderSide(color: AppColors.border)),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.05), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Row(children: [
        if (!wide)
          Builder(
            builder: (ctx) => IconButton(
              tooltip: 'Menu',
              onPressed: () => Scaffold.of(ctx).openDrawer(),
              icon: const Icon(Icons.menu_rounded),
            ),
          ),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.go('/portal'),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const BrandMark(size: 38),
              if (w >= 400) ...[
                const SizedBox(width: 10),
                const Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(AppConfig.appName, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  Text('Patient portal', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ]),
              ],
            ]),
          ),
        ),
        const SizedBox(width: 16),
        if (wide)
          Expanded(
            child: Row(children: [
              for (final l in portalLinks.where((l) => l.inBar)) _NavLink(link: l, selected: _isActive(l.path, location)),
            ]),
          )
        else
          const Spacer(),
        const _PortalBell(),
        PopupMenuButton<String>(
          tooltip: 'Account',
          offset: const Offset(0, 52),
          onSelected: (v) {
            if (v == 'profile') context.go('/portal/profile');
            if (v == 'logout') context.read<AuthState>().logout();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'profile', child: ListTile(leading: Icon(Icons.person_rounded), title: Text('My profile'))),
            PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout_rounded), title: Text('Sign out'))),
          ],
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (w >= 700)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(user.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            Avatar(user.fullName, size: 38),
          ]),
        ),
      ]),
    );
  }
}

bool _isActive(String path, String location) =>
    (path == '/portal/payments' && location.startsWith('/portal/invoices')) ||
    (path == '/portal' ? location == '/portal' : (location == path || location.startsWith('$path/')));

/// News for the patient: accepted or rejected bookings, payment decisions and lab reports.
class _PortalBell extends StatefulWidget {
  const _PortalBell();

  @override
  State<_PortalBell> createState() => _PortalBellState();
}

class _PortalBellState extends State<_PortalBell> {
  List<Map<String, dynamic>> _items = [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await context.read<Services>().portal.notifications();
      if (mounted) setState(() { _items = list; });
    } catch (_) {/* the bell stays quiet if news cannot be loaded */}
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'News',
        offset: const Offset(0, 48),
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 360),
        onOpened: _load,
        onSelected: (route) => context.go(route),
        itemBuilder: (_) => [
          const PopupMenuItem<String>(
            enabled: false,
            child: Text('News', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          ),
          if (_items.isEmpty) const PopupMenuItem<String>(enabled: false, child: Text('Nothing new')),
          for (final n in _items)
            PopupMenuItem<String>(
              value: '${n['route']}',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Icon(PortalNoticeCard.look(n['severity'] as String?).$1,
                      color: PortalNoticeCard.look(n['severity'] as String?).$2),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${n['message']}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Badge(
            isLabelVisible: _items.isNotEmpty,
            backgroundColor: AppColors.warning,
            label: Text('${_items.length}'),
            child: const Icon(Icons.notifications_none_rounded),
          ),
        ),
      );
}

class _NavLink extends StatefulWidget {
  const _NavLink({required this.link, required this.selected});

  final PortalLink link;
  final bool selected;

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    final color = sel ? AppColors.primary : (_hover ? AppColors.primaryDark : AppColors.textSecondary);
    return MouseRegion(
      onEnter: (_) => setState(() { _hover = true; }),
      onExit: (_) => setState(() { _hover = false; }),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => context.go(widget.link.path),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(height: 4),
            Text(widget.link.label, style: TextStyle(color: color, fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
            const SizedBox(height: 6),
            // Animated underline for the current page.
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              height: 3,
              width: sel ? 28 : (_hover ? 14 : 0),
              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(3)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _DrawerNav extends StatelessWidget {
  const _DrawerNav({required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user;
    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Avatar(user?.fullName ?? '?', color: Colors.white24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user?.fullName ?? '',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                const Text('Patient portal', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final (i, l) in portalLinks.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: ListTile(
                  selected: _isActive(l.path, location),
                  selectedTileColor: AppColors.primaryLight,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: Icon(l.icon),
                  title: Text(l.label),
                  onTap: () {
                    Navigator.of(context).pop();
                    context.go(l.path);
                  },
                ),
              ).entrance(index: i),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: OutlinedButton.icon(
            onPressed: () => context.read<AuthState>().logout(),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out'),
          ),
        ),
      ]),
    );
  }
}
