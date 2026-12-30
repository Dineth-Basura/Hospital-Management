import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/paged_table.dart';
import '../../widgets/pickers.dart';

/// Inpatient management: admit, transfer bed, discharge.
class AdmissionsPage extends StatefulWidget {
  const AdmissionsPage({super.key});

  @override
  State<AdmissionsPage> createState() => _AdmissionsPageState();
}

class _AdmissionsPageState extends State<AdmissionsPage> {
  String _q = '';
  String? _status = 'ADMITTED';
  int _reload = 0;

  Role get _role => context.read<AuthState>().user!.role;

  @override
  void initState() {
    super.initState();
    // ?admit=1 opens the admit form; ?patientId= (from a patient record) fills in the patient.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !queryFlag(context, 'admit')) return;
      Patient? p;
      final pid = int.tryParse(queryParam(context, 'patientId') ?? '');
      if (pid != null) {
        try {
          p = await context.read<Services>().patients.get(pid);
        } catch (_) {}
      }
      if (mounted) _admit(initial: p);
    });
  }

  Future<void> _admit({Patient? initial}) async {
    final services = context.read<Services>();
    final List<Doctor> doctors;
    try {
      doctors = await services.doctors.allActive();
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (!mounted) return;
    final form = GlobalKey<FormState>();
    final ward = TextEditingController();
    final bed = TextEditingController();
    final reason = TextEditingController();
    final rate = TextEditingController(text: '5000.00');
    Patient? patient = initial;
    // A doctor admitting a patient is the attending doctor by default.
    final myDoctorId = context.read<AuthState>().user!.doctorId;
    Doctor? doctor = doctors.where((d) => d.id == myDoctorId).firstOrNull;
    final ok = await showFormDialog(
      context: context,
      title: 'Admit patient',
      icon: Icons.bed_rounded,
      formKey: form,
      width: 640,
      submitLabel: 'Admit',
      onSubmit: () => services.admissions.admit({
        'patientId': patient!.id,
        'doctorId': doctor!.id,
        'ward': ward.text.trim(),
        'bedNo': bed.text.trim(),
        'reason': reason.text.trim(),
        'dailyRate': double.parse(rate.text.trim()),
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          FullWidth(PatientPicker(initial: initial, onSelected: (p) => patient = p)),
          FullWidth(AppDropdown<Doctor>(
            label: 'Attending doctor *',
            value: doctor,
            items: doctors,
            itemLabel: (d) => '${d.fullName} · ${d.departmentName ?? d.specialization}',
            validator: (v) => v == null ? 'Select a doctor' : null,
            onChanged: (d) => setState(() { doctor = d; }),
          )),
          AppTextField(controller: ward, label: 'Ward *', hint: 'e.g. Ward 3 - Medical', validator: (v) => Validators.required(v, 'Ward')),
          AppTextField(controller: bed, label: 'Bed no *', hint: 'e.g. B-12', validator: (v) => Validators.required(v, 'Bed')),
          AppTextField(
              controller: rate,
              label: 'Daily rate (${'LKR'}) *',
              keyboardType: TextInputType.number,
              validator: (v) => Validators.money(v)),
          FullWidth(AppTextField(
              controller: reason, label: 'Reason for admission *', maxLines: 3, validator: (v) => Validators.required(v, 'Reason'))),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Patient admitted');
      setState(() => _reload++);
    }
  }

  Future<void> _transfer(Admission a) async {
    final form = GlobalKey<FormState>();
    final ward = TextEditingController(text: a.ward);
    final bed = TextEditingController();
    final ok = await showFormDialog(
      context: context,
      title: 'Transfer ${a.patientName}',
      icon: Icons.swap_horiz_rounded,
      formKey: form,
      submitLabel: 'Transfer',
      onSubmit: () => context.read<Services>().admissions.transfer(a.id, ward.text.trim(), bed.text.trim()),
      builder: (context, _) => Form(
        key: form,
        child: FormGrid(children: [
          AppTextField(controller: ward, label: 'New ward', validator: (v) => Validators.required(v, 'Ward')),
          AppTextField(controller: bed, label: 'New bed', validator: (v) => Validators.required(v, 'Bed')),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Patient transferred');
      setState(() => _reload++);
    }
  }

  Future<void> _discharge(Admission a) async {
    final form = GlobalKey<FormState>();
    final summary = TextEditingController();
    final ok = await showFormDialog(
      context: context,
      title: 'Discharge ${a.patientName}',
      icon: Icons.exit_to_app_rounded,
      formKey: form,
      submitLabel: 'Discharge',
      onSubmit: () => context.read<Services>().admissions.discharge(a.id, summary.text.trim()),
      builder: (context, _) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${a.ward} · bed ${a.bedNo} · ${a.days} day(s) · ${Fmt.money(a.dailyRate * a.days)} admission charges'),
          const SizedBox(height: 14),
          AppTextField(
              controller: summary,
              label: 'Discharge summary *',
              maxLines: 5,
              validator: (v) => Validators.required(v, 'Discharge summary')),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Patient discharged. Admission charges are ready for billing.');
      setState(() => _reload++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<Services>().admissions;
    final canDischarge = {Role.admin, Role.doctor, Role.nurse}.contains(_role);
    return PageBody(children: [
      PageHeader(
        title: 'Inpatients',
        subtitle: 'Admissions, bed allocation and discharge',
        actions: [FilledButton.icon(onPressed: () => _admit(), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Admit patient'))],
      ),
      Wrap(spacing: 12, runSpacing: 12, children: [
        SearchField(hint: 'Search patient, ward or admission no', onChanged: (v) => setState(() { _q = v; })),
        SegmentedButton<String?>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'ADMITTED', label: Text('Admitted')),
            ButtonSegment(value: 'DISCHARGED', label: Text('Discharged')),
            ButtonSegment(value: null, label: Text('All')),
          ],
          selected: {_status},
          onSelectionChanged: (s) => setState(() { _status = s.first; }),
        ),
      ]),
      const SizedBox(height: 16),
      PagedTable<Admission>(
        reloadKey: '$_q|$_status|$_reload',
        loader: (page, size) => service.search(q: _q, status: _status, page: page, size: size),
        emptyMessage: 'No admissions found',
        emptyIcon: Icons.bed_outlined,
        columns: [
          TableCol('Patient', (a) => InkWell(
                onTap: () => context.go('/app/patients/${a.patientId}'),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.patientName, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
                  Text(a.admissionNo, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ]),
              )),
          TableCol('Ward / Bed', (a) => Text('${a.ward} · ${a.bedNo}')),
          TableCol('Doctor', (a) => Text(a.doctorName)),
          TableCol('Admitted', (a) => Text(Fmt.dateTime(a.admittedAt))),
          TableCol('Days', (a) => Text('${a.days}'), numeric: true),
          TableCol('Status', (a) => StatusChip(a.status)),
          TableCol('', (a) => a.status != 'ADMITTED' || !canDischarge
              ? const SizedBox.shrink()
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: 'Transfer bed', onPressed: () => _transfer(a), icon: const Icon(Icons.swap_horiz_rounded)),
                  TextButton(onPressed: () => _discharge(a), child: const Text('Discharge')),
                ])),
        ],
      ),
    ]);
  }
}
