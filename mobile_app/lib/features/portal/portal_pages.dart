import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pdf_documents.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/pay_choice.dart';
import '../appointments/booking_dialog.dart';
import 'portal_payments.dart';

DateTime _startOf(Appointment a) {
  final p = a.startTime.split(':');
  return DateTime(a.date.year, a.date.month, a.date.day, int.parse(p[0]), int.parse(p[1]));
}

const _open = {'SCHEDULED', 'PENDING_PAYMENT', 'PENDING_DOCTOR_APPROVAL'};

bool _isUpcoming(Appointment a) =>
    (_open.contains(a.status) || a.status == 'CHECKED_IN') && _startOf(a).isAfter(DateTime.now().subtract(const Duration(hours: 1)));

bool _canCancel(Appointment a) => _open.contains(a.status) && _startOf(a).isAfter(DateTime.now());

/// Books an appointment for the signed-in patient: department → doctor → date → free slot.
/// [doctorId] preselects a doctor, e.g. to book another time after a request was not accepted.
Future<bool> showPortalBookingDialog(BuildContext context, {int? doctorId}) async {
  final services = context.read<Services>();
  List<Department> departments = [];
  List<Map<String, dynamic>> doctors = [];
  try {
    final r = await Future.wait([services.public.departments(), services.public.doctors()]);
    departments = (r[0] as List<Department>).where((d) => d.active).toList();
    doctors = r[1] as List<Map<String, dynamic>>;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
  if (!context.mounted) return false;
  final form = GlobalKey<FormState>();
  final reason = TextEditingController();
  Department? department;
  Map<String, dynamic>? doctor = doctors.where((d) => d['id'] == doctorId).firstOrNull;
  DateTime? date = DateTime.now();
  var datePicked = false;
  String? slot;
  Appointment? booked;
  final ok = await showFormDialog(
    context: context,
    title: 'Book an appointment',
    icon: Icons.event_available_rounded,
    width: 680,
    formKey: form,
    submitLabel: 'Continue',
    onSubmit: () async {
      if (slot == null) throw const UserMessage('Select a time slot');
      booked = await services.portal.book({
        'doctorId': doctor!['id'],
        'date': isoDate(date!),
        'startTime': slot,
        'reason': reason.text.trim(),
      });
    },
    builder: (context, setState) {
      final choices = doctors.where((d) => department == null || d['departmentName'] == department!.name).toList();
      return Form(
        key: form,
        child: FormGrid(children: [
          AppDropdown<Department?>(
            label: 'Department',
            value: department,
            items: [null, ...departments],
            itemLabel: (d) => d?.name ?? 'All departments',
            onChanged: (d) => setState(() {
              department = d;
              if (doctor != null && d != null && doctor!['departmentName'] != d.name) {
                doctor = null;
                slot = null;
              }
            }),
          ),
          AppDropdown<Map<String, dynamic>>(
            key: ValueKey(department?.id),
            label: 'Doctor *',
            value: doctor,
            items: choices,
            itemLabel: (d) => '${d['fullName']} · ${d['specialization']}',
            validator: (v) => v == null ? 'Select a doctor' : null,
            onChanged: (d) => setState(() {
              doctor = d;
              slot = null;
              if (!datePicked) date = DateTime.now();
            }),
          ),
          DateField(
            label: 'Date *',
            value: date,
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 180)),
            onChanged: (d) => setState(() {
              date = d;
              datePicked = true;
              slot = null;
            }),
          ),
          if (doctor != null)
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Consultation fee'),
              child: Text(Fmt.money(asDouble(doctor!['consultationFee'])), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          if (doctor != null)
            FullWidth(DayStrip(
              doctorId: doctor!['id'] as int,
              selected: date,
              loader: (id, from) => services.portal.calendar(id, from),
              onSelected: (d) => setState(() {
                date = d;
                datePicked = true;
                slot = null;
              }),
            )),
          FullWidth(SlotPicker(
            doctorId: doctor?['id'] as int?,
            date: date,
            selected: slot,
            loader: services.portal.availability,
            autoJump: !datePicked,
            onDateChange: (d) => setState(() {
              date = d;
              slot = null;
            }),
            onSelected: (s) => setState(() { slot = s; }),
          )),
          FullWidth(AppTextField(controller: reason, label: 'Reason for visit (optional)', maxLines: 2)),
          const FullWidth(NextStep('you choose how to pay the fee, then the doctor confirms your time.')),
        ]),
      );
    },
  );
  if (!ok || !context.mounted) return ok;
  if (booked?.status == 'PENDING_PAYMENT') {
    // The time is held while the patient chooses how to pay the consultation fee.
    await showBookingPaymentStep(context, booked!);
  } else {
    showSuccess(context, 'Request sent. We tell you here as soon as the doctor confirms.');
  }
  return ok;
}

Future<bool> _cancel(BuildContext context, Appointment a) async {
  final yes = await confirm(context,
      title: 'Cancel appointment?',
      message: 'Cancel your appointment with ${a.doctorName} on ${Fmt.date(a.date)} at ${Fmt.time(a.startTime)}?'
          '${a.status == 'PENDING_PAYMENT' ? '' : ' If you already paid, the hospital decides about the refund and you see it under Payments.'}',
      action: 'Cancel appointment',
      danger: true);
  if (!yes || !context.mounted) return false;
  try {
    await context.read<Services>().portal.cancel(a.id);
    if (context.mounted) showSuccess(context, 'Appointment cancelled');
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

// ---------------------------------------------------------------- Overview

class PortalHomePage extends StatefulWidget {
  const PortalHomePage({super.key});

  @override
  State<PortalHomePage> createState() => _PortalHomePageState();
}

class _PortalHomePageState extends State<PortalHomePage> {
  late Future<_Overview> _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final p = context.read<Services>().portal;
    setState(() {
      _data = () async {
        final (a, rx, labs, inv, news) =
            await (p.appointments(), p.prescriptions(), p.labResults(), p.invoices(), p.notifications()).wait;
        return _Overview(a, rx, labs, inv, news);
      }();
    });
  }

  Future<void> _book() async {
    if (await showPortalBookingDialog(context)) _load();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user!;
    return PageBody(maxWidth: 1600, onRefresh: _load, children: [
      _Hero(name: user.fullName.split(' ').first, onBook: _book),
      const SizedBox(height: 20),
      FutureBuilder<_Overview>(
        future: _data,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const SkeletonDashboard();
          if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _load);
          final d = snap.data!;
          final upcoming = d.appointments.where(_isUpcoming).toList()..sort((a, b) => _startOf(a).compareTo(_startOf(b)));
          final past = d.appointments.where((a) => !_isUpcoming(a)).toList()..sort((a, b) => _startOf(b).compareTo(_startOf(a)));
          final balance = d.invoices.where((i) => i.status != 'CANCELLED').fold<double>(0, (s, i) => s + i.balance);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final n in d.news.take(3)) PortalNoticeCard(n),
            if (d.news.isNotEmpty) const SizedBox(height: 10),
            CardGrid(minItemWidth: 230, maxColumns: 4, children: [
              StatCard(label: 'Upcoming appointments', value: upcoming.length, icon: Icons.event_available_rounded,
                  onTap: () => context.go('/portal/appointments')),
              StatCard(label: 'Prescriptions', value: d.prescriptions.length, icon: Icons.medication_rounded,
                  color: const Color(0xFF14B8A6), onTap: () => context.go('/portal/prescriptions')),
              StatCard(label: 'Lab results ready', value: d.labResults.length, icon: Icons.biotech_rounded,
                  color: AppColors.purple, onTap: () => context.go('/portal/lab-results')),
              StatCard(label: 'Balance due', value: balance, isMoney: true, icon: Icons.account_balance_wallet_rounded,
                  color: balance > 0 ? AppColors.warning : AppColors.success, onTap: () => context.go('/portal/invoices')),
            ]),
            const SizedBox(height: 20),
            TwoPane(
              breakpoint: 1000,
              left: SectionCard(
                title: 'Upcoming appointments',
                trailing: TextButton(onPressed: () => context.go('/portal/appointments'), child: const Text('View all')),
                child: upcoming.isEmpty
                    ? EmptyState(
                        message: 'You have no upcoming appointments',
                        icon: Icons.event_busy_rounded,
                        action: FilledButton.icon(
                            onPressed: _book, icon: const Icon(Icons.add_rounded), label: const Text('Book appointment')),
                      )
                    : Column(children: [
                        for (final (i, a) in upcoming.take(4).indexed)
                          _AppointmentCard(a: a, onChanged: _load).entrance(index: i),
                      ]),
              ).entrance(index: 2),
              right: Column(children: [
                SectionCard(
                  title: 'Latest lab results',
                  trailing: TextButton(onPressed: () => context.go('/portal/lab-results'), child: const Text('All results')),
                  child: d.labResults.isEmpty
                      ? const EmptyState(message: 'No lab results yet', icon: Icons.science_outlined)
                      : Column(children: [for (final t in d.labResults.take(3)) _LabTile(t: t)]),
                ).entrance(index: 3),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Past visits',
                  child: past.isEmpty
                      ? const EmptyState(message: 'No past visits', icon: Icons.history_rounded)
                      : Column(children: [
                          for (final a in past.take(4))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.history_rounded, color: AppColors.primary),
                              title: Text(a.doctorName, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text('${Fmt.date(a.date)} · ${a.departmentName ?? ''}'),
                              trailing: StatusChip(a.status),
                            ),
                        ]),
                ).entrance(index: 4),
              ]),
            ),
          ]);
        },
      ),
    ]);
  }
}

class _Overview {
  _Overview(this.appointments, this.prescriptions, this.labResults, this.invoices, this.news);

  final List<Appointment> appointments;
  final List<Prescription> prescriptions;
  final List<LabTest> labResults;
  final List<Invoice> invoices;
  final List<Map<String, dynamic>> news;
}

/// One piece of news for the patient: what happened and, with a tap, where to deal with it.
class PortalNoticeCard extends StatelessWidget {
  const PortalNoticeCard(this.n, {super.key});

  final Map<String, dynamic> n;

  static (IconData, Color) look(String? severity) => switch (severity) {
        'SUCCESS' => (Icons.check_circle_rounded, AppColors.success),
        'WARNING' => (Icons.error_rounded, AppColors.warning),
        _ => (Icons.info_rounded, AppColors.primary),
      };

  @override
  Widget build(BuildContext context) {
    final (icon, color) = look(n['severity'] as String?);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onTap: () => context.go('${n['route']}'),
        leading: Icon(icon, color: color),
        title: Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${n['message']}'),
        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
      ),
    ).entrance();
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.name, required this.onBook});

  final String name;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final h = DateTime.now().hour;
    final greeting = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: ConstrainedBox(
        // A minimum height, not a fixed one: on narrow phones the buttons wrap onto a second row.
        constraints: const BoxConstraints(minHeight: 200),
        child: Stack(children: [
          const Positioned.fill(child: FadeImage('hero_banner.jpg', alignment: Alignment.centerRight)),
          const Positioned.fill(child: AnimatedBrandGradient()),
          Padding(
            padding: EdgeInsets.all(w < 600 ? 20 : 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('$greeting, $name',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: w < 600 ? 24 : 30, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(DateFormat('EEEE, d MMMM yyyy').format(DateTime.now()), style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 18),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryDark),
                  onPressed: onBook,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Book appointment'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
                  onPressed: () => context.go('/portal/lab-results'),
                  icon: const Icon(Icons.biotech_rounded),
                  label: const Text('My lab results'),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    ).entrance();
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({required this.a, required this.onChanged});

  final Appointment a;
  final VoidCallback onChanged;

  /// What the patient should know or do now, in one line.
  static String? _hint(Appointment a) => switch (a.status) {
        'PENDING_PAYMENT' when a.paymentState == 'CASH' => 'Pay at reception with your code. Then the doctor confirms your time.',
        'PENDING_PAYMENT' when a.paymentState != null => 'Reception is checking your bank slip. Your time is kept.',
        'PENDING_PAYMENT' => 'Pay to keep this time${a.holdUntil == null ? '' : ' (until ${Fmt.dateTime(a.holdUntil)})'}.',
        'PENDING_DOCTOR_APPROVAL' => 'The doctor has been asked to confirm. We tell you here when they answer.',
        'REJECTED' => 'Doctor\'s reason: ${a.cancelReason ?? 'not given'}',
        'CANCELLED' when a.cancelReason != null => a.cancelReason,
        _ => null,
      };

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: HoverLift(
          radius: 14,
          lift: 2,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 60,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Text(DateFormat('MMM').format(a.date).toUpperCase(),
                      style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w700)),
                  Text('${a.date.day}', style: const TextStyle(color: AppColors.primaryDark, fontSize: 22, fontWeight: FontWeight.w800)),
                ]),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.doctorName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('${a.departmentName ?? ''} · ${DateFormat('EEE').format(a.date)} ${Fmt.time(a.startTime)}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  if (a.reason != null && a.reason!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(a.reason!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                    ),
                  if (_hint(a) case final String hint)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(hint, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                    ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    StatusChip(a.paymentState != null && a.status == 'PENDING_PAYMENT' ? 'PENDING_VERIFICATION' : a.status),
                    Text(a.appointmentNo, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    if (a.paymentState != null && a.status == 'PENDING_PAYMENT')
                      TextButton(
                        onPressed: () => context.go('/portal/payments'),
                        child: const Text('See payment'),
                      )
                    else if (a.status == 'PENDING_PAYMENT' && _canCancel(a))
                      FilledButton.icon(
                        style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () => showBookingPaymentStep(context, a).then((_) => onChanged()),
                        icon: const Icon(Icons.payments_rounded, size: 16),
                        label: Text('Pay ${Fmt.money(a.fee)}'),
                      ),
                    if (a.status == 'REJECTED' || (a.status == 'CANCELLED' && a.cancelReason != null))
                      TextButton.icon(
                        onPressed: () async {
                          if (await showPortalBookingDialog(context, doctorId: a.doctorId)) onChanged();
                        },
                        icon: const Icon(Icons.event_repeat_rounded, size: 16),
                        label: const Text('Book another time'),
                      ),
                    if (_canCancel(a))
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: AppColors.danger, visualDensity: VisualDensity.compact),
                        onPressed: () async {
                          if (await _cancel(context, a)) onChanged();
                        },
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('Cancel'),
                      ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _LabTile extends StatelessWidget {
  const _LabTile({required this.t});

  final LabTest t;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(t.abnormal ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
            color: t.abnormal ? AppColors.warning : AppColors.success),
        title: Text(t.testName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(t.reportLocked
            ? 'Report ready · pay ${Fmt.money(t.price)} to view'
            : '${t.resultValue ?? '-'} ${t.unit ?? ''} · ${Fmt.date(t.completedAt)}'),
        trailing: t.reportLocked
            ? IconButton(
                tooltip: 'Pay to view',
                icon: const Icon(Icons.lock_rounded, color: AppColors.warning),
                onPressed: () => context.go('/portal/lab-results'),
              )
            : IconButton(
                tooltip: 'Download PDF',
                icon: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.danger),
                onPressed: () => PdfDocuments.printDoc('lab-${t.requestNo}', (f) => PdfDocuments.labReport(t, f)),
              ),
      );
}

/// Simple async page body used by the portal list pages.
class _PortalList<T> extends StatefulWidget {
  const _PortalList({super.key, required this.title, required this.subtitle, required this.load, required this.builder,
      this.actions = const [], this.top});

  final String title;
  final String subtitle;
  final Widget? top;
  final Future<T> Function(Services s) load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) builder;
  final List<Widget> actions;

  @override
  State<_PortalList<T>> createState() => _PortalListState<T>();
}

class _PortalListState<T> extends State<_PortalList<T>> {
  late Future<T> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => setState(() { _future = widget.load(context.read<Services>()); });

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 1600, onRefresh: _reload, children: [
        PageHeader(title: widget.title, subtitle: widget.subtitle, actions: widget.actions),
        ?widget.top,
        FutureBuilder<T>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Card(child: SkeletonList(rows: 5));
            if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _reload);
            return widget.builder(context, snap.data as T, _reload);
          },
        ),
      ]);
}

// ---------------------------------------------------------------- Appointments

class PortalAppointmentsPage extends StatefulWidget {
  const PortalAppointmentsPage({super.key, this.book = false, this.past = false});

  final bool book;
  final bool past;

  @override
  State<PortalAppointmentsPage> createState() => _PortalAppointmentsPageState();
}

class _PortalAppointmentsPageState extends State<PortalAppointmentsPage> {
  int _key = 0;
  late bool _upcoming = !widget.past;

  @override
  void initState() {
    super.initState();
    if (widget.book) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _book());
    }
  }

  @override
  void didUpdateWidget(PortalAppointmentsPage old) {
    super.didUpdateWidget(old);
    if (old.past != widget.past) _upcoming = !widget.past;
  }

  Future<void> _book() async {
    if (await showPortalBookingDialog(context) && mounted) setState(() { _key++; });
  }

  @override
  Widget build(BuildContext context) => _PortalList<List<Appointment>>(
        key: ValueKey(_key),
        title: 'My appointments',
        subtitle: 'Book, view and cancel your visits',
        actions: [FilledButton.icon(onPressed: _book, icon: const Icon(Icons.add_rounded), label: const Text('Book appointment'))],
        load: (s) => s.portal.appointments(),
        builder: (context, all, reload) {
          final list = all.where((a) => _isUpcoming(a) == _upcoming).toList()
            ..sort((a, b) => _upcoming ? _startOf(a).compareTo(_startOf(b)) : _startOf(b).compareTo(_startOf(a)));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('Upcoming'), icon: Icon(Icons.upcoming_rounded)),
                  ButtonSegment(value: false, label: Text('Past & cancelled'), icon: Icon(Icons.history_rounded)),
                ],
                selected: {_upcoming},
                onSelectionChanged: (v) => setState(() { _upcoming = v.first; }),
              ),
            ),
            const SizedBox(height: 16),
            if (list.isEmpty)
              Card(
                child: EmptyState(
                  message: _upcoming ? 'No upcoming appointments' : 'No past appointments',
                  icon: Icons.event_busy_rounded,
                  action: _upcoming
                      ? FilledButton.icon(onPressed: _book, icon: const Icon(Icons.add_rounded), label: const Text('Book appointment'))
                      : null,
                ),
              )
            else
              _ResponsiveWrap(children: [
                for (final a in list) _AppointmentCard(a: a, onChanged: () => setState(() { _key++; })),
              ]),
          ]);
        },
      );
}

/// Cards in 1-3 columns depending on width.
class _ResponsiveWrap extends StatelessWidget {
  const _ResponsiveWrap({required this.children, this.minWidth = 380});

  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = ((c.maxWidth + 16) / (minWidth + 16)).floor().clamp(1, 3);
        final w = (c.maxWidth - 16 * (cols - 1)) / cols;
        return Wrap(spacing: 16, runSpacing: 0, children: [
          for (final (i, child) in children.indexed) SizedBox(width: w, child: child.entrance(index: i)),
        ]);
      });
}

// ---------------------------------------------------------------- Prescriptions

class PortalPrescriptionsPage extends StatelessWidget {
  const PortalPrescriptionsPage({super.key});

  @override
  Widget build(BuildContext context) => _PortalList<List<Prescription>>(
        title: 'My prescriptions',
        subtitle: 'Medicines prescribed by your doctors',
        load: (s) => s.portal.prescriptions(),
        builder: (context, list, _) => list.isEmpty
            ? const Card(child: EmptyState(message: 'You have no prescriptions yet', icon: Icons.medication_outlined))
            : _ResponsiveWrap(minWidth: 420, children: [
                for (final p in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: HoverLift(
                      color: const Color(0xFF14B8A6),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const Icon(Icons.medication_rounded, color: Color(0xFF14B8A6)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(p.prescriptionNo, style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            StatusChip(p.status),
                          ]),
                          const SizedBox(height: 4),
                          Text('${p.doctorName} · ${Fmt.date(p.createdAt)}',
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                          const Divider(height: 22),
                          for (final it in p.items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${it.medicineName}${it.strength == null ? '' : ' ${it.strength}'}',
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text('${it.dosage} · ${it.frequency} · ${it.durationDays} days',
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                                if (it.instructions != null && it.instructions!.isNotEmpty)
                                  Text(it.instructions!, style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic)),
                              ]),
                            ),
                          if (p.notes != null && p.notes!.isNotEmpty)
                            Text('Note: ${p.notes}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                        ]),
                      ),
                    ),
                  ),
              ]),
      );
}

// ---------------------------------------------------------------- Invoices

class PortalInvoicesPage extends StatelessWidget {
  const PortalInvoicesPage({super.key});

  Future<void> _print(BuildContext context, Invoice summary) async {
    try {
      final inv = await context.read<Services>().portal.invoice(summary.id);
      await PdfDocuments.printDoc('invoice-${inv.invoiceNo}', (f) => PdfDocuments.receipt(inv, f));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => _PortalList<List<Invoice>>(
        title: 'Invoices',
        subtitle: 'Bills for your visits. Pay unpaid bills in cash at reception.',
        top: const PaymentsTabs(invoices: true),
        load: (s) => s.portal.invoices(),
        builder: (context, list, _) => list.isEmpty
            ? const Card(child: EmptyState(message: 'You have no invoices', icon: Icons.receipt_long_outlined))
            : Card(
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  for (final (i, inv) in list.indexed)
                    Container(
                      decoration: BoxDecoration(
                          border: i == 0 ? null : const Border(top: BorderSide(color: AppColors.border))),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.primaryLight,
                          child: Icon(Icons.receipt_long_rounded, color: AppColors.primary),
                        ),
                        title: Text(inv.invoiceNo, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${Fmt.date(inv.createdAt)} · Total ${Fmt.money(inv.total)}'
                              '${inv.balance > 0 ? ' · Due ${Fmt.money(inv.balance)}' : ''}'),
                          if (inv.balance > 0 && inv.status != 'CANCELLED')
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: FilledButton.tonalIcon(
                                onPressed: () => payInvoiceInCash(context, inv),
                                icon: const Icon(Icons.payments_rounded, size: 18),
                                label: const Text('Pay in cash'),
                              ),
                            ),
                        ]),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          StatusChip(inv.status),
                          IconButton(
                            tooltip: 'Download PDF',
                            onPressed: () => _print(context, inv),
                            icon: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.danger),
                          ),
                        ]),
                      ),
                    ).entrance(index: i),
                ]),
              ),
      );
}

// ---------------------------------------------------------------- Profile

class PortalProfilePage extends StatefulWidget {
  const PortalProfilePage({super.key});

  @override
  State<PortalProfilePage> createState() => _PortalProfilePageState();
}

class _PortalProfilePageState extends State<PortalProfilePage> {
  late Future<Patient> _me;
  final _contactForm = GlobalKey<FormState>();
  final _pwForm = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _ecName = TextEditingController();
  final _ecPhone = TextEditingController();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  bool _changing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_phone, _email, _address, _ecName, _ecPhone, _current, _next, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load() {
    setState(() {
      _me = context.read<Services>().portal.me().then((p) {
        _phone.text = p.phone;
        _email.text = p.email ?? '';
        _address.text = p.address ?? '';
        _ecName.text = p.emergencyContactName ?? '';
        _ecPhone.text = p.emergencyContactPhone ?? '';
        return p;
      });
    });
  }

  Future<void> _save() async {
    if (!_contactForm.currentState!.validate()) return;
    setState(() { _saving = true; });
    try {
      await context.read<Services>().portal.updateMe({
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        'address': _address.text.trim(),
        'emergencyContactName': _ecName.text.trim(),
        'emergencyContactPhone': _ecPhone.text.trim(),
      });
      if (mounted) await showSavedAnimation(context, message: 'Contact details saved');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() { _saving = false; });
    }
  }

  Future<void> _changePassword() async {
    if (!_pwForm.currentState!.validate()) return;
    setState(() { _changing = true; });
    try {
      await context.read<AuthState>().changePassword(_current.text, _next.text);
      _current.clear();
      _next.clear();
      _confirm.clear();
      if (mounted) await showSavedAnimation(context, message: 'Password changed');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() { _changing = false; });
    }
  }

  Widget _button(String label, bool busy, VoidCallback onPressed) => Align(
        alignment: Alignment.centerRight,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          child: busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(label),
        ),
      );

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 1600, children: [
        const PageHeader(title: 'My profile', subtitle: 'Your details as recorded by the hospital'),
        FutureBuilder<Patient>(
          future: _me,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Card(child: SkeletonList(rows: 5));
            if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _load);
            final p = snap.data!;
            return TwoPane(
              breakpoint: 1000,
              leftFlex: 2,
              rightFlex: 3,
              left: SectionCard(
                title: 'Personal details',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Avatar(p.fullName, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.fullName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                        Text(p.patientNo, style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  InfoRow('Date of birth', '${Fmt.date(p.dateOfBirth)} (${p.age} yrs)'),
                  InfoRow('Gender', Fmt.enumLabel(p.gender)),
                  InfoRow('NIC', p.nationalId),
                  InfoRow('Blood group', p.bloodGroup),
                  InfoRow('Allergies', p.allergies),
                  InfoRow('Conditions', p.chronicConditions),
                  const SizedBox(height: 8),
                  const Text('To correct your name, date of birth or medical details, please contact reception.',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ]),
              ).entrance(index: 1),
              right: Column(children: [
                SectionCard(
                  title: 'Contact details',
                  child: Form(
                    key: _contactForm,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      FormGrid(children: [
                        AppTextField(controller: _phone, label: 'Phone *', validator: Validators.phone),
                        AppTextField(
                            controller: _email,
                            label: 'Email *',
                            validator: (v) => Validators.required(v, 'Email') ?? Validators.email(v)),
                        FullWidth(AppTextField(controller: _address, label: 'Address', maxLines: 2)),
                        AppTextField(controller: _ecName, label: 'Emergency contact name'),
                        AppTextField(
                            controller: _ecPhone,
                            label: 'Emergency contact phone',
                            validator: (v) => Validators.phone(v, required: false)),
                      ]),
                      const SizedBox(height: 16),
                      _button('Save contact details', _saving, _save),
                    ]),
                  ),
                ).entrance(index: 2),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Change password',
                  child: !(context.watch<AuthState>().user?.hasPassword ?? true)
                      ? const Text('You sign in with Google, so there is no hospital password to change.')
                      : Form(
                    key: _pwForm,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      FormGrid(wideColumns: 2, children: [
                        FullWidth(AppTextField(
                            controller: _current,
                            label: 'Current password',
                            obscure: true,
                            validator: (v) => Validators.required(v, 'Current password'))),
                        AppTextField(controller: _next, label: 'New password', obscure: true, validator: Validators.password),
                        AppTextField(
                            controller: _confirm,
                            label: 'Confirm new password',
                            obscure: true,
                            validator: (v) => v != _next.text ? 'Passwords do not match' : null),
                      ]),
                      const SizedBox(height: 16),
                      _button('Change password', _changing, _changePassword),
                    ]),
                  ),
                ).entrance(index: 3),
              ]),
            );
          },
        ),
      ]);
}
