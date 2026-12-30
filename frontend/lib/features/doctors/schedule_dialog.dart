import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../services/api_services.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';

const scheduleDays = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY', 'SUNDAY'];

/// Edits a doctor's weekly consulting hours. Used by admins (Doctors page) and by doctors for their own
/// schedule (My Account). The backend only lets a doctor change their own schedule.
/// Returns true when the schedule was saved.
Future<bool> showScheduleDialog(BuildContext context, {required int doctorId, required String doctorName}) async {
  final service = context.read<Services>().doctors;
  final List<Map<String, dynamic>> current;
  try {
    current = await service.schedule(doctorId);
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
  if (!context.mounted) return false;
  Map<String, dynamic>? of(String day) => current.where((s) => s['dayOfWeek'] == day).firstOrNull;
  String hhmm(Object? v, String fallback) => v is String && v.length >= 5 ? v.substring(0, 5) : fallback;
  final enabled = {for (final d in scheduleDays) d: of(d) != null};
  final start = {for (final d in scheduleDays) d: TextEditingController(text: hhmm(of(d)?['startTime'], '08:00'))};
  final end = {for (final d in scheduleDays) d: TextEditingController(text: hhmm(of(d)?['endTime'], '17:00'))};
  final slot = TextEditingController(text: '${current.isEmpty ? 20 : current.first['slotMinutes']}');
  final timeRe = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
  final form = GlobalKey<FormState>();

  String? endValidator(String day, String? v) {
    if (!enabled[day]!) return null;
    if (!timeRe.hasMatch(v!.trim())) return 'HH:mm';
    return v.trim().compareTo(start[day]!.text.trim()) <= 0 ? 'After start' : null;
  }

  return showFormDialog(
    context: context,
    title: 'Weekly schedule · $doctorName',
    icon: Icons.schedule_rounded,
    width: 640,
    formKey: form,
    submitLabel: 'Save schedule',
    onSubmit: () {
      if (!enabled.values.any((e) => e)) {
        throw const UserMessage('Select at least one consulting day.');
      }
      return service.saveSchedule(doctorId, [
        for (final day in scheduleDays)
          if (enabled[day]!)
            {
              'dayOfWeek': day,
              'startTime': '${start[day]!.text.trim()}:00',
              'endTime': '${end[day]!.text.trim()}:00',
              'slotMinutes': int.parse(slot.text.trim()),
            }
      ]);
    },
    builder: (context, setState) => Form(
      key: form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppTextField(
            controller: slot,
            label: 'Appointment slot length (minutes)',
            keyboardType: TextInputType.number,
            validator: (v) => Validators.positiveInt(v, min: 5)),
        const SizedBox(height: 6),
        const Text('Patients can book slots inside these hours. Existing appointments are not moved.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 8),
        for (final day in scheduleDays)
          LayoutBuilder(builder: (context, c) {
            final check = CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              value: enabled[day],
              title: Text(Fmt.enumLabel(day)),
              onChanged: (v) => setState(() { enabled[day] = v ?? false; }),
            );
            final fields = Row(children: [
              Expanded(
                child: AppTextField(
                  controller: start[day]!,
                  label: 'From (HH:mm)',
                  enabled: enabled[day]!,
                  validator: (v) => !enabled[day]! || timeRe.hasMatch(v!.trim()) ? null : 'HH:mm',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppTextField(
                  controller: end[day]!,
                  label: 'To (HH:mm)',
                  enabled: enabled[day]!,
                  validator: (v) => endValidator(day, v),
                ),
              ),
            ]);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: c.maxWidth < 460
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [check, if (enabled[day]!) fields])
                  : Row(children: [SizedBox(width: 160, child: check), Expanded(child: fields)]),
            );
          }),
      ]),
    ),
  );
}
