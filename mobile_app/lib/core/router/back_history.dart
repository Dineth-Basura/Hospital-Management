import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// The pages visited inside the signed-in area, so the phone's back button returns to the previous page and leaves
/// the app only from the home page.
class BackHistory {
  BackHistory({required this.home, required this.tabs});

  final String home;

  /// Pages in the bottom bar. Opening one starts a new trail.
  final Set<String> tabs;
  final List<Uri> _trail = [];

  /// Flags that open a form right away (`?book=1`): coming back must not open it again.
  static const _openForm = {'book', 'new', 'admit'};

  bool get atHome => _trail.length <= 1;

  void visit(Uri uri) {
    final known = _trail.indexWhere((u) => u.path == uri.path);
    if (uri.path == home) {
      _trail.clear();
    } else if (tabs.contains(uri.path)) {
      _trail
        ..clear()
        ..add(Uri.parse(home));
    } else if (known >= 0) {
      _trail.removeRange(known, _trail.length);
    } else if (_trail.isEmpty) {
      _trail.add(Uri.parse(home));
    }
    _trail.add(uri);
  }

  /// Where the back button goes.
  String get previous {
    if (_trail.length < 2) return home;
    final uri = _trail[_trail.length - 2];
    final query = {...uri.queryParameters}..removeWhere((name, _) => _openForm.contains(name));
    return Uri(path: uri.path, queryParameters: query.isEmpty ? null : query).toString();
  }
}

/// Lets a page with unsaved work ask before it is left.
class LeaveGuard {
  LeaveGuard._();

  /// Returns true when the page may be left. Set by the page, cleared when it closes.
  static Future<bool> Function()? ask;

  static Future<void> go(BuildContext context, String location) async {
    final router = GoRouter.of(context);
    if (await (ask?.call() ?? Future.value(true))) router.go(location);
  }
}

/// For pages outside the signed-in area: the back button goes to [path] instead of closing the app.
class BackTo extends StatelessWidget {
  const BackTo(this.path, {super.key, required this.child});

  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) context.go(path);
        },
        child: child,
      );
}
