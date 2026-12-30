import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pdf_documents.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';

/// Requested → Sample collected → Completed, with when and by whom. Wraps on narrow screens.
class LabTimeline extends StatelessWidget {
  const LabTimeline({super.key, required this.test, this.showPeople = true});

  final LabTest test;

  /// Staff see who collected / reported; patients see the ordering doctor and the lab staff on the report.
  final bool showPeople;

  @override
  Widget build(BuildContext context) {
    final t = test;
    final cancelled = t.status == 'CANCELLED';
    final steps = [
      ('Requested', t.requestedAt, 'by ${t.doctorName}', true),
      ('Sample collected', t.sampleCollectedAt,
          showPeople && t.sampleCollectedBy != null ? 'by ${t.sampleCollectedBy}' : (t.sampleId == null ? null : 'Sample ${t.sampleId}'),
          t.sampleCollectedAt != null),
      ('Completed', t.completedAt, showPeople && t.performedBy != null ? 'by ${t.performedBy}' : null, t.status == 'COMPLETED'),
    ];
    return Wrap(spacing: 6, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (final (i, s) in steps.indexed) ...[
        if (i > 0)
          Icon(Icons.chevron_right_rounded, size: 18, color: s.$4 ? AppColors.success : AppColors.border),
        _Step(label: s.$1, when: s.$2, who: s.$3, done: s.$4),
      ],
      if (cancelled) const StatusChip('CANCELLED'),
    ]);
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.label, required this.when, required this.who, required this.done});

  final String label;
  final DateTime? when;
  final String? who;
  final bool done;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
            size: 18, color: done ? AppColors.success : AppColors.textMuted),
        const SizedBox(width: 6),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12,
              color: done ? AppColors.textPrimary : AppColors.textMuted)),
          if (done && when != null)
            Text('${Fmt.dateTime(when)}${who == null ? '' : '\n$who'}',
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          if (!done) const Text('Waiting', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
        ]),
      ]);
}

/// The result box: value with unit, reference range and abnormal flag.
class LabResultBox extends StatelessWidget {
  const LabResultBox({super.key, required this.test});

  final LabTest test;

  @override
  Widget build(BuildContext context) {
    final t = test;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.abnormal ? AppColors.danger.withValues(alpha: 0.06) : AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${t.resultValue ?? '-'} ${t.unit ?? ''}',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: t.abnormal ? AppColors.danger : AppColors.textPrimary)),
          ),
          StatusChip(t.abnormal ? 'ABNORMAL' : 'NORMAL'),
        ]),
        if (t.normalRange != null) Text('Reference range: ${t.normalRange} ${t.unit ?? ''}', style: const TextStyle(color: AppColors.textSecondary)),
        if ((t.resultNotes ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Lab comments: ${t.resultNotes}', style: const TextStyle(fontSize: 13)),
        ],
        if ((t.doctorComment ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text("Doctor's comment: ${t.doctorComment}", style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ]),
    );
  }
}

bool _canReview(BuildContext context, LabTest t) {
  final u = context.read<AuthState>().user!;
  if (t.status != 'COMPLETED') return false;
  return u.role == Role.admin || (u.role == Role.doctor && u.doctorId == t.doctorId);
}

/// Full details of one request for staff: who ordered it and from which visit, progress, result and actions.
/// Returns true when something changed (e.g. the result was reviewed).
Future<bool> showLabTestDetails(BuildContext context, LabTest test) async {
  var changed = false;
  var t = test;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.testName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    Text('${t.requestNo} · ${t.category ?? ''} · ${t.sampleType ?? ''}',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  ]),
                ),
                if (t.priority == 'URGENT') const StatusChip('URGENT'),
                const SizedBox(width: 6),
                StatusChip(t.status),
                IconButton(onPressed: () => Navigator.pop(dialogContext), icon: const Icon(Icons.close_rounded)),
              ]),
              const SizedBox(height: 12),
              InfoRow('Patient', '${t.patientName} (${t.patientNo})'),
              InfoRow('Ordered by', t.orderedBy),
              InfoRow('From visit', t.visitDate == null ? 'Ordered outside a consultation' : Fmt.date(t.visitDate)),
              if ((t.clinicalNotes ?? '').isNotEmpty) InfoRow('Clinical note', t.clinicalNotes),
              const SizedBox(height: 14),
              LabTimeline(test: t),
              if (t.status == 'COMPLETED') ...[
                const SizedBox(height: 14),
                LabResultBox(test: t),
                const SizedBox(height: 8),
                Text(
                  t.reviewed ? 'Reviewed by ${t.reviewedBy ?? 'the doctor'} on ${Fmt.dateTime(t.reviewedAt)}' : 'Not reviewed by the ordering doctor yet',
                  style: TextStyle(fontSize: 12, color: t.reviewed ? AppColors.success : AppColors.warning, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 18),
              Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.end, children: [
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    context.go('/app/patients/${t.patientId}');
                  },
                  icon: const Icon(Icons.person_rounded, size: 18),
                  label: const Text('Patient record'),
                ),
                if (t.status == 'COMPLETED')
                  OutlinedButton.icon(
                    onPressed: () => PdfDocuments.printDoc('lab-${t.requestNo}', (f) => PdfDocuments.labReport(t, f)),
                    icon: const Icon(Icons.print_rounded, size: 18),
                    label: const Text('Print report'),
                  ),
                if (_canReview(context, t))
                  FilledButton.icon(
                    onPressed: () async {
                      final updated = await showReviewDialog(dialogContext, t);
                      if (updated != null) {
                        changed = true;
                        setState(() { t = updated; });
                      }
                    },
                    icon: const Icon(Icons.fact_check_rounded, size: 18),
                    label: Text(t.reviewed ? 'Edit comment' : 'Mark reviewed'),
                  ),
              ]),
            ]),
          ),
        ),
      ),
    ),
  );
  return changed;
}

/// The ordering doctor marks a result as reviewed, with an optional interpretation the patient also sees.
Future<LabTest?> showReviewDialog(BuildContext context, LabTest t) async {
  final comment = TextEditingController(text: t.doctorComment);
  LabTest? updated;
  final ok = await showFormDialog(
    context: context,
    title: 'Review result',
    icon: Icons.fact_check_rounded,
    submitLabel: 'Mark reviewed',
    onSubmit: () async {
      updated = await context.read<Services>().lab.review(t.id, comment.text.trim().isEmpty ? null : comment.text.trim());
    },
    builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${t.testName} · ${t.patientName}', style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      LabResultBox(test: t),
      const SizedBox(height: 14),
      AppTextField(
        controller: comment,
        label: 'Comment / interpretation (optional, shown on the report)',
        maxLines: 3,
        validator: (v) => v!.length > 2000 ? 'At most 2000 characters' : null,
      ),
    ]),
  );
  if (ok && context.mounted) showSuccess(context, 'Result marked as reviewed');
  return ok ? updated : null;
}

/// Orders one or more lab tests for a patient at any time (not only during a consultation).
/// Doctors order as themselves; an admin chooses the requesting doctor.
Future<bool> showOrderLabDialog(BuildContext context, {required int patientId, required String patientName, int? medicalRecordId}) async {
  final services = context.read<Services>();
  final user = context.read<AuthState>().user!;
  List<LabTestType> types;
  List<Doctor> doctors = [];
  try {
    types = (await services.lab.types()).where((t) => t.active).toList();
    if (user.role != Role.doctor) doctors = await services.doctors.allActive();
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
  if (!context.mounted) return false;
  final selected = <int>{};
  final notes = TextEditingController();
  var priority = 'ROUTINE';
  var filter = '';
  Doctor? doctor;
  final ok = await showFormDialog(
    context: context,
    title: 'Order lab test',
    icon: Icons.biotech_rounded,
    width: 640,
    submitLabel: 'Send to laboratory',
    onSubmit: () async {
      if (selected.isEmpty) throw const UserMessage('Choose at least one test');
      if (user.role != Role.doctor && doctor == null) throw const UserMessage('Choose the requesting doctor');
      await services.lab.request({
        'patientId': patientId,
        'testTypeIds': selected.toList(),
        'priority': priority,
        'clinicalNotes': notes.text.trim().isEmpty ? null : notes.text.trim(),
        'medicalRecordId': medicalRecordId,
      }, doctorId: doctor?.id);
    },
    builder: (context, setState) {
      final shown = types
          .where((t) => filter.isEmpty || '${t.name} ${t.code} ${t.category ?? ''}'.toLowerCase().contains(filter.toLowerCase()))
          .toList();
      final total = types.where((t) => selected.contains(t.id)).fold<double>(0, (a, t) => a + t.price);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('For $patientName', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (user.role != Role.doctor) ...[
          AppDropdown<Doctor>(
            label: 'Requesting doctor *',
            value: doctor,
            items: doctors,
            itemLabel: (d) => '${d.fullName} · ${d.specialization}',
            onChanged: (d) => setState(() { doctor = d; }),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Find a test'),
          onChanged: (v) => setState(() { filter = v.trim(); }),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in shown)
                FilterChip(
                  label: Text(t.name),
                  tooltip: '${t.category ?? ''} · ${t.sampleType ?? ''} · ${Fmt.money(t.price)}',
                  selected: selected.contains(t.id),
                  selectedColor: AppColors.accentLight,
                  checkmarkColor: AppColors.primary,
                  onSelected: (v) => setState(() => v ? selected.add(t.id) : selected.remove(t.id)),
                ),
              if (shown.isEmpty) const Text('No test matches', style: TextStyle(color: AppColors.textMuted)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'ROUTINE', label: Text('Routine'), icon: Icon(Icons.schedule_rounded)),
            ButtonSegment(value: 'URGENT', label: Text('Urgent'), icon: Icon(Icons.priority_high_rounded)),
          ],
          selected: {priority},
          onSelectionChanged: (s) => setState(() { priority = s.first; }),
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: notes,
          label: 'Clinical note for the lab (optional)',
          maxLines: 2,
          validator: (v) => v!.length > 1000 ? 'At most 1000 characters' : null,
        ),
        const SizedBox(height: 8),
        Text(selected.isEmpty ? 'No tests selected' : '${selected.length} test(s) · ${Fmt.money(total)}',
            style: const TextStyle(color: AppColors.textSecondary)),
      ]);
    },
  );
  if (ok && context.mounted) showSuccess(context, 'Lab request sent. The laboratory and nurses can now collect the sample.');
  return ok;
}
