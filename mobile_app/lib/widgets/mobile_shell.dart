import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/auth/auth_state.dart';
import '../core/router/back_history.dart';
import '../core/theme/app_colors.dart';
import 'common.dart';

class ShellLink {
  const ShellLink(this.path, this.label, this.icon, {this.shortLabel, this.section = ''});

  final String path;
  final String label;

  /// Shorter name for the bottom bar.
  final String? shortLabel;
  final IconData icon;
  final String section;
}

/// Frame of the signed-in app: title bar, bottom navigation with a "More" menu, and back-button handling.
/// Tablets get a navigation rail instead of the bottom bar.
class MobileShell extends StatefulWidget {
  const MobileShell({super.key, required this.uri, required this.title, required this.tabs, required this.more,
      required this.roleLabel, required this.child, this.actions = const []});

  final Uri uri;
  final String title;

  /// The first tab is the home page.
  final List<ShellLink> tabs;

  /// Everything else, shown in the "More" menu under section headings.
  final List<ShellLink> more;
  final String roleLabel;
  final List<Widget> actions;
  final Widget child;

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  late final BackHistory _history = BackHistory(home: widget.tabs.first.path, tabs: {for (final t in widget.tabs) t.path});

  @override
  void initState() {
    super.initState();
    _history.visit(widget.uri);
  }

  @override
  void didUpdateWidget(MobileShell old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri) _history.visit(widget.uri);
  }

  bool _isAt(String path) => widget.uri.path == path || widget.uri.path.startsWith('$path/');

  bool get _onTab => widget.tabs.any((t) => t.path == widget.uri.path);

  /// The tab of the current page; "More" for pages that have no tab.
  int get _index {
    final i = widget.tabs.indexWhere((t) => t.path == widget.uri.path);
    if (i >= 0) return i;
    final parent = widget.tabs.indexWhere((t) => t.path != widget.tabs.first.path && _isAt(t.path));
    return parent >= 0 ? parent : widget.tabs.length;
  }

  void _select(int i) => i < widget.tabs.length ? LeaveGuard.go(context, widget.tabs[i].path) : _showMenu();

  void _back() => LeaveGuard.go(context, _history.previous);

  Future<void> _showMenu() async {
    final path = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _MoreMenu(links: widget.more, roleLabel: widget.roleLabel, isAt: _isAt),
    );
    if (!mounted || path == null) return;
    if (path == _MoreMenu.signOut) {
      if (await (LeaveGuard.ask?.call() ?? Future.value(true)) && mounted) await context.read<AuthState>().logout();
    } else {
      await LeaveGuard.go(context, path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final rail = size.width >= 720 && size.height >= 600;
    return PopScope(
      canPop: _history.atHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: _onTab ? 16 : 0,
          leading: _onTab
              ? null
              : IconButton(tooltip: 'Back', onPressed: _back, icon: const Icon(Icons.arrow_back_rounded)),
          title: Row(children: [
            if (_onTab) ...[const BrandMark(size: 32), const SizedBox(width: 12)],
            Expanded(
              child: Text(widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: AppColors.textPrimary)),
            ),
          ]),
          actions: [...widget.actions, const SizedBox(width: 8)],
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
        body: PageTitleShown(
          child: SafeArea(
            top: false,
            bottom: false,
            child: rail
                ? Row(children: [
                    NavigationRail(
                      selectedIndex: _index,
                      onDestinationSelected: _select,
                      labelType: NavigationRailLabelType.all,
                      backgroundColor: AppColors.surface,
                      indicatorColor: AppColors.primaryLight,
                      destinations: [
                        for (final t in widget.tabs)
                          NavigationRailDestination(icon: Icon(t.icon), label: Text(t.shortLabel ?? t.label)),
                        const NavigationRailDestination(icon: Icon(Icons.menu_rounded), label: Text('More')),
                      ],
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: widget.child),
                  ])
                : widget.child,
          ),
        ),
        bottomNavigationBar: rail
            ? null
            : DecoratedBox(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
                child: NavigationBar(
                  height: 68,
                  backgroundColor: AppColors.surface,
                  indicatorColor: AppColors.primaryLight,
                  selectedIndex: _index,
                  onDestinationSelected: _select,
                  destinations: [
                    for (final t in widget.tabs)
                      NavigationDestination(
                          icon: Icon(t.icon, color: AppColors.textSecondary),
                          selectedIcon: Icon(t.icon, color: AppColors.primary),
                          label: t.shortLabel ?? t.label),
                    const NavigationDestination(
                        icon: Icon(Icons.menu_rounded, color: AppColors.textSecondary),
                        selectedIcon: Icon(Icons.menu_rounded, color: AppColors.primary),
                        label: 'More'),
                  ],
                ),
              ),
      ),
    );
  }
}

class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.links, required this.roleLabel, required this.isAt});

  static const signOut = '#sign-out';

  final List<ShellLink> links;
  final String roleLabel;
  final bool Function(String path) isAt;

  @override
  Widget build(BuildContext context) {
    final user = context.read<AuthState>().user;
    final sections = <String, List<ShellLink>>{};
    for (final l in links) {
      sections.putIfAbsent(l.section, () => []).add(l);
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Avatar(user?.fullName ?? '?', size: 44, color: Colors.white24),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user?.fullName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                Text('$roleLabel · ${user?.username ?? ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ]),
            ),
          ]),
        ),
        for (final s in sections.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
            child: Text(s.key.toUpperCase(),
                style: const TextStyle(
                    color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1)),
          ),
          CardGrid(minItemWidth: 140, maxColumns: 4, spacing: 10, children: [
            for (final l in s.value)
              Material(
                color: isAt(l.path) ? AppColors.primaryLight : AppColors.background,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.pop(context, l.path),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    child: Row(children: [
                      Icon(l.icon, color: AppColors.primary, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(l.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(context, signOut),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign out'),
        ),
      ]),
    );
  }
}
