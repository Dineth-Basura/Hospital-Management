import 'package:flutter/material.dart';

/// Lists that can load their data again when the person pulls the page down.
class RefreshHub extends InheritedWidget {
  const RefreshHub._({required this.reloads, required super.child});

  final Set<VoidCallback> reloads;

  static RefreshHub? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<RefreshHub>();

  @override
  bool updateShouldNotify(RefreshHub old) => false;
}

/// Reloads with [reload] on pull-to-refresh while this State is on the page.
mixin PullToRefresh<T extends StatefulWidget> on State<T> {
  Set<VoidCallback>? _hub;

  void reload();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _hub?.remove(reload);
    _hub = RefreshHub.maybeOf(context)?.reloads?..add(reload);
  }

  @override
  void dispose() {
    _hub?.remove(reload);
    super.dispose();
  }
}

/// Standard scrollable page body. Uses the full width up to [maxWidth] with padding that grows with the screen.
/// Pulling down reloads the page's data: [onRefresh], or every [PullToRefresh] list on the page.
class PageBody extends StatefulWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 1800, this.onRefresh});

  final List<Widget> children;
  final double maxWidth;
  final VoidCallback? onRefresh;

  static double paddingFor(double width) => width < 600 ? 14.0 : (width < 1200 ? 22.0 : 32.0);

  @override
  State<PageBody> createState() => _PageBodyState();
}

class _PageBodyState extends State<PageBody> {
  final Set<VoidCallback> _reloads = {};

  Future<void> _refresh() async {
    if (widget.onRefresh != null) return widget.onRefresh!();
    for (final reload in _reloads.toList()) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = PageBody.paddingFor(MediaQuery.sizeOf(context).width);
    return RefreshIndicator(
      onRefresh: _refresh,
      notificationPredicate: (n) =>
          defaultScrollNotificationPredicate(n) && (widget.onRefresh != null || _reloads.isNotEmpty),
      child: RefreshHub._(
        reloads: _reloads,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.all(pad),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.maxWidth),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
            ),
          ),
        ),
      ),
    );
  }
}
