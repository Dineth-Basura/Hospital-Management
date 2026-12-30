import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../dashboard/dashboard_kit.dart';

/// The doctor takes the booking. Returns true when it changed.
Future<bool> acceptRequest(BuildContext context, Appointment a) async {
  try {
    await context.read<Services>().appointments.accept(a.id);
    if (context.mounted) showSuccess(context, 'Accepted. ${a.patientName} is told now.');
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// The doctor turns the booking down with a reason the patient can read. Returns true when it changed.
Future<bool> rejectRequest(BuildContext context, Appointment a) async {
  final reason = TextEditingController();
  final form = GlobalKey<FormState>();
  final ok = await showFormDialog(
    context: context,
    title: 'Reject this request?',
    icon: Icons.event_busy_rounded,
    formKey: form,
    submitLabel: 'Reject',
    onSubmit: () => context.read<Services>().appointments.reject(a.id, reason.text.trim()),
    builder: (context, setState) => Form(
      key: form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${a.patientName} · ${Fmt.date(a.date)} at ${Fmt.time(a.startTime)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('The patient sees your reason and can book another time. Money already paid goes to the refund list.',
            style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        AppTextField(controller: reason, label: 'Reason for the patient *', maxLines: 2, validator: (v) => Validators.required(v, 'Reason')),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in const ['Not available at this time', 'In surgery at this time', 'Please see another specialist'])
            ActionChip(label: Text(r), onPressed: () => setState(() { reason.text = r; })),
        ]),
      ]),
    ),
  );
  if (ok && context.mounted) showSuccess(context, 'Rejected. The patient is told now.');
  return ok;
}

/// Bookings waiting for the signed-in doctor, with one-tap answers.
class AppointmentRequestsPanel extends StatelessWidget {
  const AppointmentRequestsPanel({super.key, required this.doctorId, this.reloadKey, this.onChanged});

  final int? doctorId;
  final Object? reloadKey;

  /// Called after an answer, e.g. to refresh the numbers on the dashboard.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => LoadPanel<List<Appointment>>(
        reloadKey: reloadKey,
        title: 'Appointment requests',
        icon: Icons.mark_email_unread_rounded,
        color: AppColors.warning,
        route: '/app/appointments?status=PENDING_DOCTOR_APPROVAL',
        load: (s) async => (await s.appointments.search(doctorId: doctorId, status: 'PENDING_DOCTOR_APPROVAL', size: 30))
            .content
            .toList()
          ..sort((a, b) => '${isoDate(a.date)} ${a.startTime}'.compareTo('${isoDate(b.date)} ${b.startTime}')),
        count: (l) => l.length,
        builder: (context, list, reload) {
          Future<void> answer(Future<bool> Function(BuildContext, Appointment) action, Appointment a) async {
            if (await action(context, a)) {
              reload();
              onChanged?.call();
            }
          }

          if (list.isEmpty) return const EmptyState(message: 'No requests are waiting for you', icon: Icons.verified_rounded);
          return Column(children: [
            for (final a in list.take(8))
              DashTile(
                highlight: AppColors.warning,
                leading: Avatar(a.patientName, size: 38),
                title: a.patientName,
                subtitle: '${Fmt.dayShort(a.date)} at ${Fmt.time(a.startTime)}'
                    '${(a.reason ?? '').isEmpty ? '' : ' · ${a.reason}'}',
                onTap: () => context.go('/app/patients/${a.patientId}'),
                trailing: [
                  TextButton(
                      onPressed: () => answer(rejectRequest, a),
                      style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                      child: const Text('Reject')),
                  FilledButton(onPressed: () => answer(acceptRequest, a), child: const Text('Accept')),
                ],
              ),
          ]);
        },
      );
}
