import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_user.dart';
import '../../core/theme/app_colors.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';

/// Building blocks of the one staff dashboard layout. Every role uses the same pieces; only the
/// content (KPIs, actions, panels) differs, see `dashboard_page.dart`.

/// A headline number on the dashboard.
class Kpi {
  const Kpi(this.label, this.value, this.icon, this.color, {this.caption, this.route, this.money = false});

  final String label;
  final num value;
  final IconData icon;
  final Color color;
  final String? caption;
  final String? route;
  final bool money;
}

/// A shortcut to the most common job of a role.
class QuickAction {
  const QuickAction(this.label, this.icon, this.route, {this.hint, this.primary = false});

  final String label;
  final IconData icon;
  final String route;
  final String? hint;
  final bool primary;
}

String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// Greeting, date, role badge and the role's focus line.
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({super.key, required this.user, required this.focus, required this.onRefresh});

  final AuthUser user;
  final String focus;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final name = user.fullName.startsWith('Dr.') ? user.fullName : user.fullName.split(' ').first;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 14, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFFE6F5FF), Color(0xFFF3F9FF), Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${greeting()}, $name',
                style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              _Pill(icon: Icons.verified_user_rounded, text: user.role.label, color: AppColors.primary),
              _Pill(
                  icon: Icons.calendar_today_rounded,
                  text: DateFormat('EEEE, d MMMM yyyy').format(DateTime.now()),
                  color: AppColors.textSecondary),
            ]),
            const SizedBox(height: 10),
            Text(focus, style: const TextStyle(color: AppColors.textSecondary)),
          ]),
        ),
        IconButton(tooltip: 'Refresh', onPressed: onRefresh, icon: const Icon(Icons.refresh_rounded)),
      ]),
    ).entrance();
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        ]),
      );
}

/// Row of KPI tiles; tiles with a route open that screen.
class KpiRow extends StatelessWidget {
  const KpiRow({super.key, required this.kpis});

  final List<Kpi> kpis;

  @override
  Widget build(BuildContext context) => CardGrid(
        minItemWidth: 230,
        maxColumns: 4,
        children: [
          for (final k in kpis)
            StatCard(
              label: k.label,
              value: k.value,
              icon: k.icon,
              color: k.color,
              isMoney: k.money,
              caption: k.caption,
              onTap: k.route == null ? null : () => context.go(k.route!),
            ),
        ],
      );
}

/// "Quick actions" strip: the role's most common jobs, one click away.
class QuickActionsStrip extends StatelessWidget {
  const QuickActionsStrip({super.key, required this.actions});

  final List<QuickAction> actions;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Quick actions', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
      const SizedBox(height: 10),
      LayoutBuilder(builder: (context, c) {
        // Two per row on phones, otherwise tiles of about 200 px.
        final cols = c.maxWidth < 520 ? 2 : ((c.maxWidth + 12) / 212).floor().clamp(2, actions.length);
        final w = (c.maxWidth - 12 * (cols - 1)) / cols;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final (i, a) in actions.indexed) SizedBox(width: w, child: _ActionTile(a).entrance(index: i)),
        ]);
      }),
    ]);
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile(this.a);

  final QuickAction a;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: a.hint ?? '',
        child: HoverLift(
          radius: 14,
          lift: 3,
          color: AppColors.primary,
          onTap: () => context.go(a.route),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: a.primary ? AppColors.primary : null,
              gradient: a.primary ? const LinearGradient(colors: [AppColors.primary, AppColors.primaryDark]) : null,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: a.primary ? Colors.transparent : AppColors.border),
            ),
            child: Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: a.primary ? Colors.white.withValues(alpha: 0.18) : AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(a.icon, size: 20, color: a.primary ? Colors.white : AppColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(a.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: a.primary ? Colors.white : AppColors.textPrimary)),
              ),
            ]),
          ),
        ),
      );
}

/// Main column with a right rail on wide screens; rail panels move under the main column on narrower screens.
class DashboardLayout extends StatelessWidget {
  const DashboardLayout({super.key, required this.main, required this.rail});

  final List<Widget> main;
  final List<Widget> rail;

  static List<Widget> _spaced(List<Widget> items) => [
        for (final (i, w) in items.indexed) ...[if (i > 0) const SizedBox(height: 16), w.entrance(index: i + 2)],
      ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 1100) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced([...main, ...rail]));
        }
        final railWidth = c.maxWidth >= 1600 ? 400.0 : 340.0;
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(main))),
          const SizedBox(width: 16),
          SizedBox(width: railWidth, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(rail))),
        ]);
      });
}

/// Two panels side by side when there is room.
class PanelPair extends StatelessWidget {
  const PanelPair(this.a, this.b, {super.key});

  final Widget a;
  final Widget b;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 760) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 16), b]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: a),
          const SizedBox(width: 16),
          Expanded(child: b),
        ]);
      });
}

/// Card with an icon header, optional count badge and "View all" link.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.title, required this.icon, required this.child, this.color = AppColors.primary,
      this.count, this.route, this.routeLabel = 'View all'});

  final String title;
  final IconData icon;
  final Color color;
  final int? count;
  final String? route;
  final String routeLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (count != null && count! > 0)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
                  child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                ),
              if (route != null)
                TextButton(onPressed: () => context.go(route!), child: Text(routeLabel)),
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}

/// A [Panel] that loads its own data, shows a skeleton while loading and an error with retry.
/// [builder] receives a `reload` callback for actions that change the data.
class LoadPanel<T> extends StatefulWidget {
  const LoadPanel({super.key, required this.title, required this.icon, required this.load, required this.builder,
      this.color = AppColors.primary, this.route, this.routeLabel = 'View all', this.count, this.reloadKey});

  final String title;
  final IconData icon;
  final Color color;
  final String? route;
  final String routeLabel;
  final Future<T> Function(Services s) load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) builder;
  final int Function(T data)? count;

  /// Changing this value reloads the panel (used by the dashboard's refresh button).
  final Object? reloadKey;

  @override
  State<LoadPanel<T>> createState() => _LoadPanelState<T>();
}

class _LoadPanelState<T> extends State<LoadPanel<T>> {
  late Future<T> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.load(context.read<Services>());
  }

  @override
  void didUpdateWidget(covariant LoadPanel<T> old) {
    super.didUpdateWidget(old);
    if (old.reloadKey != widget.reloadKey) _reload();
  }

  void _reload() {
    if (!mounted) return;
    setState(() { _future = widget.load(context.read<Services>()); });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snap) {
          final done = snap.connectionState == ConnectionState.done;
          return Panel(
            title: widget.title,
            icon: widget.icon,
            color: widget.color,
            route: widget.route,
            routeLabel: widget.routeLabel,
            count: done && snap.hasData && widget.count != null ? widget.count!(snap.data as T) : null,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: !done
                  ? const SkeletonList(rows: 3, padding: EdgeInsets.zero)
                  : snap.hasError
                      ? ErrorState(error: snap.error!, onRetry: _reload)
                      : KeyedSubtree(key: const ValueKey('data'), child: widget.builder(context, snap.data as T, _reload)),
            ),
          );
        },
      );
}

/// Consistent list row used inside dashboard panels. On narrow panels the trailing widgets move under the text.
class DashTile extends StatelessWidget {
  const DashTile({super.key, required this.title, this.subtitle, this.leading, this.trailing = const [], this.onTap,
      this.highlight});

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> trailing;
  final VoidCallback? onTap;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
      if (subtitle != null)
        Text(subtitle!,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
    ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: highlight?.withValues(alpha: 0.06) ?? AppColors.background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: LayoutBuilder(builder: (context, c) {
              // Chips and buttons move under the text on narrow cards; plain icons (chevrons) stay inline.
              final narrow = c.maxWidth < 380 && trailing.any((t) => t is! Icon);
              final row = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(child: text),
                if (!narrow)
                  for (final t in trailing) Padding(padding: const EdgeInsets.only(left: 8), child: t),
              ]);
              if (!narrow) return row;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                row,
                const SizedBox(height: 8),
                Padding(
                  padding: EdgeInsets.only(left: leading != null ? 52 : 0),
                  child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: trailing),
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

/// Small coloured square with an icon (or short text) used as a list leading.
class TileBadge extends StatelessWidget {
  const TileBadge({super.key, this.icon, this.text, this.color = AppColors.primary});

  final IconData? icon;
  final String? text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
        child: icon != null
            ? Icon(icon, size: 20, color: color)
            : FittedBox(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(text ?? '', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
                ),
              ),
      );
}
