import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';

/// Self-service check-in / check-out for staff with an employee profile.
class AttendanceCard extends StatefulWidget {
  const AttendanceCard({super.key});

  @override
  State<AttendanceCard> createState() => _AttendanceCardState();
}

class _AttendanceCardState extends State<AttendanceCard> {
  late Future<Map<String, dynamic>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<Services>().staff.myAttendance();
  }

  Future<void> _act(bool checkIn) async {
    setState(() { _busy = true; });
    final s = context.read<Services>().staff;
    try {
      checkIn ? await s.checkIn() : await s.checkOut();
      if (mounted) showSuccess(context, checkIn ? 'Checked in. Have a great shift!' : 'Checked out. See you next time!');
      setState(() { _future = s.myAttendance(); });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'My attendance today',
        child: AsyncView<Map<String, dynamic>>(
          future: _future,
          builder: (context, m) {
            if (m['hasEmployeeProfile'] != true) {
              return const Text('No employee profile is linked to this account.',
                  style: TextStyle(color: AppColors.textSecondary));
            }
            final today = m['today'] as Map<String, dynamic>?;
            final inTime = today?['checkIn'] as String?;
            final outTime = today?['checkOut'] as String?;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: _timeBox('Check in', inTime)),
                const SizedBox(width: 12),
                Expanded(child: _timeBox('Check out', outTime)),
              ]),
              const SizedBox(height: 14),
              if (today != null) Align(alignment: Alignment.centerLeft, child: StatusChip(today['status'] as String)),
              const SizedBox(height: 14),
              if (inTime == null)
                FilledButton.icon(
                    onPressed: _busy ? null : () => _act(true), icon: const Icon(Icons.login_rounded), label: const Text('Check in'))
              else if (outTime == null)
                OutlinedButton.icon(
                    onPressed: _busy ? null : () => _act(false), icon: const Icon(Icons.logout_rounded), label: const Text('Check out')),
            ]);
          },
        ),
      ).entrance(index: 5);

  Widget _timeBox(String label, String? v) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.primaryLight.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 4),
          Text(v == null ? '--:--' : Fmt.time(v), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        ]),
      );
}
