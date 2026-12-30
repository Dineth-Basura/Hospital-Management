import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../models/models.dart';
import '../services/api_services.dart';

/// Searchable patient selector backed by the patient search API.
class PatientPicker extends StatelessWidget {
  const PatientPicker({super.key, required this.onSelected, this.initial, this.label = 'Patient'});

  final ValueChanged<Patient?> onSelected;
  final Patient? initial;
  final String label;

  @override
  Widget build(BuildContext context) {
    final service = context.read<Services>().patients;
    return FormField<Patient>(
      initialValue: initial,
      validator: (v) => v == null ? 'Select a patient' : null,
      builder: (state) => Autocomplete<Patient>(
        initialValue: initial == null ? null : TextEditingValue(text: '${initial!.fullName} (${initial!.patientNo})'),
        displayStringForOption: (p) => '${p.fullName} (${p.patientNo})',
        optionsBuilder: (text) async {
          if (text.text.trim().length < 2) return const [];
          final res = await service.search(q: text.text.trim(), size: 10);
          return res.content;
        },
        onSelected: (p) {
          state.didChange(p);
          onSelected(p);
        },
        fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextField(
          controller: ctrl,
          focusNode: focus,
          onChanged: (_) {
            if (state.value != null) {
              state.didChange(null);
              onSelected(null);
            }
          },
          decoration: InputDecoration(
            labelText: label,
            hintText: 'Type name, patient no, phone or NIC',
            prefixIcon: const Icon(Icons.person_search_rounded, size: 20),
            errorText: state.errorText,
          ),
        ),
        optionsViewBuilder: (context, onSelect, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280, maxWidth: 480),
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 6), children: [
                for (final p in options)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_rounded, color: AppColors.primary),
                    title: Text(p.fullName),
                    subtitle: Text('${p.patientNo} · ${p.phone} · ${p.age} yrs'),
                    onTap: () => onSelect(p),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
