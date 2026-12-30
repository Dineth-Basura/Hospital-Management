import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
import '../doctors/doctor_profile_fields.dart';

/// User accounts, roles and access control (admin only).
class UsersPage extends StatefulWidget {
  const UsersPage({super.key, this.showPending = false});

  /// Opens on the "Pending approvals" tab.
  final bool showPending;

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  String _q = '';
  String? _role;
  int _reload = 0;
  late int _tab = widget.showPending ? 1 : 0;
  int _pending = 0;

  /// Staff self-registration is off by default; the approvals tab only shows when it is on or requests remain.
  bool _signupEnabled = false;
  List<Department> _departments = [];

  bool get _showApprovals => _signupEnabled || _pending > 0;

  @override
  void initState() {
    super.initState();
    _loadPendingCount();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && queryFlag(context, 'new')) _create();
    });
    final s = context.read<Services>();
    s.public.config().then((c) {
      if (mounted) setState(() { _signupEnabled = c['staffSignupEnabled'] == true; });
    }).catchError((_) {});
    s.departments.list().then((d) {
      if (mounted) setState(() { _departments = d; });
    }).catchError((_) {});
  }

  Future<void> _loadPendingCount() async {
    try {
      final n = await context.read<Services>().admin.pendingCount();
      if (mounted) setState(() { _pending = n; });
    } catch (_) {/* badge is optional */}
  }

  void _refresh() {
    setState(() => _reload++);
    _loadPendingCount();
  }

  Future<void> _edit([AppUser? u]) => u == null ? _create() : _update(u);

  /// New staff member: login + employee record, and for doctors a bookable doctor profile (one request).
  Future<void> _create() async {
    final form = GlobalKey<FormState>();
    final first = TextEditingController();
    final last = TextEditingController();
    final username = TextEditingController();
    final password = TextEditingController();
    final email = TextEditingController();
    final phone = TextEditingController();
    final designation = TextEditingController();
    final doctor = DoctorProfileInput();
    Role? role;
    int? dept;
    final admin = context.read<Services>().admin;
    Map<String, dynamic>? created;
    final ok = await showFormDialog(
      context: context,
      title: 'Create staff account',
      icon: Icons.person_add_alt_1_rounded,
      submitLabel: 'Create account',
      width: 720,
      formKey: form,
      onSubmit: () async {
        created = await admin.createStaff({
          'username': username.text.trim(),
          'password': password.text,
          'firstName': first.text.trim(),
          'lastName': last.text.trim(),
          'email': email.text.trim().isEmpty ? null : email.text.trim(),
          'phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
          'role': role!.code,
          'designation': designation.text.trim().isEmpty ? null : designation.text.trim(),
          'departmentId': role == Role.doctor ? doctor.departmentId : dept,
          if (role == Role.doctor) 'doctor': doctor.toJson(),
        });
      },
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          FullWidth(_FormSection('Role', Icons.verified_user_rounded)),
          FullWidth(_RolePicker(value: role, onChanged: (r) => setState(() { role = r; }))),
          FullWidth(_FormSection('Person', Icons.person_rounded)),
          AppTextField(controller: first, label: 'First name *', validator: (v) => Validators.required(v, 'First name')),
          AppTextField(controller: last, label: 'Last name *', validator: (v) => Validators.required(v, 'Last name')),
          AppTextField(controller: email, label: 'Email', validator: Validators.email),
          AppTextField(controller: phone, label: 'Phone', validator: (v) => Validators.phone(v, required: false)),
          if (role == Role.doctor) ...[
            FullWidth(_FormSection('Doctor profile', Icons.medical_services_rounded,
                note: 'Makes the doctor bookable right away. Default hours: Mon-Fri 08:00-20:00, Sat 09:00-13:00 '
                    '(change under Doctors > Schedule).')),
            ...doctor.fields(_departments, setState),
          ] else if (role != null) ...[
            FullWidth(_FormSection('Job', Icons.badge_rounded)),
            AppTextField(controller: designation, label: 'Designation', hint: 'e.g. Senior Staff Nurse'),
            AppDropdown<int?>(
              label: 'Department',
              value: dept,
              items: [null, ..._departments.map((e) => e.id)],
              itemLabel: (id) => id == null ? 'Unassigned' : _departments.firstWhere((e) => e.id == id).name,
              onChanged: (v) => setState(() { dept = v; }),
            ),
          ],
          FullWidth(_FormSection('Sign-in', Icons.key_rounded,
              note: 'Give the person this temporary password. They must choose their own at first sign-in.')),
          AppTextField(controller: username, label: 'Username *', validator: Validators.username),
          AppTextField(controller: password, label: 'Temporary password *', obscure: true, validator: Validators.password),
        ]),
      ),
    );
    if (ok && mounted) {
      final emp = created?['employeeNo'];
      showSuccess(
          context,
          role == Role.doctor
              ? 'Doctor account created${emp != null ? ' ($emp)' : ''}. The doctor is now listed and bookable.'
              : '${role!.label} account created${emp != null ? ' ($emp)' : ''}. They must change the password at first sign-in.');
      _refresh();
    }
  }

  Future<void> _update(AppUser u) async {
    final form = GlobalKey<FormState>();
    final fullName = TextEditingController(text: u.fullName);
    final email = TextEditingController(text: u.email);
    final phone = TextEditingController(text: u.phone);
    String? role = u.role;
    final admin = context.read<Services>().admin;
    final ok = await showFormDialog(
      context: context,
      title: 'Edit ${u.username}',
      icon: Icons.manage_accounts_rounded,
      formKey: form,
      onSubmit: () => admin.updateUser(u.id, {
        'fullName': fullName.text.trim(),
        'email': email.text.trim().isEmpty ? null : email.text.trim(),
        'phone': phone.text.trim(),
        'role': role,
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          AppTextField(controller: fullName, label: 'Full name *', validator: (v) => Validators.required(v, 'Full name')),
          AppDropdown<String>(
            label: 'Role *',
            value: role,
            // Patient accounts come from patient self-registration and cannot be converted to staff.
            items: (u.role == Role.patient.code ? [Role.patient] : Role.staff).map((r) => r.code).toList(),
            itemLabel: (c) => Role.fromCode(c).label,
            validator: (v) => v == null ? 'Required' : null,
            onChanged: (v) => setState(() { role = v; }),
          ),
          AppTextField(controller: email, label: 'Email', validator: Validators.email),
          AppTextField(controller: phone, label: 'Phone'),
          if (role == Role.doctor.code && u.role != Role.doctor.code)
            const FullWidth(Text(
                'After saving, open Doctors and use "Complete profile" so this doctor can be booked.',
                style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.w600))),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'User updated');
      _refresh();
    }
  }

  Future<void> _reset(AppUser u) async {
    final form = GlobalKey<FormState>();
    final password = TextEditingController();
    final ok = await showFormDialog(
      context: context,
      title: 'Reset password · ${u.username}',
      icon: Icons.lock_reset_rounded,
      formKey: form,
      submitLabel: 'Reset password',
      onSubmit: () => context.read<Services>().admin.resetPassword(u.id, password.text),
      builder: (context, _) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('All active sessions for this user will be signed out and they must choose a new password at next sign-in.'),
          const SizedBox(height: 14),
          AppTextField(controller: password, label: 'Temporary password', obscure: true, validator: Validators.password),
        ]),
      ),
    );
    if (ok && mounted) showSuccess(context, 'Password reset');
  }

  Future<void> _run(Future<void> Function() action, String message) async {
    try {
      await action();
      if (mounted) showSuccess(context, message);
      _refresh();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.read<Services>().admin;
    return PageBody(children: [
      PageHeader(
        title: 'Users & Roles',
        subtitle: 'Accounts, role-based access and password management',
        actions: [FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.person_add_rounded, size: 18), label: const Text('Create staff account'))],
      ),
      if (_showApprovals) Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: 0, icon: Icon(Icons.people_alt_rounded), label: Text('Users')),
            ButtonSegment(
              value: 1,
              icon: const Icon(Icons.how_to_reg_rounded),
              label: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(MediaQuery.sizeOf(context).width < 480 ? 'Approvals' : 'Pending approvals'),
                if (_pending > 0) ...[const SizedBox(width: 8), CountBadge(_pending)],
              ]),
            ),
          ],
          selected: {_tab},
          onSelectionChanged: (v) => setState(() { _tab = v.first; }),
          ),
        ),
      ).entrance(),
      const SizedBox(height: 16),
      if (_tab == 1 && _showApprovals)
        PendingApprovals(reloadKey: _reload, onChanged: _refresh)
      else ..._usersTab(admin),
    ]);
  }

  List<Widget> _usersTab(AdminService admin) => [
      CardGrid(minItemWidth: 170, children: [
        for (final (i, r) in Role.values.indexed)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() { _role = _role == r.code ? null : r.code; }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _role == r.code ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(children: [
                Icon(Icons.shield_rounded, color: _role == r.code ? Colors.white : AppColors.series[i % AppColors.series.length]),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(r.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: _role == r.code ? Colors.white : AppColors.textPrimary)),
                ),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 16),
      SearchField(hint: 'Search username, name, email', onChanged: (v) => setState(() { _q = v; })),
      const SizedBox(height: 16),
      PagedTable<AppUser>(
        reloadKey: '$_q|$_role|$_reload',
        loader: (p, s) => admin.users(q: _q, role: _role, page: p, size: s),
        emptyMessage: 'No users found',
        columns: [
          TableCol('User', (u) => Row(mainAxisSize: MainAxisSize.min, children: [
                Avatar(u.fullName, size: 32),
                const SizedBox(width: 10),
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(u.username, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ]),
              ])),
          TableCol('Role', (u) => Text(Role.fromCode(u.role).label)),
          TableCol('Email', (u) => Text(u.email ?? '-')),
          TableCol('Last login', (u) => Text(Fmt.dateTime(u.lastLoginAt))),
          TableCol('Status', (u) => StatusChip(u.locked ? 'LOCKED' : (u.enabled ? 'ACTIVE' : 'DISABLED'))),
          TableCol('', (u) => PopupMenuButton<String>(
                onSelected: (v) {
                  switch (v) {
                    case 'edit':
                      _edit(u);
                    case 'reset':
                      _reset(u);
                    case 'toggle':
                      _run(() => admin.setEnabled(u.id, !u.enabled), u.enabled ? 'User disabled' : 'User enabled');
                    case 'unlock':
                      _run(() => admin.unlock(u.id), 'Account unlocked');
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit / change role')),
                  const PopupMenuItem(value: 'reset', child: Text('Reset password')),
                  PopupMenuItem(value: 'toggle', child: Text(u.enabled ? 'Disable account' : 'Enable account')),
                  if (u.locked) const PopupMenuItem(value: 'unlock', child: Text('Unlock')),
                ],
              )),
        ],
      ),
    ];
}

/// Small rounded counter used on tabs and dashboard cards.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key, this.color = AppColors.danger});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.6, end: 1),
        duration: Duration(milliseconds: reduceMotion(context) ? 0 : 350),
        curve: Curves.easeOutBack,
        builder: (_, s, child) => Transform.scale(scale: s, child: child),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
          child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
      );
}

/// Staff sign-ups waiting for an administrator: approve (confirm role, optionally link a doctor profile) or reject.
class PendingApprovals extends StatelessWidget {
  const PendingApprovals({super.key, required this.reloadKey, required this.onChanged});

  final Object reloadKey;
  final VoidCallback onChanged;

  Future<void> _approve(BuildContext context, PendingUser u) async {
    final services = context.read<Services>();
    final form = GlobalKey<FormState>();
    var role = Role.fromCode(u.requestedRole);
    Doctor? doctor;
    List<Doctor> unlinked = [];
    try {
      unlinked = (await services.doctors.search(size: 100)).content.where((d) => d.username == null).toList();
    } catch (_) {/* linking is optional */}
    if (!context.mounted) return;
    final ok = await showFormDialog(
      context: context,
      title: 'Approve ${u.fullName}',
      icon: Icons.how_to_reg_rounded,
      submitLabel: 'Approve account',
      formKey: form,
      onSubmit: () => services.admin.approve(u.id, role.code, doctorId: role == Role.doctor ? doctor?.id : null),
      builder: (context, setState) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InfoRow('Username', u.username),
          InfoRow('Email', u.email),
          InfoRow('Phone', u.phone),
          InfoRow('Requested role', Role.fromCode(u.requestedRole).label),
          const SizedBox(height: 14),
          AppDropdown<Role>(
            label: 'Grant role *',
            value: role,
            items: Role.staff,
            itemLabel: (r) => r.label,
            validator: (v) => v == null ? 'Choose a role' : null,
            onChanged: (v) => setState(() {
              role = v ?? role;
              if (role != Role.doctor) doctor = null;
            }),
          ),
          if (role == Role.admin) ...[
            const SizedBox(height: 10),
            const Text('Administrators have full access to every module, including user management.',
                style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.w600)),
          ],
          if (role == Role.doctor) ...[
            const SizedBox(height: 14),
            if (unlinked.isEmpty)
              const Text('Every doctor profile already has a login. You can link this account later by editing a doctor.',
                  style: TextStyle(color: AppColors.textSecondary))
            else
              DropdownButtonFormField<Doctor?>(
                initialValue: doctor,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Link to doctor profile (optional)'),
                items: [
                  const DropdownMenuItem<Doctor?>(value: null, child: Text('Do not link now')),
                  for (final d in unlinked)
                    DropdownMenuItem<Doctor?>(value: d, child: Text('${d.fullName} · ${d.specialization}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() { doctor = v; }),
              ),
          ],
        ]),
      ),
    );
    if (ok && context.mounted) {
      showSuccess(context, '${u.username} approved as ${role.label}');
      onChanged();
    }
  }

  Future<void> _reject(BuildContext context, PendingUser u) async {
    final form = GlobalKey<FormState>();
    final reason = TextEditingController();
    final ok = await showFormDialog(
      context: context,
      title: 'Reject ${u.fullName}',
      icon: Icons.person_off_rounded,
      submitLabel: 'Reject request',
      formKey: form,
      onSubmit: () => context.read<Services>().admin.reject(u.id, reason.text.trim()),
      builder: (context, _) => Form(
        key: form,
        child: AppTextField(
          controller: reason,
          label: 'Reason *',
          maxLines: 3,
          validator: (v) => Validators.required(v, 'Reason'),
        ),
      ),
    );
    if (ok && context.mounted) {
      showSuccess(context, 'Registration request rejected');
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.read<Services>().admin;
    return PagedTable<PendingUser>(
      reloadKey: reloadKey,
      loader: (p, s) => admin.pendingUsers(page: p, size: s),
      emptyMessage: 'No registration requests are waiting for approval',
      emptyIcon: Icons.how_to_reg_outlined,
      columns: [
        TableCol('Applicant', (u) => Row(mainAxisSize: MainAxisSize.min, children: [
              Avatar(u.fullName, size: 32, color: AppColors.warning),
              const SizedBox(width: 10),
              Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(u.username, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ]),
            ])),
        TableCol('Requested role', (u) => Text(Role.fromCode(u.requestedRole).label)),
        TableCol('Email', (u) => Text(u.email ?? '-')),
        TableCol('Phone', (u) => Text(u.phone ?? '-')),
        TableCol('Requested', (u) => Text(Fmt.dateTime(u.requestedAt))),
        TableCol('', (u) => Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: 'Approve',
                color: AppColors.success,
                onPressed: () => _approve(context, u),
                icon: const Icon(Icons.check_circle_rounded),
              ),
              IconButton(
                tooltip: 'Reject',
                color: AppColors.danger,
                onPressed: () => _reject(context, u),
                icon: const Icon(Icons.cancel_rounded),
              ),
            ])),
      ],
    );
  }
}

/// Small titled divider inside a form.
class _FormSection extends StatelessWidget {
  const _FormSection(this.title, this.icon, {this.note});

  final String title;
  final IconData icon;
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 18, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
          ]),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ],
        ]),
      );
}

/// Role chooser shown as selectable chips with a short description of what the role can do.
class _RolePicker extends StatelessWidget {
  const _RolePicker({required this.value, required this.onChanged});

  final Role? value;
  final ValueChanged<Role> onChanged;

  static const _about = {
    Role.admin: 'Full access, users and settings',
    Role.doctor: 'Consultations, prescriptions, lab orders',
    Role.nurse: 'Inpatients, check-in, sample collection',
    Role.receptionist: 'Registration, appointments, front-desk billing',
    Role.labStaff: 'Lab queue and results',
    Role.pharmacist: 'Dispensing and stock',
    Role.accountant: 'Invoices, payments, finance reports',
  };

  @override
  Widget build(BuildContext context) => FormField<Role>(
        initialValue: value,
        validator: (_) => value == null ? 'Choose a role' : null,
        builder: (field) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in Role.staff)
              Tooltip(
                message: _about[r] ?? '',
                child: ChoiceChip(
                  label: Text(r.label),
                  selected: value == r,
                  onSelected: (_) {
                    onChanged(r);
                    field.didChange(r);
                  },
                ),
              ),
          ]),
          if (value != null) ...[
            const SizedBox(height: 6),
            Text(_about[value] ?? '', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ],
          if (field.hasError) ...[
            const SizedBox(height: 6),
            Text(field.errorText!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ],
        ]),
      );
}
