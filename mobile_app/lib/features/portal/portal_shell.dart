import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/router/back_history.dart';
import '../../core/theme/app_colors.dart';
import '../../services/api_services.dart';
import '../../widgets/mobile_shell.dart';
import 'portal_pages.dart' show PortalNoticeCard;

const _tabs = [
  ShellLink('/portal', 'Overview', Icons.home_rounded, shortLabel: 'Home'),
  ShellLink('/portal/appointments', 'My appointments', Icons.event_available_rounded, shortLabel: 'Visits'),
  ShellLink('/portal/lab-results', 'My lab tests', Icons.biotech_rounded, shortLabel: 'Lab tests'),
  ShellLink('/portal/payments', 'Payments', Icons.payments_rounded),
];

const _more = [
  ShellLink('/portal/prescriptions', 'Prescriptions', Icons.medication_rounded, section: 'My health'),
  ShellLink('/portal/documents', 'Documents', Icons.folder_rounded, section: 'My health'),
  ShellLink('/portal/invoices', 'Invoices', Icons.receipt_long_rounded, section: 'Payments'),
  ShellLink('/donate', 'Donate', Icons.volunteer_activism_rounded, section: 'Payments'),
  ShellLink('/portal/profile', 'My profile', Icons.person_rounded, section: 'Account'),
];

/// Signed-in patient area.
class PortalShell extends StatelessWidget {
  const PortalShell({super.key, required this.uri, required this.child});

  final Uri uri;
  final Widget child;

  static String titleFor(String path) {
    if (path.startsWith('/portal/payments/')) return 'Payment';
    return [..._tabs, ..._more].where((l) => l.path == path).firstOrNull?.label ?? 'Patient portal';
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user;
    // Signing out or a staff account: the router is about to redirect, never build patient pages.
    if (user == null || user.role.isStaff) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return MobileShell(
      uri: uri,
      title: titleFor(uri.path),
      roleLabel: 'Patient',
      tabs: _tabs,
      more: _more,
      actions: const [_PortalBell()],
      child: child,
    );
  }
}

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
        onSelected: (route) => LeaveGuard.go(context, route),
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
