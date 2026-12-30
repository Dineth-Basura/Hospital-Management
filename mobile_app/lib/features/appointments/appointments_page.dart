import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';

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
import 'booking_dialog.dart';
import 'request_actions.dart';

class AppointmentsPage extends StatefulWidget {
  const AppointmentsPage({super.key});

  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends State<AppointmentsPage> {
  bool _calendar = false;
  String _q = '';
  String? _status;
  DateTimeRange? _range;
  int _reload = 0;
  DateTime _focused = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  Future<List<Appointment>>? _month;

  Role get _role => context.read<AuthState>().user!.role;

  bool get _canBook => {Role.admin, Role.receptionist, Role.nurse}.contains(_role);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final qp = GoRouterState.of(context).uri.queryParameters;
      _applyFilters(qp);
      if (qp['book'] == '1' && _canBook) {
        Patient? p;
        final pid = int.tryParse(qp['patientId'] ?? '');
        if (pid != null) {
          try {
            p = await context.read<Services>().patients.get(pid);
          } catch (_) {}
        }
        if (mounted) _book(patient: p);
      }
    });
  }

  // A notification can point here while the page is already open: follow the new address.
  String? _address;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uri = GoRouterState.of(context).uri;
    if (_address != null && _address != '$uri' && uri.path == '/app/appointments') _applyFilters(uri.queryParameters);
    _address = '$uri';
  }

  /// Filters from dashboard cards and notifications, e.g. ?status=CHECKED_IN&today=1.
  void _applyFilters(Map<String, String> qp) {
    if (qp['status'] == null && qp['today'] != '1') return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _calendar = false;
      _status = qp['status'];
      _range = qp['today'] == '1' ? DateTimeRange(start: today, end: today) : null;
    });
  }

  void _refresh() => setState(() {
        _reload++;
        if (_calendar) _loadMonth();
      });

  void _loadMonth() {
    final first = DateTime(_focused.year, _focused.month, 1);
    final last = DateTime(_focused.year, _focused.month + 1, 0);
    _month = context
        .read<Services>()
        .appointments
        .search(from: first, to: last, size: 100)
        .then((r) => r.content.where((a) => a.status != 'CANCELLED' && a.status != 'REJECTED').toList());
  }

  Future<void> _book({Patient? patient}) async {
    if (await showBookingDialog(context, patient: patient) && mounted) {
      showSuccess(context, 'Appointment booked');
      _refresh();
    }
  }

  Future<void> _cancel(Appointment a) async {
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final ok = await showFormDialog(
      context: context,
      title: 'Cancel appointment',
      icon: Icons.event_busy_rounded,
      formKey: form,
      submitLabel: 'Cancel appointment',
      onSubmit: () => context.read<Services>().appointments.cancel(a.id, reason.text.trim()),
      builder: (context, _) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${a.patientName} · ${Fmt.date(a.date)} ${Fmt.time(a.startTime)} with ${a.doctorName}'),
          const SizedBox(height: 14),
          AppTextField(controller: reason, label: 'Reason *', maxLines: 2, validator: (v) => Validators.required(v, 'Reason')),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Appointment cancelled');
      _refresh();
    }
  }

  Future<void> _setStatus(Appointment a, String status) async {
    try {
      await context.read<Services>().appointments.setStatus(a.id, status);
      if (mounted) showSuccess(context, 'Marked as ${Fmt.enumLabel(status).toLowerCase()}');
      _refresh();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _answer(Future<bool> Function(BuildContext, Appointment) action, Appointment a) async {
    if (await action(context, a) && mounted) _refresh();
  }

  Future<void> _move(Appointment a) async {
    if (await showRescheduleDialog(context, a, changeDoctor: true) && mounted) {
      showSuccess(context, 'Moved. The doctor is asked to confirm the new time.');
      _refresh();
    }
  }

  Widget _actions(Appointment a) {
    if (a.status == 'PENDING_DOCTOR_APPROVAL') {
      if (_role == Role.doctor) {
        return Wrap(spacing: 6, children: [
          TextButton(
              onPressed: () => _answer(rejectRequest, a),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('Reject')),
          FilledButton(onPressed: () => _answer(acceptRequest, a), child: const Text('Accept')),
        ]);
      }
      if (!_canBook) return const SizedBox.shrink();
      return PopupMenuButton<String>(
        tooltip: 'Actions',
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (v) => switch (v) {
          'accept' => _answer(acceptRequest, a),
          'move' => _move(a),
          _ => _cancel(a),
        },
        itemBuilder: (_) => [
          if (_role == Role.admin) const PopupMenuItem(value: 'accept', child: Text('Accept for the doctor')),
          const PopupMenuItem(value: 'move', child: Text('Move to another time or doctor')),
          const PopupMenuItem(value: 'cancel', child: Text('Cancel')),
        ],
      );
    }
    final active = a.status == 'SCHEDULED' || a.status == 'CHECKED_IN';
    if (!active) {
      // Completed visits: jump to the patient's record or bill the consultation.
      if (a.status != 'COMPLETED') return const SizedBox.shrink();
      final canBill = {Role.admin, Role.accountant}.contains(_role);
      return PopupMenuButton<String>(
        tooltip: 'Actions',
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (v) =>
            context.go(v == 'bill' ? '/app/billing/new?patientId=${a.patientId}' : '/app/patients/${a.patientId}'),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'patient', child: Text('Open patient record')),
          if (canBill) const PopupMenuItem(value: 'bill', child: Text('Create invoice')),
        ],
      );
    }
    return PopupMenuButton<String>(
      tooltip: 'Actions',
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (v) async {
        switch (v) {
          case 'consult':
            context.go('/app/consultation?appointmentId=${a.id}&patientId=${a.patientId}');
          case 'checkin':
            _setStatus(a, 'CHECKED_IN');
          case 'noshow':
            _setStatus(a, 'NO_SHOW');
          case 'reschedule':
            if (await showRescheduleDialog(context, a) && mounted) {
              showSuccess(context, 'Appointment rescheduled');
              _refresh();
            }
          case 'cancel':
            _cancel(a);
        }
      },
      itemBuilder: (_) => [
        if (_role == Role.doctor) const PopupMenuItem(value: 'consult', child: Text('Start consultation')),
        if (a.status == 'SCHEDULED' && _role != Role.doctor) const PopupMenuItem(value: 'checkin', child: Text('Check in')),
        if (a.status == 'SCHEDULED') const PopupMenuItem(value: 'noshow', child: Text('Mark no-show')),
        if (a.status == 'SCHEDULED' && _canBook) const PopupMenuItem(value: 'reschedule', child: Text('Reschedule')),
        if (_canBook) const PopupMenuItem(value: 'cancel', child: Text('Cancel')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(children: [
      PageHeader(
        title: 'Appointments',
        subtitle: _role == Role.doctor ? 'Your consultations' : 'Schedule, track and manage appointments',
        actions: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('List'), icon: Icon(Icons.view_list_rounded)),
              ButtonSegment(value: true, label: Text('Calendar'), icon: Icon(Icons.calendar_month_rounded)),
            ],
            selected: {_calendar},
            onSelectionChanged: (s) => setState(() {
              _calendar = s.first;
              if (_calendar) _loadMonth();
            }),
          ),
          if (_canBook)
            FilledButton.icon(onPressed: _book, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Book appointment')),
        ],
      ),
      AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: _calendar ? _calendarView() : _listView()),
    ]);
  }

  Widget _listView() {
    final service = context.read<Services>().appointments;
    return Column(key: const ValueKey('list'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if ({Role.admin, Role.receptionist}.contains(_role))
        _NeedsAction(
          key: ValueKey('overdue-$_reload'),
          load: (s) => s.overdueRequests(),
          title: (n) => '$n request(s) the doctor has not answered in time',
          button: 'Move',
          onReschedule: _move,
          onCancel: _cancel,
        ),
      if ({Role.admin, Role.receptionist, Role.nurse}.contains(_role))
        _NeedsAction(
          key: ValueKey('resched-$_reload'),
          load: (s) => s.toReschedule(),
          title: (n) => '$n appointment(s) to reschedule: the doctor is on leave',
          button: 'Reschedule',
          onReschedule: (a) async {
            if (await showRescheduleDialog(context, a) && mounted) {
              showSuccess(context, 'Appointment rescheduled');
              _refresh();
            }
          },
          onCancel: _cancel,
        ),
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SearchField(hint: 'Search patient or appointment no', onChanged: (v) => setState(() { _q = v; })),
        SizedBox(
          width: 220,
          child: AppDropdown<String?>(
            label: 'Status',
            value: _status,
            items: const [
              null, 'PENDING_DOCTOR_APPROVAL', 'SCHEDULED', 'CHECKED_IN', 'COMPLETED', 'CANCELLED', 'REJECTED', 'NO_SHOW',
              'PENDING_PAYMENT',
            ],
            itemLabel: (v) => v == null ? 'All statuses' : Fmt.enumLabel(v),
            onChanged: (v) => setState(() { _status = v; }),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final r = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2020),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              initialDateRange: _range,
            );
            if (r != null) setState(() { _range = r; });
          },
          icon: const Icon(Icons.date_range_rounded, size: 18),
          label: Text(_range == null ? 'Any date' : '${Fmt.date(_range!.start)} – ${Fmt.date(_range!.end)}'),
        ),
        if (_range != null) TextButton(onPressed: () => setState(() { _range = null; }), child: const Text('Clear dates')),
      ]),
      const SizedBox(height: 16),
      PagedTable<Appointment>(
        reloadKey: '$_q|$_status|${_range?.start}|${_range?.end}|$_reload',
        loader: (page, size) =>
            service.search(q: _q, status: _status, from: _range?.start, to: _range?.end, page: page, size: size),
        emptyMessage: 'No appointments found',
        emptyIcon: Icons.event_busy_rounded,
        columns: [
          TableCol('Date & time', (a) => Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(Fmt.date(a.date), style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('${Fmt.time(a.startTime)} – ${Fmt.time(a.endTime)}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ])),
          TableCol('Patient', (a) => InkWell(
                onTap: () => context.go('/app/patients/${a.patientId}'),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.patientName, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
                  Text(a.patientNo, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ]),
              )),
          TableCol('Doctor', (a) => Text(a.doctorName)),
          TableCol('Type', (a) => Text(Fmt.enumLabel(a.type))),
          TableCol('Status', (a) => a.needsReschedule && a.status == 'SCHEDULED'
              ? const Tooltip(message: 'The doctor is on leave at this time', child: StatusChip('RESCHEDULE'))
              : StatusChip(a.status)),
          TableCol('Ref', (a) => Text(a.appointmentNo, style: const TextStyle(fontSize: 12))),
          TableCol('', _actions),
        ],
      ),
    ]);
  }

  Widget _calendarView() {
    return FutureBuilder<List<Appointment>>(
      key: const ValueKey('calendar'),
      future: _month,
      builder: (context, snap) {
        final all = snap.data ?? const <Appointment>[];
        List<Appointment> on(DateTime d) => all.where((a) => isSameDay(a.date, d)).toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
        final day = on(_selectedDay);
        return TwoPane(
          leftFlex: 3,
          rightFlex: 2,
          breakpoint: 1000,
          left: SectionCard(
            child: TableCalendar<Appointment>(
              firstDay: DateTime(2020),
              lastDay: DateTime.now().add(const Duration(days: 365)),
              focusedDay: _focused,
              selectedDayPredicate: (d) => isSameDay(d, _selectedDay),
              eventLoader: on,
              startingDayOfWeek: StartingDayOfWeek.monday,
              availableCalendarFormats: const {CalendarFormat.month: 'Month'},
              headerStyle: const HeaderStyle(titleCentered: true, formatButtonVisible: false),
              calendarStyle: CalendarStyle(
                todayDecoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.35), shape: BoxShape.circle),
                selectedDecoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                markerDecoration: const BoxDecoration(color: AppColors.warning, shape: BoxShape.circle),
                markersMaxCount: 3,
              ),
              onDaySelected: (sel, foc) => setState(() {
                _selectedDay = sel;
                _focused = foc;
              }),
              onPageChanged: (foc) => setState(() {
                _focused = foc;
                _loadMonth();
              }),
            ),
          ).entrance(),
          right: SectionCard(
            title: Fmt.date(_selectedDay),
            trailing: Text('${day.length} booked', style: const TextStyle(color: AppColors.textSecondary)),
            child: snap.connectionState != ConnectionState.done
                ? const LoadingView()
                : day.isEmpty
                    ? const EmptyState(message: 'No appointments on this day', icon: Icons.event_available_rounded)
                    : Column(children: [
                        for (final (i, a) in day.indexed)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Container(
                              width: 60,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(8)),
                              child: Text(Fmt.time(a.startTime),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            ),
                            title: Text(a.patientName),
                            subtitle: Text(a.doctorName),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [StatusChip(a.status), _actions(a)]),
                          ).entrance(index: i),
                      ]),
          ).entrance(index: 1),
        );
      },
    );
  }
}

/// Bookings reception has to deal with (doctor on leave, or no answer from the doctor). Shown until each one is
/// moved or cancelled.
class _NeedsAction extends StatefulWidget {
  const _NeedsAction({super.key, required this.load, required this.title, required this.button, required this.onReschedule,
      required this.onCancel});

  final Future<List<Appointment>> Function(AppointmentService s) load;
  final String Function(int count) title;
  final String button;

  final Future<void> Function(Appointment a) onReschedule;
  final Future<void> Function(Appointment a) onCancel;

  @override
  State<_NeedsAction> createState() => _NeedsActionState();
}

class _NeedsActionState extends State<_NeedsAction> {
  late final Future<List<Appointment>> _list = widget.load(context.read<Services>().appointments);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Appointment>>(
        future: _list,
        builder: (context, snap) {
          final list = snap.data ?? const <Appointment>[];
          if (list.isEmpty) return const SizedBox.shrink();
          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.event_repeat_rounded, color: AppColors.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(widget.title(list.length), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 6),
              for (final a in list)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text('${a.patientName} · ${a.doctorName}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${Fmt.dayShort(a.date)} at ${Fmt.time(a.startTime)} · ${a.appointmentNo}'),
                  trailing: Wrap(spacing: 4, children: [
                    TextButton(onPressed: () => widget.onReschedule(a), child: Text(widget.button)),
                    IconButton(
                      tooltip: 'Cancel',
                      onPressed: () => widget.onCancel(a),
                      icon: const Icon(Icons.close_rounded, color: AppColors.danger),
                    ),
                  ]),
                ),
            ]),
          );
        },
      );
}
