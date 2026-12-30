import 'package:flutter/material.dart';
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
import 'doctor_profile_fields.dart';
import 'leave_section.dart';
import 'schedule_dialog.dart';


/// Doctor management: profiles, department assignment, login accounts and weekly schedules.
class DoctorsPage extends StatefulWidget {
  const DoctorsPage({super.key});

  @override
  State<DoctorsPage> createState() => _DoctorsPageState();
}

class _DoctorsPageState extends State<DoctorsPage> {
  String _q = '';
  int? _departmentId;
  int _reload = 0;
  List<Department> _departments = [];

  /// Doctor logins without a doctor profile (admin only): not listed or bookable until completed.
  List<Map<String, dynamic>> _missing = [];

  bool get _admin => context.read<AuthState>().user!.role == Role.admin;

  @override
  void initState() {
    super.initState();
    context.read<Services>().departments.list().then((d) {
      if (mounted) setState(() { _departments = d; });
    }).catchError((_) {});
    _loadMissing();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _admin && queryFlag(context, 'new')) _edit();
    });
  }

  Future<void> _loadMissing() async {
    if (!_admin) return;
    try {
      final m = await context.read<Services>().admin.doctorsMissingProfile();
      if (mounted) setState(() { _missing = m; });
    } catch (_) {/* banner is optional */}
  }

  Future<void> _completeProfile(Map<String, dynamic> u) async {
    final form = GlobalKey<FormState>();
    final profile = DoctorProfileInput();
    final ok = await showFormDialog(
      context: context,
      title: 'Complete profile · ${u['fullName']}',
      icon: Icons.medical_services_rounded,
      width: 720,
      submitLabel: 'Save profile',
      formKey: form,
      onSubmit: () => context.read<Services>().admin.completeDoctorProfile(asInt(u['userId'])!, profile.toJson()),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          FullWidth(Text('Login: ${u['username']}. Default hours Mon-Fri 08:00-20:00, Sat 09:00-13:00 are added; '
              'change them with Schedule.', style: const TextStyle(color: AppColors.textSecondary))),
          ...profile.fields(_departments, setState),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, '${u['fullName']} is now listed and can be booked');
      setState(() => _reload++);
      _loadMissing();
    }
  }

  Future<void> _edit([Doctor? d]) async {
    final form = GlobalKey<FormState>();
    final first = TextEditingController(text: d?.firstName);
    final last = TextEditingController(text: d?.lastName);
    final spec = TextEditingController(text: d?.specialization);
    final qual = TextEditingController(text: d?.qualifications);
    final license = TextEditingController(text: d?.licenseNo);
    final phone = TextEditingController(text: d?.phone);
    final email = TextEditingController(text: d?.email);
    final fee = TextEditingController(text: d?.consultationFee.toStringAsFixed(2));
    final exp = TextEditingController(text: d?.experienceYears?.toString());
    final username = TextEditingController();
    final password = TextEditingController();
    int? dept = d?.departmentId;
    var active = d?.active ?? true;
    var account = false;
    final ok = await showFormDialog(
      context: context,
      title: d == null ? 'Add doctor' : 'Edit ${d.fullName}',
      icon: Icons.medical_services_rounded,
      width: 720,
      formKey: form,
      onSubmit: () => context.read<Services>().doctors.save(d?.id, {
        'firstName': first.text.trim(),
        'lastName': last.text.trim(),
        'specialization': spec.text.trim(),
        'qualifications': qual.text.trim(),
        'licenseNo': license.text.trim(),
        'phone': phone.text.trim(),
        'email': email.text.trim().isEmpty ? null : email.text.trim(),
        'consultationFee': double.parse(fee.text.trim()),
        'experienceYears': int.tryParse(exp.text.trim()),
        'departmentId': dept,
        'active': active,
        if (account) 'account': {'username': username.text.trim(), 'password': password.text},
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          AppTextField(controller: first, label: 'First name *', validator: (v) => Validators.required(v, 'First name')),
          AppTextField(controller: last, label: 'Last name *', validator: (v) => Validators.required(v, 'Last name')),
          AppTextField(controller: spec, label: 'Specialization *', validator: (v) => Validators.required(v, 'Specialization')),
          AppTextField(controller: qual, label: 'Qualifications'),
          AppTextField(controller: license, label: 'Medical license no *', validator: (v) => Validators.required(v, 'License')),
          AppDropdown<int?>(
            label: 'Department',
            value: dept,
            items: [null, ..._departments.map((e) => e.id)],
            itemLabel: (id) => id == null ? 'Unassigned' : _departments.firstWhere((e) => e.id == id).name,
            onChanged: (v) => setState(() { dept = v; }),
          ),
          AppTextField(controller: phone, label: 'Phone', validator: (v) => Validators.phone(v, required: false)),
          AppTextField(controller: email, label: 'Email', validator: Validators.email),
          AppTextField(controller: fee, label: 'Consultation fee *', keyboardType: TextInputType.number, validator: (v) => Validators.money(v)),
          AppTextField(controller: exp, label: 'Years of experience', keyboardType: TextInputType.number),
          FullWidth(SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active (accepting appointments)'),
              value: active,
              onChanged: (v) => setState(() { active = v; }))),
          if (d == null || d.username == null)
            FullWidth(CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: account,
              onChanged: (v) => setState(() { account = v ?? false; }),
              title: const Text('Create a login account for this doctor'),
              subtitle: const Text('The doctor must change the password at first sign-in.'),
            )),
          if (account) AppTextField(controller: username, label: 'Username *', validator: Validators.username),
          if (account) AppTextField(controller: password, label: 'Temporary password *', obscure: true, validator: Validators.password),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Doctor saved');
      setState(() => _reload++);
    }
  }

  Future<void> _schedule(Doctor d) async {
    if (await showScheduleDialog(context, doctorId: d.id, doctorName: d.fullName) && mounted) {
      showSuccess(context, 'Schedule updated');
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<Services>().doctors;
    return PageBody(children: [
      PageHeader(
        title: 'Doctors',
        subtitle: 'Doctor profiles, departments and consulting schedules',
        actions: [
          if (_admin) FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add doctor')),
        ],
      ),
      Wrap(spacing: 12, runSpacing: 12, children: [
        SearchField(hint: 'Search name, specialization, license', onChanged: (v) => setState(() { _q = v; })),
        SizedBox(
          width: 240,
          child: AppDropdown<int?>(
            label: 'Department',
            value: _departmentId,
            items: [null, ..._departments.map((e) => e.id)],
            itemLabel: (id) => id == null ? 'All departments' : _departments.firstWhere((e) => e.id == id).name,
            onChanged: (v) => setState(() { _departmentId = v; }),
          ),
        ),
      ]),
      if (_admin && _missing.isNotEmpty) ...[
        const SizedBox(height: 16),
        Card(
          color: AppColors.warning.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Row(children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.warning),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Doctor accounts without a doctor profile',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 4),
              const Text('They cannot be booked and are not listed until their professional details are added.',
                  style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 10),
              for (final u in _missing)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Avatar('${u['fullName']}', size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('${u['fullName']} · ${u['username']}',
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    FilledButton.tonal(onPressed: () => _completeProfile(u), child: const Text('Complete profile')),
                  ]),
                ),
            ]),
          ),
        ).entrance(),
      ],
      const SizedBox(height: 16),
      PagedTable<Doctor>(
        reloadKey: '$_q|$_departmentId|$_reload',
        loader: (p, s) => service.search(q: _q, departmentId: _departmentId, page: p, size: s),
        emptyMessage: 'No doctors found',
        columns: [
          TableCol('Doctor', (d) => Row(mainAxisSize: MainAxisSize.min, children: [
                Avatar(d.fullName, size: 32),
                const SizedBox(width: 10),
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(d.licenseNo, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ]),
              ])),
          TableCol('Specialization', (d) => Text(d.specialization)),
          TableCol('Department', (d) => Text(d.departmentName ?? 'Unassigned')),
          TableCol('Fee', (d) => Text(Fmt.money(d.consultationFee)), numeric: true),
          TableCol('Login', (d) => Text(d.username ?? '-')),
          TableCol('Status', (d) => StatusChip(d.active ? 'ACTIVE' : 'DISABLED')),
          TableCol('', (d) => Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Schedule', onPressed: () => _schedule(d), icon: const Icon(Icons.schedule_rounded)),
                if (_admin || context.read<AuthState>().user!.role == Role.receptionist)
                  IconButton(
                    tooltip: 'Leave & blocked days',
                    onPressed: () => showLeaveManager(context, doctorId: d.id, doctorName: d.fullName),
                    icon: const Icon(Icons.beach_access_rounded),
                  ),
                if (_admin) IconButton(tooltip: 'Edit', onPressed: () => _edit(d), icon: const Icon(Icons.edit_rounded)),
              ])),
        ],
      ),
    ]);
  }
}
