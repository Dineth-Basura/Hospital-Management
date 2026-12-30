import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pdf_documents.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';

/// Lets the doctor who wrote a record correct it. The record is then marked as edited.
Future<bool> showEditRecordDialog(BuildContext context, MedicalRecord r) {
  final form = GlobalKey<FormState>();
  final complaint = TextEditingController(text: r.chiefComplaint);
  final symptoms = TextEditingController(text: r.symptoms);
  final diagnosis = TextEditingController(text: r.diagnosis);
  final treatment = TextEditingController(text: r.treatment);
  final notes = TextEditingController(text: r.notes);
  DateTime? followUp = r.followUpDate == null ? null : DateTime.parse(r.followUpDate!);
  String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
  return showFormDialog(
    context: context,
    title: 'Correct this record',
    formKey: form,
    submitLabel: 'Save correction',
    onSubmit: () => context.read<Services>().emr.update(r.id, {
      'chiefComplaint': text(complaint),
      'symptoms': text(symptoms),
      'diagnosis': diagnosis.text.trim(),
      'treatment': text(treatment),
      'notes': text(notes),
      'bloodPressure': r.bloodPressure,
      'pulseRate': r.pulseRate,
      'temperature': r.temperature,
      'weightKg': r.weightKg,
      'followUpDate': followUp == null ? null : isoDate(followUp!),
    }),
    builder: (context, setState) => Form(
      key: form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${r.patientName} · visit on ${Fmt.date(r.visitDate)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        const Text('The record is marked as edited. Prescriptions are not changed here.',
            style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        AppTextField(controller: complaint, label: 'Chief complaint'),
        const SizedBox(height: 12),
        AppTextField(controller: symptoms, label: 'Symptoms', maxLines: 2),
        const SizedBox(height: 12),
        AppTextField(controller: diagnosis, label: 'Diagnosis *', maxLines: 2, validator: (v) => Validators.required(v, 'Diagnosis')),
        const SizedBox(height: 12),
        AppTextField(controller: treatment, label: 'Treatment', maxLines: 2),
        const SizedBox(height: 12),
        AppTextField(controller: notes, label: 'Notes', maxLines: 3),
        const SizedBox(height: 12),
        DateField(
            label: 'Follow-up date',
            value: followUp,
            required: false,
            firstDate: DateTime.now().subtract(const Duration(days: 365)),
            onChanged: (d) => setState(() { followUp = d; })),
      ]),
    ),
  );
}

/// Expandable view of one consultation with its prescriptions.
class RecordCard extends StatelessWidget {
  const RecordCard({super.key, required this.record, this.showPatient = false, this.onEdited});

  final MedicalRecord record;
  final bool showPatient;

  /// Called after the record was corrected so the list can reload.
  final VoidCallback? onEdited;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final mine = onEdited != null && context.read<AuthState>().user?.doctorId == r.doctorId;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(14)),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.medical_information_rounded, color: AppColors.primary),
          ),
          title: Text(r.diagnosis, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${Fmt.date(r.visitDate)} · ${r.doctorName}${showPatient ? ' · ${r.patientName} (${r.patientNo})' : ''}'
              '${r.editedAt == null ? '' : ' · edited ${Fmt.date(r.editedAt)}'}'),
          trailing: IconButton(
            tooltip: 'Print medical report',
            icon: const Icon(Icons.print_rounded),
            onPressed: () => PdfDocuments.printDoc('medical-report-${r.id}', (f) => PdfDocuments.medicalReport(r, f)),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(spacing: 10, runSpacing: 8, children: [
              if (r.bloodPressure != null) _vital(Icons.favorite_rounded, 'BP ${r.bloodPressure}'),
              if (r.pulseRate != null) _vital(Icons.monitor_heart_rounded, '${r.pulseRate} bpm'),
              if (r.temperature != null) _vital(Icons.thermostat_rounded, '${r.temperature} °C'),
              if (r.weightKg != null) _vital(Icons.monitor_weight_rounded, '${r.weightKg} kg'),
            ]),
            const SizedBox(height: 8),
            InfoRow('Chief complaint', r.chiefComplaint),
            InfoRow('Symptoms', r.symptoms),
            InfoRow('Diagnosis', r.diagnosis),
            InfoRow('Treatment', r.treatment),
            InfoRow('Notes', r.notes),
            InfoRow('Follow-up', r.followUpDate),
            if (mine)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () async {
                    if (await showEditRecordDialog(context, r) && context.mounted) {
                      showSuccess(context, 'Record corrected');
                      onEdited!();
                    }
                  },
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text('Correct this record'),
                ),
              ),
            for (final rx in r.prescriptions) ...[
              const SizedBox(height: 10),
              Row(children: [
                Text('Prescription ${rx.prescriptionNo}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(width: 10),
                StatusChip(rx.status),
              ]),
              const SizedBox(height: 6),
              for (final i in rx.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    const Icon(Icons.medication_rounded, size: 16, color: AppColors.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('${i.medicineName} ${i.strength ?? ''} — ${i.dosage}, ${i.frequency}, ${i.durationDays} days '
                          '(qty ${i.quantity})${i.instructions != null && i.instructions!.isNotEmpty ? ' · ${i.instructions}' : ''}'),
                    ),
                  ]),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _vital(IconData icon, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: AppColors.danger),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
        ]),
      );
}

class LabResultCard extends StatelessWidget {
  const LabResultCard({super.key, required this.test, this.onTap});

  final LabTest test;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = test;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        leading: Icon(Icons.biotech_rounded, color: t.abnormal ? AppColors.danger : AppColors.purple),
        title: Text('${t.testName} · ${t.requestNo}', style: const TextStyle(fontWeight: FontWeight.w700)),
        onTap: onTap,
        subtitle: Text(t.status == 'COMPLETED'
            ? 'Result: ${t.resultValue} ${t.unit ?? ''} (ref ${t.normalRange ?? '-'})${t.abnormal ? ' · ABNORMAL' : ''}\n'
                'Ordered by ${t.orderedBy}${t.reviewed ? ' · reviewed' : ' · not reviewed yet'}'
                '${(t.doctorComment ?? '').isNotEmpty ? '\nDoctor: ${t.doctorComment}' : ''}'
            : 'Requested ${Fmt.dateTime(t.requestedAt)} by ${t.orderedBy}${t.priority == 'URGENT' ? ' · URGENT' : ''}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          StatusChip(t.status),
          if (t.status == 'COMPLETED')
            IconButton(
              tooltip: 'Print report',
              icon: const Icon(Icons.print_rounded),
              onPressed: () => PdfDocuments.printDoc('lab-${t.requestNo}', (f) => PdfDocuments.labReport(t, f)),
            ),
        ]),
      ),
    );
  }
}
