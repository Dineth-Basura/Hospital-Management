import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/pickers.dart';

/// Shows a doctor's availability for a date as time slots. Each unavailable slot says why (booked, passed,
/// doctor on leave). When nothing can be booked the reason is shown with a button to the next free day, and with
/// [autoJump] the picker moves to that day by itself (used until the user picks a date).
class SlotPicker extends StatefulWidget {
  const SlotPicker({super.key, required this.doctorId, required this.date, required this.selected, required this.onSelected,
      this.loader, this.onDateChange, this.autoJump = false});

  final int? doctorId;
  final DateTime? date;
  final String? selected;
  final ValueChanged<String> onSelected;

  /// Loads the day's availability; defaults to the staff doctor API. The patient portal passes its own endpoint.
  final Future<Map<String, dynamic>> Function(int doctorId, DateTime date)? loader;
  final ValueChanged<DateTime>? onDateChange;
  final bool autoJump;

  @override
  State<SlotPicker> createState() => _SlotPickerState();
}

class _SlotPickerState extends State<SlotPicker> {
  Future<Map<String, dynamic>>? _day;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SlotPicker old) {
    super.didUpdateWidget(old);
    if (old.doctorId != widget.doctorId || old.date != widget.date) _load();
  }

  void _load() {
    if (widget.doctorId == null || widget.date == null) {
      _day = null;
      return;
    }
    final f = widget.loader != null
        ? widget.loader!(widget.doctorId!, widget.date!)
        : context.read<Services>().doctors.availability(widget.doctorId!, widget.date!);
    _day = f;
    if (widget.autoJump && widget.onDateChange != null) {
      f.then((d) {
        final next = asDate(d['nextAvailable']);
        final free = (d['slots'] as List).any((s) => s['available'] == true);
        if (!free && next != null && mounted && _day == f) widget.onDateChange!(next);
      }, onError: (_) {});
    }
  }

  static const _reasonLabel = {'BOOKED': 'Booked', 'PASSED': 'Time passed', 'ON_LEAVE': 'Doctor on leave'};

  @override
  Widget build(BuildContext context) {
    if (_day == null) {
      return const Text('Choose a doctor and date to see available times.', style: TextStyle(color: AppColors.textSecondary));
    }
    return FutureBuilder<Map<String, dynamic>>(
      future: _day,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator());
        }
        if (snap.hasError) return Text(errorText(snap.error!), style: const TextStyle(color: AppColors.danger));
        final d = snap.data!;
        final slots = (d['slots'] as List).cast<Map<String, dynamic>>();
        final message = d['message'] as String?;
        final next = asDate(d['nextAvailable']);
        final free = slots.where((s) => s['available'] == true).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (message != null)
            _Notice(
              message: message,
              onLeave: d['onLeave'] == true,
              next: next,
              onNext: next == null || widget.onDateChange == null ? null : () => widget.onDateChange!(next),
            ),
          if (slots.isNotEmpty) ...[
            if (message != null) const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('$free of ${slots.length} slots free',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
              const _Legend(color: AppColors.primary, label: 'Free'),
              const _Legend(color: AppColors.warning, label: 'Booked'),
              const _Legend(color: AppColors.textMuted, label: 'Passed'),
              const _Legend(color: AppColors.purple, label: 'On leave'),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in slots)
                Builder(builder: (context) {
                  final start = (s['start'] as String).substring(0, 5);
                  final available = s['available'] == true;
                  final reason = s['reason'] as String?;
                  final color = switch (reason) {
                    'BOOKED' => AppColors.warning,
                    'ON_LEAVE' => AppColors.purple,
                    'PASSED' => AppColors.textMuted,
                    _ => AppColors.textPrimary,
                  };
                  final chip = ChoiceChip(
                    label: Text(Fmt.time(start)),
                    selected: widget.selected == start,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(
                      color: widget.selected == start ? Colors.white : color,
                      decoration: reason == 'BOOKED' ? TextDecoration.lineThrough : null,
                    ),
                    onSelected: available ? (_) => widget.onSelected(start) : null,
                  );
                  return available ? chip : Tooltip(message: _reasonLabel[reason] ?? 'Not available', child: chip);
                }),
            ]),
          ],
        ]);
      },
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, required this.onLeave, this.next, this.onNext});

  final String message;
  final bool onLeave;
  final DateTime? next;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final color = onLeave ? AppColors.purple : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25))),
      child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Icon(onLeave ? Icons.beach_access_rounded : Icons.event_busy_rounded, color: color, size: 20),
        Text(message, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        if (next != null && onNext != null)
          TextButton.icon(
            onPressed: onNext,
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            label: Text('Next available: ${Fmt.dayShort(next!)}'),
          )
        else if (next == null)
          const Text('No free time in the next 60 days.', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ]);
}

/// The next two weeks for one doctor: which days are open, full, on leave or not a consulting day.
class DayStrip extends StatefulWidget {
  const DayStrip({super.key, required this.doctorId, required this.selected, required this.onSelected, this.loader});

  final int? doctorId;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelected;
  final Future<List<Map<String, dynamic>>> Function(int doctorId, DateTime from)? loader;

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> {
  Future<List<Map<String, dynamic>>>? _days;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DayStrip old) {
    super.didUpdateWidget(old);
    if (old.doctorId != widget.doctorId) _load();
  }

  void _load() {
    final id = widget.doctorId;
    if (id == null) {
      _days = null;
      return;
    }
    final today = DateTime.now();
    _days = widget.loader != null
        ? widget.loader!(id, today)
        : context.read<Services>().doctors.calendar(id, today);
  }

  @override
  Widget build(BuildContext context) {
    if (_days == null) return const SizedBox.shrink();
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _days,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox(height: 64);
        final days = snap.data!;
        return SizedBox(
          height: 68,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: days.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final d = days[i];
              final date = asDate(d['date'])!;
              final status = d['status'] as String;
              final open = status == 'AVAILABLE';
              final sel = widget.selected != null && DateUtils.isSameDay(widget.selected, date);
              final (label, color) = switch (status) {
                'AVAILABLE' => ('${d['free']} free', AppColors.success),
                'FULL' => ('Full', AppColors.warning),
                'LEAVE' => ('Leave', AppColors.purple),
                'PASSED' => ('Over', AppColors.textMuted),
                _ => ('Off', AppColors.textMuted),
              };
              final tip = switch (status) {
                'LEAVE' => 'Doctor on leave${d['note'] == null ? '' : ' (${d['note']})'}',
                'OFF' => 'Doctor not available on this day',
                'FULL' => 'All slots booked',
                'PASSED' => 'Consulting hours are over',
                _ => '${d['free']} slots free',
              };
              return Tooltip(
                message: tip,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => widget.onSelected(date),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 64,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: sel ? AppColors.primary : (open ? AppColors.surface : AppColors.background),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: sel ? AppColors.primary : AppColors.border),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(DateFormat('EEE').format(date),
                          style: TextStyle(fontSize: 11, color: sel ? Colors.white70 : AppColors.textSecondary)),
                      Text('${date.day}',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: sel ? Colors.white : (open ? AppColors.textPrimary : AppColors.textMuted))),
                      Text(label,
                          maxLines: 1,
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: sel ? Colors.white : color)),
                    ]),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

Future<bool> showBookingDialog(BuildContext context, {Patient? patient}) async {
  final form = GlobalKey<FormState>();
  final services = context.read<Services>();
  final reason = TextEditingController();
  final doctors = await services.doctors.allActive().catchError((Object e) {
    if (context.mounted) showError(context, e);
    return <Doctor>[];
  });
  if (!context.mounted) return false;
  Patient? selectedPatient = patient;
  Doctor? doctor;
  DateTime? date = DateTime.now();
  var datePicked = false;
  String? slot;
  String type = 'CONSULTATION';
  return showFormDialog(
    context: context,
    title: 'Book appointment',
    icon: Icons.event_available_rounded,
    width: 680,
    formKey: form,
    submitLabel: 'Confirm booking',
    onSubmit: () async {
      if (slot == null) throw const UserMessage('Select a time slot');
      await services.appointments.book({
        'patientId': selectedPatient!.id,
        'doctorId': doctor!.id,
        'date': isoDate(date!),
        'startTime': slot,
        'type': type,
        'reason': reason.text.trim(),
      });
    },
    builder: (context, setState) => Form(
      key: form,
      child: FormGrid(children: [
        FullWidth(PatientPicker(initial: patient, onSelected: (p) => setState(() { selectedPatient = p; }))),
        AppDropdown<Doctor>(
          label: 'Doctor *',
          value: doctor,
          items: doctors,
          itemLabel: (d) => '${d.fullName} · ${d.specialization}',
          validator: (v) => v == null ? 'Select a doctor' : null,
          onChanged: (d) => setState(() {
            doctor = d;
            slot = null;
            if (!datePicked) date = DateTime.now();
          }),
        ),
        DateField(
          label: 'Date *',
          value: date,
          firstDate: DateTime.now(),
          lastDate: DateTime.now().add(const Duration(days: 180)),
          onChanged: (d) => setState(() {
            date = d;
            datePicked = true;
            slot = null;
          }),
        ),
        if (doctor != null)
          FullWidth(DayStrip(
            doctorId: doctor!.id,
            selected: date,
            onSelected: (d) => setState(() {
              date = d;
              datePicked = true;
              slot = null;
            }),
          )),
        FullWidth(SlotPicker(
          doctorId: doctor?.id,
          date: date,
          selected: slot,
          autoJump: !datePicked,
          onDateChange: (d) => setState(() {
            date = d;
            slot = null;
          }),
          onSelected: (s) => setState(() { slot = s; }),
        )),
        AppDropdown<String>(
          label: 'Type',
          value: type,
          items: const ['CONSULTATION', 'FOLLOW_UP', 'CHECK_UP', 'EMERGENCY'],
          onChanged: (v) => setState(() { type = v ?? 'CONSULTATION'; }),
        ),
        if (doctor != null)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Consultation fee'),
            child: Text(Fmt.money(doctor!.consultationFee), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        FullWidth(AppTextField(controller: reason, label: 'Reason for visit', maxLines: 2)),
      ]),
    ),
  );
}

/// Moves an appointment to another time. With [changeDoctor] reception may also give it to another doctor, used when
/// the doctor did not answer the request.
Future<bool> showRescheduleDialog(BuildContext context, Appointment a, {bool changeDoctor = false}) async {
  final services = context.read<Services>();
  var doctors = const <Doctor>[];
  if (changeDoctor) {
    try {
      doctors = await services.doctors.allActive();
    } catch (e) {
      if (context.mounted) showError(context, e);
      return false;
    }
    if (!context.mounted) return false;
  }
  var doctorId = a.doctorId;
  DateTime? date = a.date.isBefore(DateTime.now()) ? DateTime.now() : a.date;
  String? slot;
  return showFormDialog(
    context: context,
    title: changeDoctor ? 'Move ${a.appointmentNo}' : 'Reschedule ${a.appointmentNo}',
    icon: Icons.edit_calendar_rounded,
    submitLabel: changeDoctor ? 'Move' : 'Reschedule',
    onSubmit: () async {
      if (slot == null) throw const UserMessage('Select a new time slot');
      await services.appointments.reschedule(a.id, date!, slot!, doctorId: doctorId == a.doctorId ? null : doctorId);
    },
    builder: (context, setState) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${a.patientName} with ${a.doctorName}', style: const TextStyle(fontWeight: FontWeight.w700)),
      Text('Currently ${Fmt.date(a.date)} at ${Fmt.time(a.startTime)}', style: const TextStyle(color: AppColors.textSecondary)),
      const SizedBox(height: 16),
      if (doctors.isNotEmpty) ...[
        AppDropdown<int>(
          label: 'Doctor',
          value: doctorId,
          items: [for (final d in doctors) d.id, if (!doctors.any((d) => d.id == a.doctorId)) a.doctorId],
          itemLabel: (id) {
            final d = doctors.where((d) => d.id == id).firstOrNull;
            return d == null ? a.doctorName : '${d.fullName} · ${d.specialization}';
          },
          onChanged: (id) => setState(() {
            doctorId = id ?? doctorId;
            slot = null;
          }),
        ),
        const SizedBox(height: 14),
      ],
      DateField(
        label: 'New date',
        value: date,
        firstDate: DateTime.now(),
        onChanged: (d) => setState(() {
          date = d;
          slot = null;
        }),
      ),
      const SizedBox(height: 14),
      DayStrip(key: ValueKey(doctorId), doctorId: doctorId, selected: date, onSelected: (d) => setState(() {
        date = d;
        slot = null;
      })),
      const SizedBox(height: 12),
      SlotPicker(
        doctorId: doctorId,
        date: date,
        selected: slot,
        onDateChange: (d) => setState(() {
          date = d;
          slot = null;
        }),
        onSelected: (s) => setState(() { slot = s; }),
      ),
    ]),
  );
}
