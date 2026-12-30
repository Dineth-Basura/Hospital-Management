import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';

/// A doctor's leave and blocked periods: list, add (with a check for booked appointments) and delete.
/// Used by the doctor under My Account and by admin / reception on the Doctors page.
class LeaveSection extends StatefulWidget {
  const LeaveSection({super.key, required this.doctorId, this.doctorName});

  final int doctorId;
  final String? doctorName;

  @override
  State<LeaveSection> createState() => _LeaveSectionState();
}

class _LeaveSectionState extends State<LeaveSection> {
  late Future<List<Map<String, dynamic>>> _leaves;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => setState(() { _leaves = context.read<Services>().doctors.leaves(widget.doctorId); });

  Future<void> _add() async {
    final result = await showLeaveDialog(context, doctorId: widget.doctorId, doctorName: widget.doctorName);
    if (result != null && mounted) {
      showSuccess(context, result);
      _load();
    }
  }

  Future<void> _delete(Map<String, dynamic> l) async {
    if (!await confirm(context,
        title: 'Remove this leave?', message: '${_period(l)}\nPatients will be able to book this time again.',
        action: 'Remove', danger: true)) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<Services>().doctors.deleteLeave(widget.doctorId, l['id'] as int);
      if (mounted) showSuccess(context, 'Leave removed');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Icon(Icons.beach_access_rounded, color: AppColors.purple, size: 20),
        const SizedBox(width: 8),
        const Expanded(
          child: Text('Leave & blocked days', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        ),
        FilledButton.tonalIcon(onPressed: _add, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add')),
      ]),
      const SizedBox(height: 4),
      const Text('Patients cannot book these times. Existing bookings are never cancelled automatically.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
      const SizedBox(height: 10),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _leaves,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LinearProgressIndicator();
          if (snap.hasError) return Text(errorText(snap.error!), style: const TextStyle(color: AppColors.danger));
          final list = snap.data!;
          if (list.isEmpty) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No upcoming leave.', style: TextStyle(color: AppColors.textMuted)),
            );
          }
          return Column(children: [
            for (final l in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.purple.withValues(alpha: 0.12),
                  child: Icon(l['startTime'] == null ? Icons.event_busy_rounded : Icons.schedule_rounded,
                      size: 16, color: AppColors.purple),
                ),
                title: Text(_period(l), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text([
                  if (l['reason'] != null) l['reason'] as String,
                  if (l['createdBy'] != null) 'added by ${l['createdBy']}',
                ].join(' · ')),
                trailing: IconButton(
                  tooltip: 'Remove',
                  onPressed: () => _delete(l),
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                ),
              ),
          ]);
        },
      ),
    ]);
  }
}

String _period(Map<String, dynamic> l) {
  final from = asDate(l['startDate'])!;
  final to = asDate(l['endDate'])!;
  final days = DateUtils.isSameDay(from, to) ? Fmt.dayShort(from) : '${Fmt.dayShort(from)} – ${Fmt.dayShort(to)}';
  if (l['startTime'] == null) return '$days · whole day';
  return '$days · ${Fmt.time((l['startTime'] as String).substring(0, 5))} – ${Fmt.time((l['endTime'] as String).substring(0, 5))}';
}

/// Adds a leave. If it covers booked appointments, lists them and asks whether to keep them or flag them for
/// reception to reschedule. Returns a success message, or null when nothing was saved.
Future<String?> showLeaveDialog(BuildContext context, {required int doctorId, String? doctorName}) async {
  final services = context.read<Services>();
  final form = GlobalKey<FormState>();
  final reason = TextEditingController();
  final start = TextEditingController(text: '13:00');
  final end = TextEditingController(text: '15:00');
  final timeRe = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
  DateTime? from = DateTime.now();
  DateTime? to;
  var partDay = false;
  String? message;

  final ok = await showFormDialog(
    context: context,
    title: doctorName == null ? 'Add leave or blocked time' : 'Leave for $doctorName',
    icon: Icons.beach_access_rounded,
    formKey: form,
    submitLabel: 'Save',
    onSubmit: () async {
      if (from == null) throw const UserMessage('Choose the first day');
      if (to != null && to!.isBefore(from!)) throw const UserMessage('The last day must be on or after the first day');
      final body = <String, dynamic>{
        'startDate': isoDate(from!),
        'endDate': isoDate(to ?? from!),
        'startTime': partDay ? '${start.text.trim()}:00' : null,
        'endTime': partDay ? '${end.text.trim()}:00' : null,
        'reason': reason.text.trim(),
        'markForReschedule': false,
      };
      final conflicts = await services.doctors.previewLeave(doctorId, body);
      if (conflicts.isNotEmpty) {
        if (!context.mounted) throw const UserMessage('Cancelled');
        final choice = await _askAboutConflicts(context, conflicts);
        if (choice == null) throw const UserMessage('Leave not saved');
        body['markForReschedule'] = choice;
      }
      await services.doctors.addLeave(doctorId, body);
      message = conflicts.isEmpty
          ? 'Leave saved. These times can no longer be booked.'
          : body['markForReschedule'] == true
              ? 'Leave saved. ${conflicts.length} appointment(s) flagged for reception to reschedule.'
              : 'Leave saved. ${conflicts.length} existing appointment(s) were kept.';
    },
    builder: (context, setState) => Form(
      key: form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormGrid(children: [
          DateField(label: 'First day *', value: from, firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 366)), onChanged: (d) => setState(() { from = d; })),
          DateField(label: 'Last day (empty = one day)', value: to, required: false, firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 732)), onChanged: (d) => setState(() { to = d; })),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: partDay,
          title: const Text('Only part of the day'),
          subtitle: const Text('e.g. block 13:00 – 15:00 for a meeting'),
          onChanged: (v) => setState(() { partDay = v; }),
        ),
        if (partDay)
          FormGrid(children: [
            AppTextField(
                controller: start,
                label: 'From (HH:mm) *',
                validator: (v) => timeRe.hasMatch(v!.trim()) ? null : 'Use HH:mm, e.g. 13:00'),
            AppTextField(
                controller: end,
                label: 'To (HH:mm) *',
                validator: (v) {
                  if (!timeRe.hasMatch(v!.trim())) return 'Use HH:mm, e.g. 15:00';
                  return v.trim().compareTo(start.text.trim()) <= 0 ? 'Must be after the start' : null;
                }),
          ]),
        const SizedBox(height: 12),
        AppTextField(controller: reason, label: 'Reason (shown to staff and patients)', validator: (v) => v!.length > 255 ? 'At most 255 characters' : null),
      ]),
    ),
  );
  return ok ? message : null;
}

/// true = flag for rescheduling, false = keep, null = go back without saving.
Future<bool?> _askAboutConflicts(BuildContext context, List<Map<String, dynamic>> conflicts) => showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: AppColors.warning),
        title: Text('${conflicts.length} booked appointment(s) in this period'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Nothing is cancelled automatically. Choose what to do with these bookings:'),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView(shrinkWrap: true, children: [
                for (final c in conflicts)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_rounded, size: 18),
                    title: Text('${c['patientName']} (${c['patientNo']})'),
                    subtitle: Text('${Fmt.dayShort(asDate(c['date'])!)} at '
                        '${Fmt.time((c['startTime'] as String).substring(0, 5))} · ${c['appointmentNo']}'),
                  ),
              ]),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
          OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep appointments')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Mark for rescheduling')),
        ],
      ),
    );

/// Opens the leave list for one doctor in a dialog (Doctors page).
Future<void> showLeaveManager(BuildContext context, {required int doctorId, required String doctorName}) => showDialog(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(doctorName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
              ]),
              const SizedBox(height: 8),
              LeaveSection(doctorId: doctorId, doctorName: doctorName),
            ]),
          ),
        ),
      ),
    );
