import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/paged_table.dart';
import 'patient_form.dart';

class PatientsPage extends StatefulWidget {
  const PatientsPage({super.key});

  @override
  State<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends State<PatientsPage> {
  String _q = '';
  String? _gender;
  int _reload = 0;

  bool get _canEdit => {Role.admin, Role.receptionist, Role.nurse}.contains(context.read<AuthState>().user!.role);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (GoRouterState.of(context).uri.queryParameters['new'] == '1' && _canEdit) _create();
    });
  }

  Future<void> _create() async {
    final p = await showPatientForm(context);
    if (p != null && mounted) {
      showSuccess(context, '${p.fullName} registered as ${p.patientNo}');
      setState(() => _reload++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<Services>().patients;
    return PageBody(children: [
      PageHeader(
        title: 'Patients',
        subtitle: 'Register, search and manage patient information',
        actions: [
          if (_canEdit)
            FilledButton.icon(onPressed: _create, icon: const Icon(Icons.person_add_rounded, size: 18), label: const Text('Register patient')),
        ],
      ),
      Wrap(spacing: 12, runSpacing: 12, children: [
        SearchField(hint: 'Search name, patient no, phone, NIC', width: 360, onChanged: (v) => setState(() { _q = v; })),
        SizedBox(
          width: 180,
          child: AppDropdown<String?>(
            label: 'Gender',
            value: _gender,
            items: const [null, 'MALE', 'FEMALE', 'OTHER'],
            itemLabel: (v) => v == null ? 'All' : Fmt.enumLabel(v),
            onChanged: (v) => setState(() { _gender = v; }),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      PagedTable<Patient>(
        reloadKey: '$_q|$_gender|$_reload',
        loader: (page, size) => service.search(q: _q, gender: _gender, page: page, size: size),
        emptyMessage: 'No patients match your search',
        emptyIcon: Icons.people_outline_rounded,
        onRowTap: (p) => context.go('/app/patients/${p.id}'),
        columns: [
          TableCol('Patient', (p) => Row(mainAxisSize: MainAxisSize.min, children: [
                Avatar(p.fullName, size: 32),
                const SizedBox(width: 10),
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(p.patientNo, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ]),
              ])),
          TableCol('Age', (p) => Text('${p.age}')),
          TableCol('Gender', (p) => Text(Fmt.enumLabel(p.gender))),
          TableCol('Phone', (p) => Text(p.phone)),
          TableCol('Blood', (p) => Text(p.bloodGroup ?? '-')),
          TableCol('Registered', (p) => Text(Fmt.date(p.createdAt))),
          TableCol('', (p) => const Icon(Icons.chevron_right_rounded)),
        ],
      ),
    ]);
  }
}
