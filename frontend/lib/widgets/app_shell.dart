import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/auth/auth_state.dart';
import '../core/config.dart';
import '../core/router/navigation.dart';
import '../core/theme/app_colors.dart';
import 'assistant.dart';
import 'common.dart';
import 'global_search.dart';
import 'notification_bell.dart';

/// Authenticated layout: collapsible sidebar on desktop, drawer on mobile, and a top bar.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    // While signing out the user is already null but the router has not redirected yet: never build
    // the role-specific page without a user.
    final current = context.watch<AuthState>().user;
    if (current == null || !current.role.isStaff) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return CallbackShortcuts(
      // Ctrl+K / Cmd+K opens the global search from anywhere in the staff area.
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => showGlobalSearch(context),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => showGlobalSearch(context),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          drawer: wide ? null : Drawer(width: 280, child: _Sidebar(location: location, inDrawer: true)),
          body: Row(
            children: [
              if (wide) SizedBox(width: 264, child: _Sidebar(location: location)),
              Expanded(
                child: Column(
                  children: [
                    _TopBar(showMenu: !wide, location: location),
                    Expanded(
                      child: Container(color: AppColors.background, child: child),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.location, this.inDrawer = false});

  final String location;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user;
    if (user == null) return const SizedBox.shrink();
    final items = itemsFor(user.role);
    final sections = <String, List<NavItem>>{};
    for (final i in items) {
      sections.putIfAbsent(i.section, () => []).add(i);
    }
    String? active;
    for (final i in items) {
      if (location == i.path || location.startsWith('${i.path}/')) {
        if (active == null || i.path.length > active.length) active = i.path;
      }
    }
    var index = 0;
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.sidebarGradient),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              child: Row(
                children: [
                  const BrandMark(size: 40),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppConfig.appName,
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 17),
                        ),
                        Text('Hospital Management', style: TextStyle(color: Colors.white60, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final s in sections.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
                      child: Text(
                        s.key.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    for (final item in s.value)
                      _NavTile(
                        item: item,
                        selected: item.path == active,
                        onTap: () {
                          if (inDrawer) Navigator.of(context).pop();
                          context.go(item.path);
                        },
                      ).animate().fadeIn(delay: (25 * index++).ms, duration: 250.ms).slideX(begin: -0.08, end: 0),
                  ],
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Avatar(user.fullName, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                        Text(user.role.label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatefulWidget {
  const _NavTile({required this.item, required this.selected, required this.onTap});

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    return MouseRegion(
      onEnter: (_) => setState(() {
        _hover = true;
      }),
      onExit: (_) => setState(() {
        _hover = false;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: sel
              ? Colors.white.withValues(alpha: 0.14)
              : (_hover ? Colors.white.withValues(alpha: 0.06) : Colors.transparent),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          children: [
            // Animated selection indicator.
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  width: 4,
                  height: sel ? 24 : 0,
                  decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                dense: true,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: AnimatedScale(
                    scale: sel ? 1.08 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(widget.item.icon, size: 19, color: sel ? Colors.white : Colors.white70),
                  ),
                ),
                title: Text(
                  widget.item.label,
                  style: TextStyle(
                    color: sel ? Colors.white : Colors.white70,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                onTap: widget.onTap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.showMenu, required this.location});

  final bool showMenu;
  final String location;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user;
    final width = MediaQuery.sizeOf(context).width;
    final title = titleFor(location);
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (showMenu)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Menu',
                onPressed: () => Scaffold.of(ctx).openDrawer(),
                icon: const Icon(Icons.menu_rounded),
              ),
            ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (width >= 600)
                  Text(
                    '${sectionFor(location)}  /  $title',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                ),
              ],
            ),
          ),
          if (width >= 900)
            _SearchPill(onTap: () => showGlobalSearch(context))
          else
            IconButton(
              tooltip: 'Search (Ctrl+K)',
              onPressed: () => showGlobalSearch(context),
              icon: const Icon(Icons.search_rounded),
            ),
          IconButton(
            tooltip: 'AI assistant',
            onPressed: () => showStaffAssistant(context),
            icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary),
          ),
          const NotificationBell(),
          if (width >= 1100) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(20)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_user_rounded, size: 16, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text(
                    user?.role.label ?? '',
                    style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(width: 6),
          PopupMenuButton<String>(
            tooltip: 'Account',
            offset: const Offset(0, 48),
            onSelected: (v) {
              if (v == 'account') context.go('/app/account');
              if (v == 'logout') context.read<AuthState>().logout();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.fullName ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                    Text(
                      '${user?.role.label ?? ''} · ${user?.username ?? ''}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'account',
                child: ListTile(leading: Icon(Icons.person_rounded), title: Text('My account')),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: ListTile(leading: Icon(Icons.logout_rounded), title: Text('Sign out')),
              ),
            ],
            child: Avatar(user?.fullName ?? '?'),
          ),
        ],
      ),
    );
  }
}

/// Search box look-alike in the top bar; opens the global search.
class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Material(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 300,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, size: 20, color: AppColors.textMuted),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Search patients or pages',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Text('Ctrl K', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Standard scrollable page body. Uses the full width up to [maxWidth] with padding that grows with the screen.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 1800});

  final List<Widget> children;
  final double maxWidth;

  static double paddingFor(double width) => width < 600 ? 14.0 : (width < 1200 ? 22.0 : 32.0);

  @override
  Widget build(BuildContext context) {
    final pad = paddingFor(MediaQuery.sizeOf(context).width);
    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );
  }
}
