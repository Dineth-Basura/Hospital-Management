import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../widgets/common.dart';
import '../../widgets/feedback.dart';

enum CheckoutEnd { returned, cancelled }

/// PayHere's secure checkout inside the app. Closes by itself when PayHere sends the person back. Card details are
/// typed on PayHere's page only; whether the payment succeeded is always asked from the hospital server afterwards.
class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key, required this.url});

  final Uri url;

  /// How the checkout ended when the page moves to [uri], or null while it is still going on. The server's return
  /// address can name another host than the phone uses (its app-url setting), so only the path counts.
  static CheckoutEnd? endOf(Uri uri) {
    if (uri.host.endsWith('payhere.lk')) return null;
    if (uri.path == '/pay/return') return CheckoutEnd.returned;
    if (uri.path == '/pay/cancel') return CheckoutEnd.cancelled;
    if (uri.fragment.startsWith('/portal') || uri.fragment.startsWith('/donate')) {
      return uri.fragment.contains('cancelled=1') ? CheckoutEnd.cancelled : CheckoutEnd.returned;
    }
    return null;
  }

  /// What to say when the page at [uri] answers with a server error, or null when the page can be shown as it is.
  static String? outageMessage(Uri uri, int status) {
    if (status < 500) return null;
    return uri.host.endsWith('payhere.lk')
        ? 'PayHere is not available right now, so nothing was charged. Try again later, or choose another way to pay.'
        : 'The hospital server could not open the payment page. Please try again.';
  }

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  late final WebViewController _web;
  int _progress = 0;
  /// What to tell the person when the page could not be opened.
  String? _failure;

  /// Server errors by address, until it is known which address is the page itself.
  final _serverErrors = <String, int>{};
  String _current = '';
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) {
          final uri = Uri.tryParse(r.url);
          if (uri == null || _finishAt(uri)) return NavigationDecision.prevent;
          return const {'https', 'http', 'about'}.contains(uri.scheme)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent;
        },
        // Redirects after a posted form are not always announced above.
        onPageStarted: (url) {
          _current = url;
          if (!_finishAt(Uri.parse(url))) _checkPage();
        },
        onPageFinished: (url) {
          _current = url;
          _checkPage();
        },
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onWebResourceError: (e) {
          if (mounted && !_done && (e.isForMainFrame ?? false)) {
            setState(() => _failure = 'The payment page could not be opened. Check your connection and try again.');
          }
        },
        // The page itself, not a picture or script on it.
        onHttpError: (e) {
          final uri = e.request?.uri;
          if (uri == null) return;
          _serverErrors['$uri'] = e.response?.statusCode ?? 0;
          _checkPage();
        },
      ))
      ..loadRequest(widget.url);
  }

  /// The error can arrive before or after the page is announced, so this runs at both moments.
  void _checkPage() {
    final status = _serverErrors['${Uri.parse(_current)}'];
    if (!mounted || _done || status == null) return;
    final message = CheckoutPage.outageMessage(Uri.parse(_current), status);
    if (message != null) setState(() => _failure = message);
  }

  bool _finishAt(Uri uri) {
    final end = CheckoutPage.endOf(uri);
    if (end == null) return false;
    _close(end);
    return true;
  }

  void _close(CheckoutEnd? end) {
    if (_done || !mounted) return;
    _done = true;
    WebViewCookieManager().clearCookies();
    Navigator.of(context).pop(end);
  }

  Future<void> _leave() async {
    final yes = await confirm(context,
        title: 'Leave the payment page?',
        message: 'If you have already paid, do not pay again. The app checks your payment next.',
        action: 'Leave');
    if (yes) _close(null);
  }

  void _retry() {
    _serverErrors.clear();
    setState(() => _failure = null);
    _web.loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leave();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(tooltip: 'Close', onPressed: _leave, icon: const Icon(Icons.close_rounded)),
            title: const Text('PayHere checkout', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(3),
              child: _progress < 100 && _failure == null
                  ? LinearProgressIndicator(value: _progress / 100, minHeight: 3)
                  : const SizedBox(height: 3),
            ),
          ),
          body: SafeArea(
            child: _failure != null
                ? ErrorState(error: UserMessage(_failure!), onRetry: _retry)
                : WebViewWidget(controller: _web),
          ),
        ),
      );
}
