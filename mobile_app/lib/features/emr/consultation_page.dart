import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/back_history.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/pickers.dart';

class _RxLine {
  Medicine? medicine;
  final dosage = TextEditingController(text: '1 tablet');
  final frequency = TextEditingController(text: 'Twice daily');
  final days = TextEditingController(text: '5');
  final qty = TextEditingController(text: '10');
  final instructions = TextEditingController(text: 'After meals');
}

/// Doctor's consultation workspace: diagnosis, vitals, prescription and lab requests saved together.
class ConsultationPage extends StatefulWidget {
  const ConsultationPage({super.key, this.patientId, this.appointmentId});

  final int? patientId;
  final int? appointmentId;

  @override
  State<ConsultationPage> createState() => _ConsultationPageState();
}

class _ConsultationPageState extends State<ConsultationPage> {
  final _form = GlobalKey<FormState>();
  final _complaint = TextEditingController();
  final _symptoms = TextEditingController();
  final _diagnosis = TextEditingController();
  final _treatment = TextEditingController();
  final _notes = TextEditingController();
  final _bp = TextEditingController();
  final _pulse = TextEditingController();
  final _temp = TextEditingController();
  final _weight = TextEditingController();
  final _rxNotes = TextEditingController();
  DateTime? _followUp;
  Patient? _patient;
  bool _loadingPatient = false;
  final List<_RxLine> _rx = [];
  final Set<int> _labIds = {};
  String _labPriority = 'ROUTINE';
  late final Future<List<LabTestType>> _labTypes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    LeaveGuard.ask = _mayLeave;
    final s = context.read<Services>();
    _labTypes = s.lab.types();
    if (widget.patientId != null) {
      _loadingPatient = true;
      s.patients.get(widget.patientId!).then((p) {
        if (mounted) setState(() { _patient = p; });
      }).catchError((Object e) {
        if (mounted) showError(context, e);
      }).whenComplete(() {
        if (mounted) setState(() { _loadingPatient = false; });
      });
    }
  }

  @override
  void dispose() {
    if (LeaveGuard.ask == _mayLeave) LeaveGuard.ask = null;
    super.dispose();
  }

  Future<void> _save() async {
    if (_patient == null) {
      showError(context, const UserMessage('Select a patient first.'));
      return;
    }
    if (!_form.currentState!.validate()) {
      showError(context, const UserMessage('Some fields need attention. Check the fields marked in red.'));
      return;
    }
    for (final (i, l) in _rx.indexed) {
      if (l.medicine == null) {
        showError(context, UserMessage('Medicine ${i + 1}: pick a medicine from the list that appears while you type '
            '(or remove the line).'));
        return;
      }
    }
    setState(() { _saving = true; });
    try {
      await context.read<Services>().emr.create({
        'patientId': _patient!.id,
        'appointmentId': widget.appointmentId,
        'chiefComplaint': _complaint.text.trim(),
        'symptoms': _symptoms.text.trim(),
        'diagnosis': _diagnosis.text.trim(),
        'treatment': _treatment.text.trim(),
        'notes': _notes.text.trim(),
        'bloodPressure': _bp.text.trim(),
        'pulseRate': int.tryParse(_pulse.text.trim()),
        'temperature': double.tryParse(_temp.text.trim()),
        'weightKg': double.tryParse(_weight.text.trim()),
        'followUpDate': _followUp == null ? null : isoDate(_followUp!),
        'prescriptionNotes': _rxNotes.text.trim(),
        'prescription': [
          for (final l in _rx)
            {
              'medicineId': l.medicine!.id,
              'dosage': l.dosage.text.trim(),
              'frequency': l.frequency.text.trim(),
              'durationDays': int.parse(l.days.text.trim()),
              'quantity': int.parse(l.qty.text.trim()),
              'instructions': l.instructions.text.trim(),
            }
        ],
        'labTestTypeIds': _labIds.toList(),
        'labPriority': _labPriority,
      });
      if (!mounted) return;
      showSuccess(context, 'Consultation saved${_rx.isNotEmpty ? ' · prescription sent to pharmacy' : ''}'
          '${_labIds.isNotEmpty ? ' · ${_labIds.length} lab test(s) requested' : ''}');
      // From an appointment the doctor goes back to the day's list for the next patient; otherwise to the record.
      context.go(widget.appointmentId != null ? '/app/dashboard' : '/app/patients/${_patient!.id}');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() { _saving = false; });
    }
  }

  /// Anything typed that would be lost by leaving the page.
  bool get _dirty =>
      [_complaint, _symptoms, _diagnosis, _treatment, _notes, _bp, _pulse, _temp, _weight, _rxNotes]
          .any((c) => c.text.trim().isNotEmpty) ||
      _rx.isNotEmpty ||
      _labIds.isNotEmpty ||
      _followUp != null;

  Future<bool> _mayLeave() async =>
      !_saving &&
      (!_dirty ||
          await confirm(context,
              title: 'Discard this consultation?',
              message: 'The notes, prescription and lab requests you entered will not be saved.',
              action: 'Discard',
              danger: true));

  Future<void> _cancel() => LeaveGuard.go(context, '/app/dashboard');

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: PageBody(children: [
        PageHeader(
          title: 'Consultation',
          subtitle: widget.appointmentId != null ? 'Recording the outcome of an appointment' : 'Record diagnosis, prescription and lab requests',
          actions: [
            OutlinedButton(onPressed: _cancel, child: const Text('Cancel')),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_rounded, size: 18),
              label: const Text('Save consultation'),
            ),
          ],
        ),
        TwoPane(
          leftFlex: 3,
          rightFlex: 2,
          left: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionCard(
              title: 'Patient',
              child: _loadingPatient
                  ? const LoadingView()
                  : widget.patientId != null && _patient != null
                      ? _patientSummary(_patient!)
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          PatientPicker(onSelected: (p) => setState(() { _patient = p; })),
                          if (_patient != null) ...[const SizedBox(height: 12), _patientSummary(_patient!)],
                        ]),
            ).entrance(),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Vitals',
              child: FormGrid(columns: 4, children: [
                AppTextField(controller: _bp, label: 'BP (e.g. 120/80)', validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  return RegExp(r'^\d{2,3}/\d{2,3}$').hasMatch(v.trim()) ? null : 'Format 120/80';
                }),
                AppTextField(controller: _pulse, label: 'Pulse (bpm)', keyboardType: TextInputType.number, validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final i = int.tryParse(v);
                  return i == null || i < 20 || i > 250 ? '20 - 250' : null;
                }),
                AppTextField(controller: _temp, label: 'Temp (°C)', keyboardType: TextInputType.number, validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final d = double.tryParse(v);
                  return d == null || d < 30 || d > 45 ? '30 - 45' : null;
                }),
                AppTextField(controller: _weight, label: 'Weight (kg)', keyboardType: TextInputType.number, validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final d = double.tryParse(v);
                  return d == null || d <= 0 || d > 400 ? 'Invalid' : null;
                }),
              ]),
            ).entrance(index: 1),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Clinical notes',
              child: FormGrid(children: [
                FullWidth(AppTextField(controller: _complaint, label: 'Chief complaint', maxLines: 2)),
                FullWidth(AppTextField(controller: _symptoms, label: 'Symptoms / examination findings', maxLines: 3)),
                FullWidth(AppTextField(
                    controller: _diagnosis, label: 'Diagnosis *', maxLines: 2, validator: (v) => Validators.required(v, 'Diagnosis'))),
                FullWidth(AppTextField(controller: _treatment, label: 'Treatment plan', maxLines: 3)),
                FullWidth(AppTextField(controller: _notes, label: 'Additional notes', maxLines: 2)),
                DateField(
                  label: 'Follow-up date',
                  value: _followUp,
                  required: false,
                  firstDate: DateTime.now(),
                  onChanged: (d) => setState(() { _followUp = d; }),
                ),
              ]),
            ).entrance(index: 2),
            const SizedBox(height: 16),
            _prescription().entrance(index: 3),
          ]),
          right: Column(children: [
            _labs().entrance(index: 2),
          ]),
        ),
      ]),
    );
  }

  Widget _patientSummary(Patient p) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.primaryLight.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Avatar(p.fullName, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.fullName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('${p.patientNo} · ${p.age} yrs · ${Fmt.enumLabel(p.gender)} · ${p.bloodGroup ?? 'Blood group n/a'}',
                  style: const TextStyle(color: AppColors.textSecondary)),
              if ((p.allergies ?? '').isNotEmpty)
                Text('⚠ Allergies: ${p.allergies}', style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
              if ((p.chronicConditions ?? '').isNotEmpty)
                Text('Chronic: ${p.chronicConditions}', style: const TextStyle(color: AppColors.textSecondary)),
            ]),
          ),
          TextButton(onPressed: () => LeaveGuard.go(context, '/app/patients/${p.id}'), child: const Text('History')),
        ]),
      );

  Widget _prescription() {
    final pharmacy = context.read<Services>().pharmacy;
    return SectionCard(
      title: 'Prescription',
      trailing: TextButton.icon(
        onPressed: () => setState(() => _rx.add(_RxLine())),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add medicine'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_rx.isEmpty)
          const Text('No medicines prescribed. Use "Add medicine" to start a prescription.',
              style: TextStyle(color: AppColors.textSecondary)),
        for (final (i, line) in _rx.indexed)
          Container(
            key: ObjectKey(line),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Autocomplete<Medicine>(
                    displayStringForOption: (m) => '${m.display} (stock ${m.stockQuantity})',
                    optionsBuilder: (t) async {
                      if (t.text.trim().isEmpty) return const [];
                      return (await pharmacy.medicines(q: t.text.trim(), activeOnly: true, size: 10)).content;
                    },
                    onSelected: (m) => setState(() { line.medicine = m; }),
                    fieldViewBuilder: (context, ctrl, focus, _) => TextField(
                      controller: ctrl,
                      focusNode: focus,
                      // Editing the text after picking a medicine un-picks it, so the saved medicine always
                      // matches what is shown.
                      onChanged: (text) {
                        final m = line.medicine;
                        if (m != null && text != '${m.display} (stock ${m.stockQuantity})') {
                          setState(() { line.medicine = null; });
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'Medicine ${i + 1}',
                        prefixIcon: const Icon(Icons.medication_rounded, size: 20),
                        helperText: line.medicine == null ? 'Type to search inventory' : 'Unit price ${Fmt.money(line.medicine!.unitPrice)}',
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () => setState(() => _rx.remove(line)),
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                ),
              ]),
              const SizedBox(height: 10),
              FormGrid(columns: 4, children: [
                AppTextField(controller: line.dosage, label: 'Dosage', validator: (v) => Validators.required(v, 'Dosage')),
                AppTextField(controller: line.frequency, label: 'Frequency', validator: (v) => Validators.required(v, 'Frequency')),
                AppTextField(controller: line.days, label: 'Days', keyboardType: TextInputType.number, validator: Validators.positiveInt),
                AppTextField(controller: line.qty, label: 'Quantity', keyboardType: TextInputType.number, validator: Validators.positiveInt),
                FullWidth(AppTextField(controller: line.instructions, label: 'Instructions')),
              ]),
            ]),
          ),
        if (_rx.isNotEmpty) AppTextField(controller: _rxNotes, label: 'Notes for pharmacist'),
      ]),
    );
  }

  Widget _labs() => SectionCard(
        title: 'Laboratory requests',
        child: AsyncView<List<LabTestType>>(
          future: _labTypes,
          builder: (context, types) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in types.where((t) => t.active))
                FilterChip(
                  label: Text(t.name),
                  tooltip: '${t.category ?? ''} · ${Fmt.money(t.price)}',
                  selected: _labIds.contains(t.id),
                  selectedColor: AppColors.accentLight,
                  checkmarkColor: AppColors.primary,
                  onSelected: (v) => setState(() => v ? _labIds.add(t.id) : _labIds.remove(t.id)),
                ),
            ]),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'ROUTINE', label: Text('Routine'), icon: Icon(Icons.schedule_rounded)),
                ButtonSegment(value: 'URGENT', label: Text('Urgent'), icon: Icon(Icons.priority_high_rounded)),
              ],
              selected: {_labPriority},
              onSelectionChanged: (s) => setState(() { _labPriority = s.first; }),
            ),
            const SizedBox(height: 10),
            Text(_labIds.isEmpty ? 'No tests selected' : '${_labIds.length} test(s) will be sent to the laboratory',
                style: const TextStyle(color: AppColors.textSecondary)),
          ]),
        ),
      );
}
