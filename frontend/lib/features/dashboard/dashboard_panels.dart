import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import 'dashboard_kit.dart';

/// Data panels used by the role dashboards. Each panel loads its own data with the role's permissions; the
/// backend still enforces every rule.

DateTime get _today => DateTime.now();

/// Today's appointments as a timeline. Doctors start consultations; desk roles check patients in.
class TodayTimeline extends StatelessWidget {
  const TodayTimeline({super.key, this.doctorId, required this.doctorMode, this.reloadKey});

  final int? doctorId;
  final bool doctorMode;
  final Object? reloadKey;

  Future<void> _checkIn(BuildContext context, Appointment a, VoidCallback reload) async {
    try {
      await context.read<Services>().appointments.setStatus(a.id, 'CHECKED_IN');
      if (context.mounted) showSuccess(context, '${a.patientName} checked in');
      reload();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => LoadPanel<List<Appointment>>(
        reloadKey: reloadKey,
        title: doctorMode ? 'My schedule today' : "Today's appointments",
        icon: Icons.event_note_rounded,
        route: '/app/appointments?today=1',
        load: (s) async {
          final r = await s.appointments.search(from: _today, to: _today, doctorId: doctorId, size: 60);
          return r.content.toList()..sort((a, b) => a.startTime.compareTo(b.startTime));
        },
        count: (l) => l.where((a) => a.status == 'SCHEDULED' || a.status == 'CHECKED_IN').length,
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return const EmptyState(message: 'No appointments today', icon: Icons.event_available_rounded);
          }
          final now = TimeOfDay.now();
          final nowKey = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
          // The first still-open appointment at or after now is "next".
          final next = list.indexWhere((a) => (a.status == 'SCHEDULED' || a.status == 'CHECKED_IN') && a.endTime.compareTo(nowKey) >= 0);
          final shown = list.take(10).toList();
          return Column(children: [
            for (final (i, a) in shown.indexed)
              _TimelineRow(
                a: a,
                isNext: i == next,
                last: i == shown.length - 1,
                showDoctor: !doctorMode,
                action: switch (a.status) {
                  'SCHEDULED' || 'CHECKED_IN' when doctorMode => FilledButton(
                      onPressed: () => context.go('/app/consultation?appointmentId=${a.id}&patientId=${a.patientId}'),
                      child: const Text('Start consultation'),
                    ),
                  'SCHEDULED' when !doctorMode =>
                    OutlinedButton(onPressed: () => _checkIn(context, a, reload), child: const Text('Check in')),
                  _ => null,
                },
              ),
            if (list.length > shown.length)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    onPressed: () => context.go('/app/appointments'), child: Text('+${list.length - shown.length} more today')),
              ),
          ]);
        },
      );
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.a, required this.isNext, required this.last, required this.showDoctor, this.action});

  final Appointment a;
  final bool isNext;
  final bool last;
  final bool showDoctor;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final done = a.status == 'COMPLETED' || a.status == 'CANCELLED' || a.status == 'NO_SHOW';
    final dot = isNext ? AppColors.primary : (done ? AppColors.textMuted : AppColors.accent);
    // The connecting line is positioned in a Stack: IntrinsicHeight cannot measure the tile (it uses LayoutBuilder).
    return Stack(children: [
      if (!last) Positioned(left: 60, top: 24, bottom: 0, child: Container(width: 2, color: AppColors.border)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 52,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(Fmt.time(a.startTime),
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 12, color: done ? AppColors.textMuted : AppColors.primaryDark)),
          ),
        ),
        SizedBox(
          width: 18,
          child: Column(children: [
            const SizedBox(height: 14),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: dot,
                shape: BoxShape.circle,
                boxShadow: isNext ? [BoxShadow(color: dot.withValues(alpha: 0.4), blurRadius: 8)] : null,
              ),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DashTile(
            highlight: isNext ? AppColors.primary : null,
            title: a.patientName,
            subtitle: [
              a.patientNo,
              if (showDoctor) a.doctorName else Fmt.enumLabel(a.type),
              if (isNext) 'Next',
            ].join(' · '),
            onTap: () => context.go('/app/patients/${a.patientId}'),
            trailing: [StatusChip(a.status), ?action],
          ),
        ),
      ]),
    ]);
  }
}

/// Patients who are checked in and waiting (optionally only for one doctor).
class WaitingQueue extends StatelessWidget {
  const WaitingQueue({super.key, this.doctorId, required this.doctorMode, this.reloadKey});

  final int? doctorId;
  final bool doctorMode;
  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<List<Appointment>>(
        reloadKey: reloadKey,
        title: doctorMode ? 'Waiting for you' : 'Checked in · waiting',
        icon: Icons.hourglass_top_rounded,
        color: AppColors.warning,
        route: '/app/appointments?status=CHECKED_IN&today=1',
        load: (s) async => (await s.appointments
                .search(from: _today, to: _today, doctorId: doctorId, status: 'CHECKED_IN', size: 30))
            .content
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime)),
        count: (l) => l.length,
        builder: (context, list, _) => list.isEmpty
            ? const EmptyState(message: 'Nobody is waiting', icon: Icons.event_seat_rounded)
            : Column(children: [
                for (final (i, a) in list.take(8).indexed)
                  DashTile(
                    leading: TileBadge(text: '${i + 1}', color: AppColors.warning),
                    title: a.patientName,
                    subtitle: '${Fmt.time(a.startTime)} · ${doctorMode ? a.patientNo : a.doctorName}',
                    onTap: doctorMode
                        ? () => context.go('/app/consultation?appointmentId=${a.id}&patientId=${a.patientId}')
                        : () => context.go('/app/patients/${a.patientId}'),
                    trailing: [if (doctorMode) const Icon(Icons.play_circle_fill_rounded, color: AppColors.primary)],
                  ),
              ]),
      );
}

/// Laboratory requests. Urgent first, then oldest first; requests older than a day are flagged as overdue.
class LabQueuePanel extends StatelessWidget {
  const LabQueuePanel({super.key, required this.title, required this.statuses, this.mine = false, this.icon = Icons.biotech_rounded,
      this.color = AppColors.purple, this.routeOverride, this.emptyMessage = 'Nothing waiting', this.resultsMode = false,
      this.unreviewed = false, this.reloadKey});

  /// Only completed results the ordering doctor has not reviewed yet.
  final bool unreviewed;

  /// Where "View all" goes; by default the lab queue filtered to this panel's status.
  final String? routeOverride;

  String get route => routeOverride ?? (statuses.length == 1 ? '/app/lab?status=${statuses.first}' : '/app/lab');

  final String title;
  final List<String> statuses;
  final bool mine;
  final IconData icon;
  final Color color;
  final String emptyMessage;

  /// Shows reported results (value, abnormal flag) instead of queue details.
  final bool resultsMode;
  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<List<LabTest>>(
        reloadKey: reloadKey,
        title: title,
        icon: icon,
        color: color,
        route: route,
        load: (s) async {
          final pages = await Future.wait(
              [for (final st in statuses) s.lab.tests(status: st, mine: mine, unreviewed: unreviewed, size: 20)]);
          final all = [for (final p in pages) ...p.content];
          if (resultsMode) {
            all.sort((a, b) => (b.completedAt ?? DateTime(0)).compareTo(a.completedAt ?? DateTime(0)));
          } else {
            all.sort((a, b) {
              final u = (a.priority == 'URGENT' ? 0 : 1).compareTo(b.priority == 'URGENT' ? 0 : 1);
              return u != 0 ? u : (a.requestedAt ?? DateTime(0)).compareTo(b.requestedAt ?? DateTime(0));
            });
          }
          return all;
        },
        count: (l) => l.length,
        builder: (context, list, _) {
          if (list.isEmpty) return EmptyState(message: emptyMessage, icon: Icons.verified_rounded);
          return Column(children: [
            for (final t in list.take(7))
              Builder(builder: (context) {
                final urgent = t.priority == 'URGENT';
                final overdue = !resultsMode &&
                    t.requestedAt != null &&
                    DateTime.now().difference(t.requestedAt!).inHours >= 24;
                return DashTile(
                  highlight: urgent ? AppColors.danger : null,
                  leading: TileBadge(
                    icon: resultsMode
                        ? (t.abnormal ? Icons.report_rounded : Icons.task_alt_rounded)
                        : (urgent ? Icons.priority_high_rounded : Icons.biotech_rounded),
                    color: resultsMode ? (t.abnormal ? AppColors.danger : AppColors.success) : (urgent ? AppColors.danger : color),
                  ),
                  title: '${t.testName} · ${t.patientName}',
                  subtitle: resultsMode
                      ? '${t.resultValue ?? '-'}${t.unit != null ? ' ${t.unit}' : ''}${t.abnormal ? ' · abnormal' : ''} · ${Fmt.dateTime(t.completedAt)}'
                      : '${t.requestNo} · ${t.doctorName} · ${Fmt.dateTime(t.requestedAt)}',
                  onTap: () => resultsMode ? context.go(route) : context.go(route),
                  trailing: [
                    if (overdue) const StatusChip('OVERDUE'),
                    if (urgent && !resultsMode) const StatusChip('URGENT'),
                  ],
                );
              }),
          ]);
        },
      );
}

/// Inpatients with ward and bed; [mine] limits to the signed-in doctor's patients.
class InpatientsPanel extends StatelessWidget {
  const InpatientsPanel({super.key, this.mine = false, this.reloadKey});

  final bool mine;
  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<PageResult<Admission>>(
        reloadKey: reloadKey,
        title: mine ? 'My inpatients' : 'Inpatients · beds',
        icon: Icons.bed_rounded,
        color: AppColors.accent,
        route: '/app/admissions',
        load: (s) => s.admissions.search(status: 'ADMITTED', mine: mine, size: 12),
        count: (r) => r.totalElements,
        builder: (context, r, _) => r.content.isEmpty
            ? const EmptyState(message: 'No admitted patients', icon: Icons.hotel_rounded)
            : Column(children: [
                for (final a in r.content.take(8))
                  DashTile(
                    leading: TileBadge(text: a.bedNo, color: AppColors.accent),
                    title: a.patientName,
                    subtitle: '${a.ward} · bed ${a.bedNo} · day ${a.days}${mine ? '' : ' · ${a.doctorName}'}',
                    onTap: () => context.go('/app/patients/${a.patientId}'),
                  ),
              ]),
      );
}

/// Follow-up visits the doctor asked for that are due within a week or overdue.
class FollowUpsPanel extends StatelessWidget {
  const FollowUpsPanel({super.key, this.reloadKey});

  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<List<MedicalRecord>>(
        reloadKey: reloadKey,
        title: 'Follow-ups due',
        icon: Icons.event_repeat_rounded,
        color: AppColors.info,
        load: (s) async {
          final r = await s.emr.records(mine: true, size: 100);
          final limit = DateTime(_today.year, _today.month, _today.day).add(const Duration(days: 7));
          final due = r.content.where((m) {
            final f = DateTime.tryParse(m.followUpDate ?? '');
            return f != null && !f.isAfter(limit);
          }).toList()
            ..sort((a, b) => a.followUpDate!.compareTo(b.followUpDate!));
          return due;
        },
        count: (l) => l.length,
        builder: (context, list, _) => list.isEmpty
            ? const EmptyState(message: 'No follow-ups due this week', icon: Icons.event_available_rounded)
            : Column(children: [
                for (final m in list.take(6))
                  Builder(builder: (context) {
                    final f = DateTime.parse(m.followUpDate!);
                    final overdue = f.isBefore(DateTime(_today.year, _today.month, _today.day));
                    return DashTile(
                      highlight: overdue ? AppColors.danger : null,
                      leading: Avatar(m.patientName, size: 38),
                      title: m.patientName,
                      subtitle: '${overdue ? 'Was due' : 'Due'} ${Fmt.date(f)} · ${m.diagnosis}',
                      onTap: () => context.go('/app/patients/${m.patientId}'),
                      trailing: [if (overdue) const StatusChip('OVERDUE')],
                    );
                  }),
              ]),
      );
}

/// Invoices with the given statuses, newest first.
class InvoicesPanel extends StatelessWidget {
  const InvoicesPanel({super.key, required this.title, required this.statuses, this.icon = Icons.receipt_long_rounded,
      this.color = AppColors.warning, this.emptyMessage = 'All invoices are settled', this.reloadKey});

  final String title;
  final List<String> statuses;
  final IconData icon;
  final Color color;
  final String emptyMessage;
  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<List<Invoice>>(
        reloadKey: reloadKey,
        title: title,
        icon: icon,
        color: color,
        route: '/app/billing?status=${statuses.first}',
        load: (s) async {
          final pages = await Future.wait([for (final st in statuses) s.billing.invoices(status: st, size: 6)]);
          return [for (final p in pages) ...p.content]
            ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
        },
        builder: (context, list, _) => list.isEmpty
            ? EmptyState(message: emptyMessage, icon: Icons.verified_rounded)
            : Column(children: [
                for (final i in list.take(6))
                  DashTile(
                    leading: TileBadge(icon: Icons.receipt_long_rounded, color: color),
                    title: '${i.invoiceNo} · ${i.patientName}',
                    subtitle: i.status == 'PAID'
                        ? 'Paid ${Fmt.money(i.paidAmount)} · ${Fmt.date(i.createdAt)}'
                        : 'Balance ${Fmt.money(i.balance)} of ${Fmt.money(i.total)}',
                    onTap: () => context.go('/app/billing/${i.id}'),
                    trailing: [StatusChip(i.status)],
                  ),
              ]),
      );
}

/// Prescriptions waiting at the pharmacy.
class PrescriptionsQueuePanel extends StatelessWidget {
  const PrescriptionsQueuePanel({super.key, this.reloadKey});

  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<List<Prescription>>(
        reloadKey: reloadKey,
        title: 'Prescriptions to dispense',
        icon: Icons.medication_rounded,
        route: '/app/pharmacy',
        routeLabel: 'Dispense',
        load: (s) async {
          final r = await Future.wait(
              [s.emr.prescriptions(status: 'PENDING', size: 10), s.emr.prescriptions(status: 'PARTIALLY_DISPENSED', size: 10)]);
          return [...r[0].content, ...r[1].content]
            ..sort((a, b) => (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0)));
        },
        count: (l) => l.length,
        builder: (context, list, _) => list.isEmpty
            ? const EmptyState(message: 'No prescriptions waiting', icon: Icons.verified_rounded)
            : Column(children: [
                for (final p in list.take(7))
                  DashTile(
                    leading: TileBadge(text: '${p.items.length}', color: AppColors.primary),
                    title: '${p.prescriptionNo} · ${p.patientName}',
                    subtitle: '${p.items.length} item(s) · ${p.doctorName} · ${Fmt.dateTime(p.createdAt)}',
                    onTap: () => context.go('/app/pharmacy'),
                    trailing: [StatusChip(p.status)],
                  ),
              ]),
      );
}

/// Low stock and expiring batches.
class StockAlertsPanel extends StatelessWidget {
  const StockAlertsPanel({super.key, this.reloadKey});

  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<Map<String, dynamic>>(
        reloadKey: reloadKey,
        title: 'Stock alerts',
        icon: Icons.inventory_2_rounded,
        color: AppColors.warning,
        route: '/app/pharmacy?tab=2',
        load: (s) => s.pharmacy.alerts(),
        count: (a) => (a['lowStock'] as List).length + (a['expiringSoon'] as List).length + (a['expired'] as List).length,
        builder: (context, a, _) {
          final low = (a['lowStock'] as List).map((e) => Medicine(e)).toList();
          final exp = [...(a['expired'] as List), ...(a['expiringSoon'] as List)].map((e) => MedicineBatch(e)).toList();
          if (low.isEmpty && exp.isEmpty) {
            return const EmptyState(message: 'Stock levels are healthy', icon: Icons.verified_rounded);
          }
          return Column(children: [
            for (final m in low.take(5))
              DashTile(
                leading: const TileBadge(icon: Icons.inventory_2_rounded, color: AppColors.warning),
                title: m.display,
                subtitle: '${m.stockQuantity} in stock · reorder at ${m.reorderLevel}',
                onTap: () => context.go('/app/pharmacy?tab=1'),
                trailing: const [StatusChip('LOW_STOCK')],
              ),
            for (final b in exp.take(5))
              DashTile(
                leading: const TileBadge(icon: Icons.event_busy_rounded, color: AppColors.danger),
                title: '${b.medicineName} · batch ${b.batchNo}',
                subtitle: '${b.quantity} units · expires ${Fmt.date(b.expiryDate)}',
                onTap: () => context.go('/app/pharmacy?tab=2'),
                trailing: [StatusChip(b.expired ? 'EXPIRED' : 'EXPIRING')],
              ),
          ]);
        },
      );
}

/// Who is on duty today (admin).
class StaffOnDutyPanel extends StatelessWidget {
  const StaffOnDutyPanel({super.key, this.reloadKey});

  final Object? reloadKey;

  static const _present = {'PRESENT', 'LATE', 'HALF_DAY'};

  @override
  Widget build(BuildContext context) => LoadPanel<List<Map<String, dynamic>>>(
        reloadKey: reloadKey,
        title: 'Staff on duty today',
        icon: Icons.badge_rounded,
        color: AppColors.primaryDark,
        route: '/app/staff?tab=1',
        load: (s) => s.staff.sheet(_today),
        count: (rows) => rows.where((r) => _present.contains((r['attendance'] as Map?)?['status'])).length,
        builder: (context, rows, _) {
          final on = rows.where((r) => _present.contains((r['attendance'] as Map?)?['status'])).toList();
          final leave = rows.where((r) => r['onApprovedLeave'] == true).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${on.length} of ${rows.length} checked in · $leave on leave',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            if (on.isEmpty)
              const EmptyState(message: 'No one has checked in yet', icon: Icons.schedule_rounded)
            else
              for (final r in on.take(6))
                DashTile(
                  leading: Avatar('${r['employeeName']}', size: 38),
                  title: '${r['employeeName']}',
                  subtitle:
                      '${r['designation']} · in ${((r['attendance'] as Map)['checkIn'] as String?)?.substring(0, 5) ?? '-'}',
                  trailing: [StatusChip('${(r['attendance'] as Map)['status']}')],
                ),
          ]);
        },
      );
}

/// Leave requests waiting for a decision (admin).
class LeaveRequestsPanel extends StatelessWidget {
  const LeaveRequestsPanel({super.key, this.reloadKey});

  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<PageResult<LeaveRecord>>(
        reloadKey: reloadKey,
        title: 'Leave requests',
        icon: Icons.beach_access_rounded,
        color: AppColors.warning,
        route: '/app/staff?tab=2',
        routeLabel: 'Review',
        load: (s) => s.staff.leaves(status: 'PENDING', size: 6),
        count: (r) => r.totalElements,
        builder: (context, r, _) => r.content.isEmpty
            ? const EmptyState(message: 'No pending leave requests', icon: Icons.verified_rounded)
            : Column(children: [
                for (final l in r.content)
                  DashTile(
                    leading: Avatar(l.employeeName, size: 38),
                    title: l.employeeName,
                    subtitle: '${Fmt.enumLabel(l.leaveType)} · ${Fmt.date(l.startDate)} – ${Fmt.date(l.endDate)} (${l.days} d)',
                    onTap: () => context.go('/app/staff?tab=2'),
                  ),
              ]),
      );
}

/// Cash and bank slip payments waiting for approval, oldest first.
class PaymentsToApprovePanel extends StatelessWidget {
  const PaymentsToApprovePanel({super.key, this.reloadKey});

  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<List<StaffPayment>>(
        reloadKey: reloadKey,
        title: 'Payments to approve',
        icon: Icons.price_check_rounded,
        color: AppColors.success,
        route: '/app/payments',
        load: (s) => s.paymentDesk.toApprove(),
        count: (l) => l.length,
        builder: (context, list, _) => list.isEmpty
            ? const EmptyState(message: 'Nothing to approve', icon: Icons.verified_rounded)
            : Column(children: [
                for (final p in list.take(6))
                  DashTile(
                    leading: TileBadge(
                        icon: p.method == 'CASH' ? Icons.payments_rounded : Icons.receipt_long_rounded, color: AppColors.success),
                    title: '${p.payerName} · ${Fmt.money(p.amount)}',
                    subtitle: '${Fmt.paymentMethod(p.method)} · ${p.reference}',
                    onTap: () => context.go('/app/payments'),
                    trailing: const [Icon(Icons.chevron_right_rounded, color: AppColors.textMuted)],
                  ),
              ]),
      );
}

/// Documents the doctor's patients uploaded that the doctor has not opened yet.
class PatientUploadsPanel extends StatelessWidget {
  const PatientUploadsPanel({super.key, this.reloadKey});

  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<List<Map<String, dynamic>>>(
        reloadKey: reloadKey,
        title: 'New documents from patients',
        icon: Icons.upload_file_rounded,
        color: AppColors.info,
        load: (s) => s.patients.newUploads(),
        count: (l) => l.length,
        builder: (context, list, _) => list.isEmpty
            ? const EmptyState(message: 'No new documents', icon: Icons.folder_open_rounded)
            : Column(children: [
                for (final u in list.take(6))
                  DashTile(
                    leading: const TileBadge(icon: Icons.description_rounded, color: AppColors.info),
                    title: '${u['patientName']}',
                    subtitle: '${u['category'] ?? 'Document'} · ${u['name']} · ${Fmt.date(asDate(u['uploadedAt']))}',
                    onTap: () => context.go('/app/patients/${u['patientId']}?tab=documents'),
                    trailing: const [Icon(Icons.chevron_right_rounded, color: AppColors.textMuted)],
                  ),
              ]),
      );
}

/// Role-aware alerts (same source as the notification bell).
class AlertsPanel extends StatelessWidget {
  const AlertsPanel({super.key, this.reloadKey});

  final Object? reloadKey;

  @override
  Widget build(BuildContext context) => LoadPanel<List<Map<String, dynamic>>>(
        reloadKey: reloadKey,
        title: 'Alerts',
        icon: Icons.notifications_active_rounded,
        color: AppColors.danger,
        load: (s) => s.dashboard.notifications(),
        count: (l) => l.length,
        builder: (context, list, _) => list.isEmpty
            ? const EmptyState(message: 'All clear: no alerts right now', icon: Icons.verified_rounded)
            : Column(children: [for (final n in list) AlertTile(n)]),
      );
}

/// One alert row; tapping opens the related screen.
class AlertTile extends StatelessWidget {
  const AlertTile(this.n, {super.key, this.onOpen});

  final Map<String, dynamic> n;
  final VoidCallback? onOpen;

  static Color colorOf(String? severity) => switch (severity) {
        'CRITICAL' => AppColors.danger,
        'WARNING' => AppColors.warning,
        _ => AppColors.primary,
      };

  static IconData iconOf(String? severity) => switch (severity) {
        'CRITICAL' => Icons.error_rounded,
        'WARNING' => Icons.warning_amber_rounded,
        _ => Icons.info_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final c = colorOf(n['severity'] as String?);
    return DashTile(
      highlight: n['severity'] == 'CRITICAL' ? c : null,
      leading: TileBadge(icon: iconOf(n['severity'] as String?), color: c),
      title: '${n['title']}',
      subtitle: '${n['message']}',
      onTap: () {
        onOpen?.call();
        context.go('${n['route']}');
      },
      trailing: const [Icon(Icons.chevron_right_rounded, color: AppColors.textMuted)],
    );
  }
}
