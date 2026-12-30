import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/formatters.dart';
import 'motion.dart';
import 'page_body.dart';
import 'feedback.dart';

export 'motion.dart';

/// Marks pages whose title is already in the app bar.
class PageTitleShown extends InheritedWidget {
  const PageTitleShown({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PageTitleShown>() != null;

  @override
  bool updateShouldNotify(PageTitleShown old) => false;
}

/// Consistent entrance animation used across the app (fade + slight rise, staggered by [index]).
/// Skipped when the platform requests reduced motion.
extension Entrance on Widget {
  Widget entrance({int index = 0}) => EntranceMotion(index: index, child: this);
}

class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const []});

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final showTitle = !PageTitleShown.of(context);
    if (!showTitle && subtitle == null && actions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: showTitle ? 20 : 16),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 12,
        spacing: 12,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (showTitle) Text(title, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3)),
            if (subtitle != null) ...[
              if (showTitle) const SizedBox(height: 4),
              Text(subtitle!, style: t.bodyMedium?.copyWith(color: AppColors.textSecondary)),
            ],
          ]),
          Wrap(spacing: 10, runSpacing: 10, children: actions),
        ],
      ),
    ).entrance();
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.child, this.padding = const EdgeInsets.all(20)});

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (title != null) ...[
            Row(children: [
              Expanded(
                child: Text(title!,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
              ?trailing,
            ]),
            const SizedBox(height: 16),
          ],
          child,
        ]),
      ),
    );
  }
}

/// KPI tile with animated count-up and hover lift.
class StatCard extends StatefulWidget {
  const StatCard({super.key, required this.label, required this.value, required this.icon, this.color = AppColors.primary,
      this.isMoney = false, this.caption, this.onTap});

  final String label;
  final num value;
  final IconData icon;
  final Color color;
  final bool isMoney;
  final String? caption;
  final VoidCallback? onTap;

  @override
  State<StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<StatCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MouseRegion(
      onEnter: (_) => setState(() { _hover = true; }),
      onExit: (_) => setState(() { _hover = false; }),
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover && !reduceMotion(context) ? -4 : 0, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _hover ? widget.color.withValues(alpha: 0.4) : AppColors.border),
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: _hover ? 0.14 : 0.04),
              blurRadius: _hover ? 24 : 10,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(widget.icon, color: widget.color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall?.copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: widget.value.toDouble()),
                    duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => Text(
                      widget.isMoney ? Fmt.money(v) : v.round().toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (widget.caption != null)
                    Text(widget.caption!, style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final String status;

  static Color colorFor(String s) {
    switch (s) {
      case 'COMPLETED':
      case 'PAID':
      case 'DISPENSED':
      case 'APPROVED':
      case 'PRESENT':
      case 'DISCHARGED':
      case 'ACTIVE':
      case 'NORMAL':
      case 'NEW':
      case 'REVIEWED':
      case 'SUCCESS':
        return AppColors.success;
      case 'CHECKED_IN':
      case 'SAMPLE_COLLECTED':
      case 'PARTIALLY_PAID':
      case 'PARTIALLY_DISPENSED':
      case 'ADMITTED':
      case 'LATE':
      case 'HALF_DAY':
      case 'PENDING_DOCTOR_APPROVAL':
      case 'PENDING_VERIFICATION':
      case 'REFUNDED':
        return AppColors.info;
      case 'SCHEDULED':
        return AppColors.primary;
      case 'REQUESTED':
      case 'PENDING':
      case 'UNPAID':
      case 'ON_LEAVE':
      case 'URGENT':
      case 'PENDING_APPROVAL':
      case 'EXPIRING':
      case 'LOW_STOCK':
      case 'RESCHEDULE':
      case 'TO_REVIEW':
      case 'PENDING_PAYMENT':
      case 'REFUND_DUE':
        return AppColors.warning;
      case 'CANCELLED':
      case 'NO_SHOW':
      case 'REJECTED':
      case 'ABSENT':
      case 'DISABLED':
      case 'LOCKED':
      case 'EXPIRED':
      case 'ABNORMAL':
      case 'OVERDUE':
      case 'FAILED':
      case 'CANCELED':
        return AppColors.danger;
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = colorFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(Fmt.enumLabel(status), style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3)),
            if (message != null) ...[const SizedBox(height: 14), Text(message!)],
          ]),
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message, this.icon = Icons.inbox_outlined, this.action});

  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
              child: Icon(icon, size: 34, color: AppColors.primary),
            ),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
            if (action != null) ...[const SizedBox(height: 14), action!],
          ]),
        ).animate().fadeIn(duration: 300.ms).scale(begin: const Offset(0.96, 0.96)),
      );
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline_rounded, size: 44, color: AppColors.danger),
            const SizedBox(height: 12),
            Text(errorText(error),
                textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
            ],
          ]),
        ),
      );
}

/// Generic async loader with loading / error / data states.
/// Shows loading, error and data states of a request.
///
/// Pass [load] (preferred) to fetch once and keep the result when the parent rebuilds; "Retry" fetches again.
/// [future] is for callers that already cache their future in a State.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, this.future, this.load, required this.builder, this.onRetry, this.loading})
      : assert(future != null || load != null);

  final Future<T>? future;
  final Future<T> Function()? load;
  final Widget Function(BuildContext, T) builder;
  final VoidCallback? onRetry;

  /// Placeholder while loading; defaults to a skeleton list.
  final Widget? loading;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> with PullToRefresh {
  Future<T>? _loaded;

  @override
  void reload() {
    if (widget.load != null) _retry();
  }

  @override
  void initState() {
    super.initState();
    if (widget.load != null) _loaded = widget.load!();
  }

  void _retry() {
    if (widget.load != null) {
      setState(() { _loaded = widget.load!(); });
    }
    widget.onRetry?.call();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _loaded ?? widget.future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return widget.loading ?? const SkeletonList(rows: 4);
          if (snap.hasError) {
            return ErrorState(
                error: snap.error!, onRetry: widget.load != null || widget.onRetry != null ? _retry : null);
          }
          return AnimatedSwitcher(
              duration: const Duration(milliseconds: 250), child: widget.builder(context, snap.data as T));
        },
      );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 150,
              child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w500))),
          Expanded(child: Text(value == null || value!.isEmpty ? '-' : value!, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.onChanged, this.hint = 'Search...', this.width = 300});

  final ValueChanged<String> onChanged;
  final String hint;
  final double width;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _ctrl = TextEditingController();
  DateTime _last = DateTime.now();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _changed(String v) {
    final now = DateTime.now();
    _last = now;
    Future.delayed(const Duration(milliseconds: 350), () {
      if (_last == now && mounted) widget.onChanged(v);
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: MediaQuery.sizeOf(context).width < 600 ? double.infinity : widget.width,
        child: TextField(
          controller: _ctrl,
          onChanged: _changed,
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            fillColor: AppColors.surface,
          ),
        ),
      );
}

class Avatar extends StatelessWidget {
  const Avatar(this.text, {super.key, this.size = 36, this.color = AppColors.primary});

  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final parts = text.replaceAll('Dr. ', '').split(' ').where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.7)]),
        shape: BoxShape.circle,
      ),
      child: Text(initials, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
  }
}

/// Responsive grid of equally sized children (e.g. KPI cards).
class CardGrid extends StatelessWidget {
  const CardGrid({super.key, required this.children, this.minItemWidth = 240, this.spacing = 16, this.maxColumns = 8});

  final List<Widget> children;
  final double minItemWidth;
  final double spacing;
  final int maxColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = ((c.maxWidth + spacing) / (minItemWidth + spacing)).floor().clamp(1, maxColumns);
        final w = (c.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(spacing: spacing, runSpacing: spacing, children: [
          for (final (i, child) in children.indexed) SizedBox(width: w, child: child.entrance(index: i)),
        ]);
      });
}

/// Two panels side by side on wide screens, stacked on narrow ones.
class TwoPane extends StatelessWidget {
  const TwoPane({super.key, required this.left, required this.right, this.leftFlex = 3, this.rightFlex = 2, this.breakpoint = 1100});

  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;
  final double breakpoint;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < breakpoint) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, const SizedBox(height: 16), right]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: leftFlex, child: left),
          const SizedBox(width: 16),
          Expanded(flex: rightFlex, child: right),
        ]);
      });
}

/// Brand logo mark: white medical cross on the blue brand gradient.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.primary, AppColors.accent],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(size * 0.24),
        ),
        child: Icon(Icons.local_hospital_rounded, color: Colors.white, size: size * 0.58),
      );
}

/// Asset image that fades in once decoded.
class FadeImage extends StatelessWidget {
  const FadeImage(this.asset, {super.key, this.fit = BoxFit.cover, this.alignment = Alignment.center});

  final String asset;
  final BoxFit fit;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/$asset',
        fit: fit,
        alignment: alignment,
        frameBuilder: (context, child, frame, sync) => sync
            ? child
            : AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOut,
                child: child,
              ),
      );
}

/// Tab index requested with `?tab=N` in the current route (clamped to the available tabs).
int queryTab(BuildContext context, int length) {
  final n = int.tryParse(GoRouterState.of(context).uri.queryParameters['tab'] ?? '') ?? 0;
  return n.clamp(0, length - 1);
}

/// Whether the current route carries `?<name>=1`, used by dashboard quick actions to open a form directly.
bool queryFlag(BuildContext context, String name) => GoRouterState.of(context).uri.queryParameters[name] == '1';

/// A query parameter of the current route (e.g. `?status=UNPAID` from a dashboard card or notification).
String? queryParam(BuildContext context, String name) {
  final v = GoRouterState.of(context).uri.queryParameters[name];
  return v == null || v.isEmpty ? null : v;
}
