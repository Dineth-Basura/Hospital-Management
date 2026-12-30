import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';

/// Register or edit a patient. Returns the saved patient, or null if cancelled.
Future<Patient?> showPatientForm(BuildContext context, {Patient? patient}) async {
  final form = GlobalKey<FormState>();
  final first = TextEditingController(text: patient?.firstName);
  final last = TextEditingController(text: patient?.lastName);
  final nid = TextEditingController(text: patient?.nationalId);
  final phone = TextEditingController(text: patient?.phone);
  final email = TextEditingController(text: patient?.email);
  final address = TextEditingController(text: patient?.address);
  final ecName = TextEditingController(text: patient?.emergencyContactName);
  final ecPhone = TextEditingController(text: patient?.emergencyContactPhone);
  final allergies = TextEditingController(text: patient?.allergies);
  final chronic = TextEditingController(text: patient?.chronicConditions);
  DateTime? dob = patient?.dateOfBirth;
  String? gender = patient?.gender;
  String? blood = patient?.bloodGroup;
  Patient? saved;
  final service = context.read<Services>().patients;

  final ok = await showFormDialog(
    context: context,
    title: patient == null ? 'Register patient' : 'Edit patient',
    icon: Icons.person_add_alt_1_rounded,
    width: 720,
    formKey: form,
    submitLabel: patient == null ? 'Register' : 'Save changes',
    onSubmit: () async {
      saved = await service.save(patient?.id, {
        'firstName': first.text.trim(),
        'lastName': last.text.trim(),
        'dateOfBirth': isoDate(dob!),
        'gender': gender,
        'nationalId': nid.text.trim(),
        'phone': phone.text.trim(),
        'email': email.text.trim(),
        'address': address.text.trim(),
        'bloodGroup': blood ?? '',
        'emergencyContactName': ecName.text.trim(),
        'emergencyContactPhone': ecPhone.text.trim(),
        'allergies': allergies.text.trim(),
        'chronicConditions': chronic.text.trim(),
      });
    },
    builder: (context, setState) => Form(
      key: form,
      child: FormGrid(children: [
        AppTextField(controller: first, label: 'First name *', validator: (v) => Validators.required(v, 'First name')),
        AppTextField(controller: last, label: 'Last name *', validator: (v) => Validators.required(v, 'Last name')),
        DateField(
            label: 'Date of birth *', value: dob, birthDate: true, onChanged: (d) => setState(() { dob = d; })),
        AppDropdown<String>(
          label: 'Gender *',
          value: gender,
          items: const ['MALE', 'FEMALE', 'OTHER'],
          validator: (v) => v == null ? 'Gender is required' : null,
          onChanged: (v) => setState(() { gender = v; }),
        ),
        AppTextField(controller: nid, label: 'National ID (NIC)'),
        AppDropdown<String>(
          label: 'Blood group',
          value: blood,
          items: const ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'],
          itemLabel: (v) => v,
          onChanged: (v) => setState(() { blood = v; }),
        ),
        AppTextField(controller: phone, label: 'Phone *', validator: Validators.phone, keyboardType: TextInputType.phone),
        AppTextField(controller: email, label: 'Email', validator: Validators.email, keyboardType: TextInputType.emailAddress),
        FullWidth(AppTextField(controller: address, label: 'Address')),
        AppTextField(controller: ecName, label: 'Emergency contact name'),
        AppTextField(
            controller: ecPhone, label: 'Emergency contact phone', validator: (v) => Validators.phone(v, required: false)),
        FullWidth(AppTextField(controller: allergies, label: 'Allergies', maxLines: 2)),
        FullWidth(AppTextField(controller: chronic, label: 'Chronic conditions', maxLines: 2)),
      ]),
    ),
  );
  return ok ? saved : null;
}
