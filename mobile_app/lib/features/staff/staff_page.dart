import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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

const _staffTypes = ['DOCTOR', 'NURSE', 'RECEPTIONIST', 'LAB_STAFF', 'PHARMACIST', 'ACCOUNTANT', 'ADMINISTRATOR', 'SUPPORT'];

/// Staff management: employee registration, department assignment, attendance and leave records.
class StaffPage extends StatelessWidget {
  const StaffPage({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        initialIndex: queryTab(context, 3),
        child: PageBody(children: [
          const PageHeader(title: 'Staff', subtitle: 'Employees, attendance and leave'),
          const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(icon: Icon(Icons.badge_rounded, size: 18), text: 'Employees'),
            Tab(icon: Icon(Icons.fact_check_rounded, size: 18), text: 'Attendance'),
            Tab(icon: Icon(Icons.beach_access_rounded, size: 18), text: 'Leave'),
          ]),
          const SizedBox(height: 16),
          Builder(builder: (context) {
            final c = DefaultTabController.of(context);
            return AnimatedBuilder(
              animation: c,
              builder: (_, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: switch (c.index) {
                  0 => const _Employees(key: ValueKey(0)),
                  1 => const _Attendance(key: ValueKey(1)),
                  _ => const _Leaves(key: ValueKey(2)),
                },
              ),
            );
          }),
        ]),
      );
}

class _Employees extends StatefulWidget {
  const _Employees({super.key});

  @override
  State<_Employees> createState() => _EmployeesState();
}

class _EmployeesState extends State<_Employees> {
  String _q = '';
  String? _type;
  int _reload = 0;
  List<Department> _departments = [];

  @override
  void initState() {
    super.initState();
    context.read<Services>().departments.list().then((d) {
      if (mounted) setState(() { _departments = d; });
    }).catchError((_) {});
  }

  Future<void> _edit([Employee? e]) async {
    final form = GlobalKey<FormState>();
    final j = e?.j ?? {};
    final first = TextEditingController(text: j['firstName']);
    final last = TextEditingController(text: j['lastName']);
    final designation = TextEditingController(text: j['designation']);
    final nid = TextEditingController(text: j['nationalId']);
    final phone = TextEditingController(text: j['phone']);
    final email = TextEditingController(text: j['email']);
    final address = TextEditingController(text: j['address']);
    final username = TextEditingController();
    final password = TextEditingController();
    String? type = j['staffType'];
    String? gender = j['gender'];
    int? dept = j['departmentId'];
    DateTime? hire = j['hireDate'] == null ? DateTime.now() : DateTime.parse(j['hireDate']);
    var active = e?.active ?? true;
    var account = false;
    final ok = await showFormDialog(
      context: context,
      title: e == null ? 'Register employee' : 'Edit ${e.fullName}',
      icon: Icons.badge_rounded,
      width: 720,
      formKey: form,
      onSubmit: () => context.read<Services>().staff.saveEmployee(e?.id, {
        'firstName': first.text.trim(),
        'lastName': last.text.trim(),
        'designation': designation.text.trim(),
        'staffType': type,
        'gender': gender,
        'nationalId': nid.text.trim(),
        'phone': phone.text.trim(),
        'email': email.text.trim().isEmpty ? null : email.text.trim(),
        'address': address.text.trim(),
        'hireDate': isoDate(hire!),
        'departmentId': dept,
        'active': active,
        if (account) 'account': {'username': username.text.trim(), 'password': password.text},
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          AppTextField(controller: first, label: 'First name *', validator: (v) => Validators.required(v, 'First name')),
          AppTextField(controller: last, label: 'Last name *', validator: (v) => Validators.required(v, 'Last name')),
          AppTextField(controller: designation, label: 'Designation *', validator: (v) => Validators.required(v, 'Designation')),
          AppDropdown<String>(
            label: 'Staff type *',
            value: type,
            items: _staffTypes,
            validator: (v) => v == null ? 'Required' : null,
            onChanged: (v) => setState(() { type = v; }),
          ),
          AppDropdown<int?>(
            label: 'Department',
            value: dept,
            items: [null, ..._departments.map((d) => d.id)],
            itemLabel: (id) => id == null ? 'Unassigned' : _departments.firstWhere((d) => d.id == id).name,
            onChanged: (v) => setState(() { dept = v; }),
          ),
          AppDropdown<String>(label: 'Gender', value: gender, items: const ['MALE', 'FEMALE', 'OTHER'], onChanged: (v) => setState(() { gender = v; })),
          AppTextField(controller: nid, label: 'National ID'),
          DateField(label: 'Hire date *', value: hire, lastDate: DateTime.now(), onChanged: (d) => setState(() { hire = d; })),
          AppTextField(controller: phone, label: 'Phone', validator: (v) => Validators.phone(v, required: false)),
          AppTextField(controller: email, label: 'Email', validator: Validators.email),
          FullWidth(AppTextField(controller: address, label: 'Address')),
          FullWidth(SwitchListTile(
              contentPadding: EdgeInsets.zero, title: const Text('Active'), value: active, onChanged: (v) => setState(() { active = v; }))),
          if (e == null || e.username == null)
            FullWidth(CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: account,
              onChanged: (v) => setState(() { account = v ?? false; }),
              title: const Text('Create a login account (role follows the staff type)'),
            )),
          if (account) AppTextField(controller: username, label: 'Username *', validator: Validators.username),
          if (account) AppTextField(controller: password, label: 'Temporary password *', obscure: true, validator: Validators.password),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Employee saved');
      setState(() => _reload++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<Services>().staff;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.spaceBetween, children: [
        Wrap(spacing: 12, runSpacing: 12, children: [
          SearchField(hint: 'Search name, employee no, designation', onChanged: (v) => setState(() { _q = v; })),
          SizedBox(
            width: 200,
            child: AppDropdown<String?>(
              label: 'Staff type',
              value: _type,
              items: [null, ..._staffTypes],
              itemLabel: (v) => v == null ? 'All types' : Fmt.enumLabel(v),
              onChanged: (v) => setState(() { _type = v; }),
            ),
          ),
        ]),
        FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.person_add_rounded, size: 18), label: const Text('Register employee')),
      ]),
      const SizedBox(height: 16),
      PagedTable<Employee>(
        reloadKey: '$_q|$_type|$_reload',
        loader: (p, s) => service.employees(q: _q, staffType: _type, page: p, size: s),
        emptyMessage: 'No employees found',
        columns: [
          TableCol('Employee', (e) => Row(mainAxisSize: MainAxisSize.min, children: [
                Avatar(e.fullName, size: 32),
                const SizedBox(width: 10),
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(e.employeeNo, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ]),
              ])),
          TableCol('Designation', (e) => Text(e.designation)),
          TableCol('Type', (e) => Text(Fmt.enumLabel(e.staffType))),
          TableCol('Department', (e) => Text(e.departmentName ?? 'Unassigned')),
          TableCol('Login', (e) => Text(e.username ?? '-')),
          TableCol('Status', (e) => StatusChip(e.active ? 'ACTIVE' : 'DISABLED')),
          TableCol('', (e) => IconButton(onPressed: () => _edit(e), icon: const Icon(Icons.edit_rounded))),
        ],
      ),
    ]);
  }
}

class _Attendance extends StatefulWidget {
  const _Attendance({super.key});

  @override
  State<_Attendance> createState() => _AttendanceState();
}

class _AttendanceState extends State<_Attendance> {
  DateTime _date = DateTime.now();
  late Future<List<Map<String, dynamic>>> _future;
  final Map<int, String> _status = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _status.clear();
    _future = context.read<Services>().staff.sheet(_date).then((rows) {
      for (final r in rows) {
        final a = r['attendance'] as Map<String, dynamic>?;
        _status[r['employeeId'] as int] = a?['status'] as String? ?? (r['onApprovedLeave'] == true ? 'ON_LEAVE' : 'PRESENT');
      }
      return rows;
    });
    setState(() {});
  }

  Future<void> _save(List<Map<String, dynamic>> rows) async {
    setState(() { _saving = true; });
    try {
      await context.read<Services>().staff.mark(_date, [
        for (final r in rows)
          {
            'employeeId': r['employeeId'],
            'status': _status[r['employeeId']],
            'checkIn': (r['attendance'] as Map?)?['checkIn'],
            'checkOut': (r['attendance'] as Map?)?['checkOut'],
          }
      ]);
      if (mounted) showSuccess(context, 'Attendance saved for ${Fmt.date(_date)}');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() { _saving = false; });
    }
  }

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _future,
        onRetry: _load,
        builder: (context, rows) => SectionCard(
          title: 'Attendance sheet',
          trailing: Wrap(spacing: 10, children: [
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now());
                if (d != null) {
                  _date = d;
                  _load();
                }
              },
              icon: const Icon(Icons.calendar_today_rounded, size: 16),
              label: Text(Fmt.date(_date)),
            ),
            FilledButton(onPressed: _saving || rows.isEmpty ? null : () => _save(rows), child: const Text('Save attendance')),
          ]),
          child: rows.isEmpty
              ? const EmptyState(message: 'No active employees')
              : Column(children: [
                  for (final r in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Avatar(r['employeeName'] as String, size: 34),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r['employeeName'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text('${r['designation']} · ${r['departmentName'] ?? 'Unassigned'}'
                                '${(r['attendance'] as Map?)?['checkIn'] != null ? ' · in ${(r['attendance'] as Map)['checkIn'].toString().substring(0, 5)}' : ''}'
                                '${(r['attendance'] as Map?)?['checkOut'] != null ? ' · out ${(r['attendance'] as Map)['checkOut'].toString().substring(0, 5)}' : ''}',
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          ]),
                        ),
                        if (r['onApprovedLeave'] == true) const Padding(padding: EdgeInsets.only(right: 8), child: StatusChip('ON_LEAVE')),
                        SizedBox(
                          width: 170,
                          child: DropdownButtonFormField<String>(
                            initialValue: _status[r['employeeId']],
                            isDense: true,
                            items: const ['PRESENT', 'LATE', 'HALF_DAY', 'ABSENT', 'ON_LEAVE']
                                .map((s) => DropdownMenuItem(value: s, child: Text(Fmt.enumLabel(s))))
                                .toList(),
                            onChanged: (v) => _status[r['employeeId'] as int] = v!,
                          ),
                        ),
                      ]),
                    ),
                ]),
        ),
      );
}

class _Leaves extends StatefulWidget {
  const _Leaves({super.key});

  @override
  State<_Leaves> createState() => _LeavesState();
}

class _LeavesState extends State<_Leaves> {
  String? _status = 'PENDING';
  int _reload = 0;

  Future<void> _decide(LeaveRecord l, String status) async {
    final note = TextEditingController();
    final ok = await showFormDialog(
      context: context,
      title: '${status == 'APPROVED' ? 'Approve' : 'Reject'} leave',
      icon: status == 'APPROVED' ? Icons.check_circle_rounded : Icons.cancel_rounded,
      submitLabel: status == 'APPROVED' ? 'Approve' : 'Reject',
      onSubmit: () => context.read<Services>().staff.decide(l.id, status, note.text.trim()),
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${l.employeeName} · ${Fmt.enumLabel(l.leaveType)} · ${Fmt.date(l.startDate)} – ${Fmt.date(l.endDate)} (${l.days} days)'),
        if (l.reason != null) Text('Reason: ${l.reason}', style: const TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        AppTextField(controller: note, label: 'Note (optional)'),
      ]),
    );
    if (ok && mounted) {
      showSuccess(context, 'Leave ${status.toLowerCase()}');
      setState(() => _reload++);
    }
  }

  Future<void> _record() async {
    final services = context.read<Services>();
    final employees = (await services.staff.employees(size: 100)).content;
    if (!mounted) return;
    final form = GlobalKey<FormState>();
    final reason = TextEditingController();
    Employee? employee;
    String type = 'ANNUAL';
    DateTime? start;
    DateTime? end;
    final ok = await showFormDialog(
      context: context,
      title: 'Record leave',
      icon: Icons.beach_access_rounded,
      formKey: form,
      onSubmit: () => services.staff.createLeave({
        'employeeId': employee!.id,
        'leaveType': type,
        'startDate': isoDate(start!),
        'endDate': isoDate(end!),
        'reason': reason.text.trim(),
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          FullWidth(AppDropdown<Employee>(
            label: 'Employee *',
            value: employee,
            items: employees,
            itemLabel: (e) => '${e.fullName} (${e.employeeNo})',
            validator: (v) => v == null ? 'Required' : null,
            onChanged: (v) => setState(() { employee = v; }),
          )),
          AppDropdown<String>(
            label: 'Type',
            value: type,
            items: const ['ANNUAL', 'SICK', 'CASUAL', 'MATERNITY', 'PATERNITY', 'UNPAID'],
            onChanged: (v) => setState(() { type = v!; }),
          ),
          const SizedBox.shrink(),
          DateField(label: 'From *', value: start, firstDate: DateTime(2020), onChanged: (d) => setState(() { start = d; })),
          DateField(label: 'To *', value: end, firstDate: start ?? DateTime(2020), onChanged: (d) => setState(() { end = d; })),
          FullWidth(AppTextField(controller: reason, label: 'Reason', maxLines: 2)),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Leave recorded (pending approval)');
      setState(() => _reload++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<Services>().staff;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.spaceBetween, children: [
        SegmentedButton<String?>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'PENDING', label: Text('Pending')),
            ButtonSegment(value: 'APPROVED', label: Text('Approved')),
            ButtonSegment(value: 'REJECTED', label: Text('Rejected')),
            ButtonSegment(value: null, label: Text('All')),
          ],
          selected: {_status},
          onSelectionChanged: (s) => setState(() { _status = s.first; }),
        ),
        FilledButton.icon(onPressed: _record, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Record leave')),
      ]),
      const SizedBox(height: 16),
      PagedTable<LeaveRecord>(
        reloadKey: '$_status|$_reload',
        loader: (p, s) => service.leaves(status: _status, page: p, size: s),
        emptyMessage: 'No leave records',
        columns: [
          TableCol('Employee', (l) => Text('${l.employeeName}\n${l.employeeNo}', style: const TextStyle(fontSize: 13))),
          TableCol('Type', (l) => Text(Fmt.enumLabel(l.leaveType))),
          TableCol('Period', (l) => Text('${Fmt.date(l.startDate)} – ${Fmt.date(l.endDate)}')),
          TableCol('Days', (l) => Text('${l.days}'), numeric: true),
          TableCol('Reason', (l) => SizedBox(width: 200, child: Text(l.reason ?? '-', overflow: TextOverflow.ellipsis))),
          TableCol('Status', (l) => StatusChip(l.status)),
          TableCol('', (l) => l.status != 'PENDING'
              ? Text(l.reviewedBy ?? '', style: const TextStyle(color: AppColors.textMuted, fontSize: 12))
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      tooltip: 'Approve',
                      onPressed: () => _decide(l, 'APPROVED'),
                      icon: const Icon(Icons.check_circle_rounded, color: AppColors.success)),
                  IconButton(
                      tooltip: 'Reject', onPressed: () => _decide(l, 'REJECTED'), icon: const Icon(Icons.cancel_rounded, color: AppColors.danger)),
                ])),
        ],
      ),
    ]);
  }
}
