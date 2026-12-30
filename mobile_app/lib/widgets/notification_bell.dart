import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/router/back_history.dart';
import '../core/theme/app_colors.dart';
import '../services/api_services.dart';

/// Bell with live, role-aware alerts (low stock, urgent lab requests, pending leave, ...). Refreshes every minute
/// and whenever it is opened.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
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
      final list = await context.read<Services>().dashboard.notifications();
      if (mounted) setState(() { _items = list; });
    } catch (_) {/* the bell stays quiet if alerts cannot be loaded */}
  }

  static Color _color(String? s) => switch (s) {
        'CRITICAL' => AppColors.danger,
        'WARNING' => AppColors.warning,
        _ => AppColors.primary,
      };

  @override
  Widget build(BuildContext context) {
    final critical = _items.any((n) => n['severity'] == 'CRITICAL');
    return PopupMenuButton<String>(
      tooltip: 'Notifications',
      offset: const Offset(0, 48),
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 360),
      onOpened: _load,
      onSelected: (route) => LeaveGuard.go(context, route),
      itemBuilder: (_) => [
        const PopupMenuItem<String>(
          enabled: false,
          child: Text('Notifications', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        ),
        if (_items.isEmpty)
          const PopupMenuItem<String>(
            enabled: false,
            child: Row(children: [
              Icon(Icons.verified_rounded, color: AppColors.success),
              SizedBox(width: 10),
              Expanded(child: Text('All clear: no alerts right now')),
            ]),
          ),
        for (final n in _items)
          PopupMenuItem<String>(
            value: '${n['route']}',
            child: Row(children: [
              Icon(
                n['severity'] == 'CRITICAL'
                    ? Icons.error_rounded
                    : (n['severity'] == 'WARNING' ? Icons.warning_amber_rounded : Icons.info_rounded),
                color: _color(n['severity'] as String?),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${n['message']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ]),
              ),
            ]),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Badge(
          isLabelVisible: _items.isNotEmpty,
          backgroundColor: critical ? AppColors.danger : AppColors.warning,
          label: Text('${_items.length}'),
          child: const Icon(Icons.notifications_none_rounded),
        ),
      ),
    );
  }
}
