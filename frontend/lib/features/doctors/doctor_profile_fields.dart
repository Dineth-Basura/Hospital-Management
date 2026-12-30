import 'package:flutter/material.dart';

import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../widgets/form_fields.dart';

/// Professional details that make a doctor bookable (used by Users > Create user and by
/// "Complete profile" for doctor logins that were created without one).
class DoctorProfileInput {
  final specialization = TextEditingController();
  final qualifications = TextEditingController();
  final licenseNo = TextEditingController();
  final fee = TextEditingController();
  final experience = TextEditingController();
  int? departmentId;

  /// Form fields for a [FormGrid]; [setState] is the dialog's state setter.
  List<Widget> fields(List<Department> departments, StateSetter setState) => [
        AppTextField(
            controller: specialization,
            label: 'Specialization *',
            hint: 'e.g. Cardiologist',
            validator: (v) => Validators.required(v, 'Specialization')),
        AppTextField(controller: qualifications, label: 'Qualifications', hint: 'e.g. MBBS, MD'),
        AppTextField(
            controller: licenseNo, label: 'Medical license no *', validator: (v) => Validators.required(v, 'License number')),
        AppDropdown<int?>(
          label: 'Department',
          value: departmentId,
          items: [null, ...departments.map((e) => e.id)],
          itemLabel: (id) => id == null ? 'Unassigned' : departments.firstWhere((e) => e.id == id).name,
          onChanged: (v) => setState(() { departmentId = v; }),
        ),
        AppTextField(
            controller: fee,
            label: 'Consultation fee (LKR) *',
            keyboardType: TextInputType.number,
            validator: (v) => Validators.money(v)),
        AppTextField(
          controller: experience,
          label: 'Years of experience',
          keyboardType: TextInputType.number,
          validator: (v) {
            if (v == null || v.trim().isEmpty) return null;
            final n = int.tryParse(v.trim());
            return n == null || n < 0 || n > 70 ? 'Enter 0 to 70' : null;
          },
        ),
      ];

  Map<String, dynamic> toJson() => {
        'specialization': specialization.text.trim(),
        'qualifications': qualifications.text.trim().isEmpty ? null : qualifications.text.trim(),
        'licenseNo': licenseNo.text.trim(),
        'departmentId': departmentId,
        'consultationFee': double.parse(fee.text.trim()),
        'experienceYears': int.tryParse(experience.text.trim()),
      };
}
