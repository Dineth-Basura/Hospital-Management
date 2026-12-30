import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../dashboard/attendance_card.dart';
import '../doctors/leave_section.dart';
import '../doctors/schedule_dialog.dart';

/// Profile, password change (forced on first sign-in) and self-service leave requests.
class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  Future<PageResult<LeaveRecord>>? _leaves;

  @override
  void initState() {
    super.initState();
    _loadLeaves();
  }

  void _loadLeaves() => setState(() { _leaves = context.read<Services>().staff.myLeaves(); });

  Future<void> _change() async {
    if (!_form.currentState!.validate()) return;
    setState(() { _busy = true; });
    try {
      await context.read<AuthState>().changePassword(_current.text, _next.text);
      _current.clear();
      _next.clear();
      _confirm.clear();
      if (mounted) showSuccess(context, 'Password changed');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  Future<void> _requestLeave() async {
    final form = GlobalKey<FormState>();
    final reason = TextEditingController();
    String type = 'ANNUAL';
    DateTime? start;
    DateTime? end;
    final ok = await showFormDialog(
      context: context,
      title: 'Request leave',
      icon: Icons.beach_access_rounded,
      formKey: form,
      submitLabel: 'Submit request',
      onSubmit: () => context.read<Services>().staff.requestLeave({
        'leaveType': type,
        'startDate': isoDate(start!),
        'endDate': isoDate(end!),
        'reason': reason.text.trim(),
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          FullWidth(AppDropdown<String>(
            label: 'Type',
            value: type,
            items: const ['ANNUAL', 'SICK', 'CASUAL', 'MATERNITY', 'PATERNITY', 'UNPAID'],
            onChanged: (v) => setState(() { type = v!; }),
          )),
          DateField(label: 'From *', value: start, firstDate: DateTime.now().subtract(const Duration(days: 30)),
              onChanged: (d) => setState(() { start = d; })),
          DateField(label: 'To *', value: end, firstDate: start ?? DateTime.now(), onChanged: (d) => setState(() { end = d; })),
          FullWidth(AppTextField(controller: reason, label: 'Reason', maxLines: 2)),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Leave request submitted');
      _loadLeaves();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user!;
    return PageBody(children: [
      const PageHeader(title: 'My Account', subtitle: 'Profile, security and leave'),
      if (user.mustChangePassword)
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppColors.warning.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
          child: const Row(children: [
            Icon(Icons.lock_clock_rounded, color: AppColors.warning),
            SizedBox(width: 12),
            Expanded(
              child: Text('Your password was set by an administrator. Choose a new password to continue using the system.',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ]),
        ).entrance(),
      TwoPane(
        leftFlex: 1,
        rightFlex: 1,
        left: Column(children: [
          SectionCard(
            title: 'Profile',
            child: Row(children: [
              Avatar(user.fullName, size: 64),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(user.fullName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                  Text('@${user.username} · ${user.role.label}', style: const TextStyle(color: AppColors.textSecondary)),
                  if (user.email != null) Text(user.email!, style: const TextStyle(color: AppColors.textSecondary)),
                ]),
              ),
            ]),
          ).entrance(),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Change password',
            child: Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppTextField(controller: _current, label: 'Current password', obscure: true,
                    validator: (v) => Validators.required(v, 'Current password')),
                const SizedBox(height: 14),
                AppTextField(controller: _next, label: 'New password', obscure: true, validator: Validators.password),
                const SizedBox(height: 14),
                AppTextField(
                    controller: _confirm,
                    label: 'Confirm new password',
                    obscure: true,
                    validator: (v) => v != _next.text ? 'Passwords do not match' : null),
                const SizedBox(height: 8),
                const Text('8+ characters with upper and lower case letters, a number and a symbol.',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                const SizedBox(height: 16),
                FilledButton(onPressed: _busy ? null : _change, child: const Text('Update password')),
              ]),
            ),
          ).entrance(index: 1),
        ]),
        right: user.mustChangePassword
            ? const SizedBox.shrink()
            : Column(children: [
                if (user.doctorId != null) ...[
                  _MySchedule(doctorId: user.doctorId!, name: user.fullName).entrance(index: 1),
                  const SizedBox(height: 16),
                ],
                const AttendanceCard(),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'My leave',
                  trailing: TextButton.icon(onPressed: _requestLeave, icon: const Icon(Icons.add_rounded), label: const Text('Request')),
                  child: AsyncView<PageResult<LeaveRecord>>(
                    future: _leaves,
                    builder: (context, r) => r.content.isEmpty
                        ? const Text('No leave requests', style: TextStyle(color: AppColors.textSecondary))
                        : Column(children: [
                            for (final l in r.content)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text('${Fmt.enumLabel(l.leaveType)} · ${l.days} day(s)'),
                                subtitle: Text('${Fmt.date(l.startDate)} – ${Fmt.date(l.endDate)}'),
                                trailing: StatusChip(l.status),
                              ),
                          ]),
                  ),
                ).entrance(index: 2),
              ]),
      ),
    ]);
  }
}

/// Online bookings always wait for the doctor. This also makes bookings entered by reception wait.
class _ApprovalSetting extends StatefulWidget {
  const _ApprovalSetting({required this.doctorId});

  final int doctorId;

  @override
  State<_ApprovalSetting> createState() => _ApprovalSettingState();
}

class _ApprovalSettingState extends State<_ApprovalSetting> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    context.read<Services>().doctors.get(widget.doctorId).then((d) {
      if (mounted) setState(() { _on = d.requireApproval; });
    }).catchError((_) {});
  }

  Future<void> _set(bool v) async {
    try {
      final d = await context.read<Services>().doctors.setRequireApproval(widget.doctorId, v);
      if (mounted) setState(() { _on = d.requireApproval; });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Ask me before reception books a patient', style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: const Text('Online bookings always wait for your answer.'),
        value: _on ?? false,
        onChanged: _on == null ? null : _set,
      );
}

/// A doctor's own weekly consulting hours, with an edit button. Patients book inside these hours.
class _MySchedule extends StatefulWidget {
  const _MySchedule({required this.doctorId, required this.name});

  final int doctorId;
  final String name;

  @override
  State<_MySchedule> createState() => _MyScheduleState();
}

class _MyScheduleState extends State<_MySchedule> {
  late Future<List<Map<String, dynamic>>> _slots = context.read<Services>().doctors.schedule(widget.doctorId);

  Future<void> _edit() async {
    if (await showScheduleDialog(context, doctorId: widget.doctorId, doctorName: widget.name) && mounted) {
      showSuccess(context, 'Your schedule was updated');
      setState(() { _slots = context.read<Services>().doctors.schedule(widget.doctorId); });
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'My consulting schedule',
        trailing: TextButton.icon(onPressed: _edit, icon: const Icon(Icons.edit_calendar_rounded), label: const Text('Edit')),
        child: AsyncView<List<Map<String, dynamic>>>(
          future: _slots,
          builder: (context, slots) {
            if (slots.isEmpty) {
              return const Text('No consulting hours set: patients cannot book you yet.',
                  style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600));
            }
            final byDay = {for (final s in slots) s['dayOfWeek'] as String: s};
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final day in scheduleDays)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    SizedBox(width: 110, child: Text(Fmt.enumLabel(day), style: const TextStyle(fontWeight: FontWeight.w600))),
                    Expanded(
                      child: Text(
                        byDay[day] == null
                            ? 'Off'
                            : '${(byDay[day]!['startTime'] as String).substring(0, 5)} – '
                                '${(byDay[day]!['endTime'] as String).substring(0, 5)} · ${byDay[day]!['slotMinutes']} min slots',
                        style: TextStyle(color: byDay[day] == null ? AppColors.textMuted : AppColors.textPrimary),
                      ),
                    ),
                  ]),
                ),
              const Divider(height: 28),
              _ApprovalSetting(doctorId: widget.doctorId),
              const Divider(height: 28),
              LeaveSection(doctorId: widget.doctorId, doctorName: widget.name),
            ]);
          },
        ),
      );
}
