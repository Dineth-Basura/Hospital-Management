import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/auth_user.dart';
import '../../core/auth/role.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/assistant.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../appointments/request_actions.dart';
import 'attendance_card.dart';
import 'dashboard_kit.dart';
import '../billing/billing_page.dart' show ReadyToBill;
import 'dashboard_panels.dart';

/// What one role sees on the shared dashboard layout.
class DashboardSpec {
  const DashboardSpec({required this.focus, required this.kpis, required this.actions, required this.main, required this.rail});

  /// One line under the greeting describing the role's focus.
  final String focus;
  final List<Kpi> kpis;
  final List<QuickAction> actions;

  /// Primary work area (left / top).
  final List<Widget> main;

  /// Right rail: tasks, alerts, attendance.
  final List<Widget> rail;
}

/// The staff dashboard: one layout (header, KPIs, quick actions, main area, right rail) whose content comes from
/// the signed-in user's role. The backend decides what data each role may read.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<Map<String, dynamic>> _summary;
  int _reload = 0;

  @override
  void initState() {
    super.initState();
    _summary = context.read<Services>().dashboard.summary();
  }

  void _refresh() => setState(() {
        _summary = context.read<Services>().dashboard.summary();
        _reload++;
      });

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user!;
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: PageBody(children: [
        FutureBuilder<Map<String, dynamic>>(
          future: _summary,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const SkeletonDashboard();
            if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _refresh);
            final spec = specFor(user, snap.data!, _reload, _refresh);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DashboardHeader(user: user, focus: spec.focus, onRefresh: _refresh),
              const SizedBox(height: 12),
              const _AskBar(),
              const SizedBox(height: 18),
              KpiRow(kpis: spec.kpis),
              const SizedBox(height: 20),
              QuickActionsStrip(actions: spec.actions),
              const SizedBox(height: 20),
              DashboardLayout(main: spec.main, rail: spec.rail),
            ]);
          },
        ),
      ]),
    );
  }
}

/// The way into the AI assistant from the dashboard.
class _AskBar extends StatelessWidget {
  const _AskBar();

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showStaffAssistant(context),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 12),
              Expanded(
                child: Text('Ask the AI assistant a question', style: TextStyle(color: AppColors.textSecondary)),
              ),
              Icon(Icons.arrow_forward_rounded, color: AppColors.primary, size: 18),
            ]),
          ),
        ),
      );
}

int _n(Map<String, dynamic> d, String k) => asInt(d[k]) ?? 0;

List<MapEntry<String, double>> _series(Map<String, dynamic> d, String k) => ((d[k] as List?) ?? [])
    .map((e) => MapEntry(e['label'] as String, asDouble(e['value'])))
    .toList();

String _day(String iso) => DateFormat('EEE').format(DateTime.parse(iso));

Widget _appointmentTrend(Map<String, dynamic> d) => Panel(
      title: 'Appointments · last 7 days',
      icon: Icons.bar_chart_rounded,
      child: SimpleBarChart(data: _series(d, 'appointmentTrend'), labelFormatter: _day, height: 220),
    );

Widget _revenueTrend(Map<String, dynamic> d) => Panel(
      title: 'Collections · last 7 days',
      icon: Icons.show_chart_rounded,
      color: AppColors.success,
      route: '/app/reports',
      routeLabel: 'Reports',
      child: SimpleLineChart(data: _series(d, 'revenueTrend'), money: true, labelFormatter: _day, height: 220),
    );

Widget _statusDonut(Map<String, dynamic> d) => Panel(
      title: "Today's appointment status",
      icon: Icons.donut_large_rounded,
      color: AppColors.info,
      child: DonutChart(
        data: (d['todaysAppointmentStatus'] as Map<String, dynamic>? ?? {})
            .entries
            .where((e) => asDouble(e.value) > 0)
            .map((e) => MapEntry(e.key, asDouble(e.value)))
            .toList(),
      ),
    );

/// Per-role content of the dashboard: the numbers that need attention, one-tap shortcuts, the work lists and, on the
/// right, alerts and attendance. Every number opens the list it counts.
DashboardSpec specFor(AuthUser user, Map<String, dynamic> d, Object reload, VoidCallback refresh) {
  final revenue = d['revenue'] as Map<String, dynamic>? ?? const {};
  double money(String k) => asDouble(revenue[k]);
  const attendance = AttendanceCard();
  final alerts = AlertsPanel(reloadKey: reload);
  final today = Kpi("Today's appointments", _n(d, 'todaysAppointments'), Icons.event_available_rounded, AppColors.primary,
      caption: '${_n(d, 'todaysCompletedAppointments')} completed', route: '/app/appointments?today=1');
  final waiting = Kpi('Checked in · waiting', _n(d, 'todaysWaiting'), Icons.hourglass_top_rounded, AppColors.warning,
      route: '/app/appointments?status=CHECKED_IN&today=1');
  final toApprove = Kpi('Payments to approve', _n(d, 'paymentsToApprove'), Icons.price_check_rounded, AppColors.success,
      caption: 'Cash and bank slips', route: '/app/payments');
  final refunds = Kpi('Refunds due', _n(d, 'refundsDue'), Icons.undo_rounded, AppColors.danger, route: '/app/payments?tab=refunds');
  final donations = Kpi('Donations this month', asDouble(d['donationsThisMonth']), Icons.volunteer_activism_rounded,
      AppColors.purple, money: true, route: '/app/donations');

  switch (user.role) {
    case Role.doctor:
      return DashboardSpec(
        focus: 'Answer requests, see your patients and check their results.',
        kpis: [
          Kpi('Appointment requests', _n(d, 'myAppointmentRequests'), Icons.mark_email_unread_rounded, AppColors.warning,
              caption: 'Accept or reject', route: '/app/appointments?status=PENDING_DOCTOR_APPROVAL'),
          Kpi('My appointments today', _n(d, 'myTodaysAppointments'), Icons.event_available_rounded, AppColors.primary,
              caption: '${_n(d, 'myWaiting')} waiting · ${_n(d, 'myCompletedToday')} completed', route: '/app/appointments?today=1'),
          Kpi('Results to review', _n(d, 'myResultsToReview'), Icons.science_rounded, AppColors.purple,
              caption: '${_n(d, 'myPendingLabResults')} still in the lab', route: '/app/lab?review=1'),
          Kpi('My inpatients', _n(d, 'myInpatients'), Icons.bed_rounded, AppColors.accent, route: '/app/admissions'),
        ],
        actions: const [
          QuickAction('New consultation', Icons.medical_information_rounded, '/app/consultation',
              primary: true, hint: 'Notes, prescription and lab tests in one place'),
          QuickAction('My schedule', Icons.edit_calendar_rounded, '/app/account', hint: 'Consulting hours and leave'),
        ],
        main: [
          if (_n(d, 'myAppointmentRequests') > 0)
            AppointmentRequestsPanel(doctorId: user.doctorId, reloadKey: reload, onChanged: refresh),
          TodayTimeline(doctorId: user.doctorId, doctorMode: true, reloadKey: reload),
          PanelPair(
            LabQueuePanel(
                title: 'Lab results to review',
                statuses: const ['COMPLETED'],
                mine: true,
                unreviewed: true,
                routeOverride: '/app/lab?review=1',
                resultsMode: true,
                icon: Icons.science_rounded,
                emptyMessage: 'No new results',
                reloadKey: reload),
            PatientUploadsPanel(reloadKey: reload),
          ),
          PanelPair(FollowUpsPanel(reloadKey: reload), InpatientsPanel(mine: true, reloadKey: reload)),
        ],
        rail: [WaitingQueue(doctorId: user.doctorId, doctorMode: true, reloadKey: reload), alerts, attendance],
      );

    case Role.nurse:
      return DashboardSpec(
        focus: 'Inpatients, patients waiting and samples to collect.',
        kpis: [
          Kpi('Inpatients', _n(d, 'activeAdmissions'), Icons.bed_rounded, AppColors.accent, route: '/app/admissions'),
          waiting,
          Kpi('Samples to collect', _n(d, 'pendingLabRequests'), Icons.bloodtype_rounded, AppColors.danger,
              caption: '${_n(d, 'urgentLabPending')} urgent', route: '/app/lab?status=REQUESTED'),
          today,
        ],
        actions: const [
          QuickAction('Check in patient', Icons.how_to_reg_rounded, '/app/appointments?today=1', primary: true),
          QuickAction('Collect sample', Icons.bloodtype_rounded, '/app/lab?status=REQUESTED'),
          QuickAction('Admit patient', Icons.add_home_rounded, '/app/admissions?admit=1'),
        ],
        main: [
          InpatientsPanel(reloadKey: reload),
          PanelPair(
            TodayTimeline(doctorMode: false, reloadKey: reload),
            LabQueuePanel(
                title: 'Samples to collect',
                statuses: const ['REQUESTED'],
                icon: Icons.bloodtype_rounded,
                color: AppColors.danger,
                emptyMessage: 'No samples to collect',
                reloadKey: reload),
          ),
        ],
        rail: [WaitingQueue(doctorMode: false, reloadKey: reload), alerts, attendance],
      );

    case Role.receptionist:
      return DashboardSpec(
        focus: 'Register, book, check in and take payments.',
        kpis: [
          today,
          waiting,
          toApprove,
          Kpi('Doctor has not answered', _n(d, 'overdueRequests'), Icons.schedule_send_rounded, AppColors.danger,
              caption: 'Move to another time or doctor', route: '/app/appointments?status=PENDING_DOCTOR_APPROVAL'),
        ],
        actions: const [
          QuickAction('Register patient', Icons.person_add_alt_1_rounded, '/app/patients?new=1', primary: true),
          QuickAction('Book appointment', Icons.event_rounded, '/app/appointments?book=1'),
          QuickAction('Approve payments', Icons.price_check_rounded, '/app/payments'),
          QuickAction('Open bills', Icons.point_of_sale_rounded, '/app/billing?status=UNPAID'),
        ],
        main: [
          TodayTimeline(doctorMode: false, reloadKey: reload),
          PanelPair(
            PaymentsToApprovePanel(reloadKey: reload),
            InvoicesPanel(title: 'Unpaid bills', statuses: const ['UNPAID', 'PARTIALLY_PAID'], reloadKey: reload),
          ),
        ],
        rail: [WaitingQueue(doctorMode: false, reloadKey: reload), alerts, attendance],
      );

    case Role.labStaff:
      return DashboardSpec(
        focus: 'Urgent requests first, then the oldest. Requests waiting over 24 hours are marked.',
        kpis: [
          Kpi('Samples to collect', _n(d, 'pendingLabRequests'), Icons.bloodtype_rounded, AppColors.warning,
              route: '/app/lab?status=REQUESTED'),
          Kpi('Results to enter', _n(d, 'samplesAwaitingResults'), Icons.science_rounded, AppColors.purple,
              route: '/app/lab?status=SAMPLE_COLLECTED'),
          Kpi('Urgent', _n(d, 'urgentLabPending'), Icons.priority_high_rounded, AppColors.danger, route: '/app/lab'),
        ],
        actions: const [
          QuickAction('Collect sample', Icons.bloodtype_rounded, '/app/lab?status=REQUESTED', primary: true),
          QuickAction('Enter result', Icons.edit_note_rounded, '/app/lab?status=SAMPLE_COLLECTED'),
          QuickAction('Test catalogue', Icons.list_alt_rounded, '/app/lab?tab=1'),
        ],
        main: [
          PanelPair(
            LabQueuePanel(
                title: 'Samples to collect',
                statuses: const ['REQUESTED'],
                icon: Icons.bloodtype_rounded,
                color: AppColors.warning,
                emptyMessage: 'No samples to collect',
                reloadKey: reload),
            LabQueuePanel(
                title: 'Results to enter',
                statuses: const ['SAMPLE_COLLECTED'],
                icon: Icons.edit_note_rounded,
                emptyMessage: 'No results to enter',
                reloadKey: reload),
          ),
        ],
        rail: [alerts, attendance],
      );

    case Role.pharmacist:
      return DashboardSpec(
        focus: 'Prescriptions to dispense and stock that needs attention.',
        kpis: [
          Kpi('To dispense', _n(d, 'pendingPrescriptions'), Icons.medication_rounded, AppColors.primary, route: '/app/pharmacy'),
          Kpi('Low stock', _n(d, 'lowStockCount'), Icons.inventory_2_rounded, AppColors.warning, route: '/app/pharmacy?tab=2'),
          Kpi('Expiring / expired', _n(d, 'expiringBatchCount'), Icons.event_busy_rounded, AppColors.danger,
              route: '/app/pharmacy?tab=2'),
        ],
        actions: const [
          QuickAction('Dispense', Icons.medication_rounded, '/app/pharmacy', primary: true),
          QuickAction('Add stock', Icons.add_box_rounded, '/app/pharmacy?tab=1', hint: 'Receive a batch in Inventory'),
          QuickAction('Stock movements', Icons.swap_vert_rounded, '/app/pharmacy?tab=3'),
        ],
        main: [
          PrescriptionsQueuePanel(reloadKey: reload),
          StockAlertsPanel(reloadKey: reload),
        ],
        rail: [alerts, attendance],
      );

    case Role.accountant:
      return DashboardSpec(
        focus: 'Collections, open invoices, approvals and refunds.',
        kpis: [
          Kpi('Collected today', money('collectedToday'), Icons.payments_rounded, AppColors.success, money: true,
              caption: 'This month ${Fmt.money(money('collectedThisMonth'))}', route: '/app/reports'),
          Kpi('Outstanding', money('outstanding'), Icons.pending_actions_rounded, AppColors.warning, money: true,
              caption: '${_n(d, 'unpaidInvoices')} open invoices', route: '/app/billing?status=UNPAID'),
          Kpi('Ready to bill', _n(d, 'readyToBill'), Icons.receipt_rounded, AppColors.info,
              caption: 'Patients not invoiced yet', route: '/app/billing?tab=ready'),
          toApprove,
          refunds,
          donations,
        ],
        actions: const [
          QuickAction('Create invoice', Icons.receipt_rounded, '/app/billing?tab=ready', primary: true,
              hint: 'Pick a patient with completed services'),
          QuickAction('Record payment', Icons.point_of_sale_rounded, '/app/billing?status=UNPAID', hint: 'Open an invoice to take a payment'),
          QuickAction('Finance reports', Icons.insights_rounded, '/app/reports'),
        ],
        main: [
          _revenueTrend(d),
          PanelPair(
            Panel(
              title: 'Ready to bill',
              icon: Icons.pending_actions_rounded,
              color: AppColors.purple,
              count: _n(d, 'readyToBill'),
              route: '/app/billing?tab=ready',
              child: ReadyToBill(key: ValueKey('ready-$reload'), canCreate: true, limit: 6, compact: true),
            ),
            InvoicesPanel(title: 'Unpaid & partly paid', statuses: const ['UNPAID', 'PARTIALLY_PAID'], reloadKey: reload),
          ),
        ],
        rail: [PaymentsToApprovePanel(reloadKey: reload), alerts, attendance],
      );

    case Role.admin:
    case Role.patient:
      return DashboardSpec(
        focus: 'Activity, money, staff and what needs attention.',
        kpis: [
          today,
          Kpi('Revenue this month', money('collectedThisMonth'), Icons.payments_rounded, AppColors.success, money: true,
              caption: 'Today ${Fmt.money(money('collectedToday'))}', route: '/app/reports?type=revenue'),
          donations,
          toApprove,
          refunds,
          Kpi('Total patients', _n(d, 'totalPatients'), Icons.people_alt_rounded, AppColors.primary,
              caption: '+${_n(d, 'newPatientsToday')} today', route: '/app/patients'),
          Kpi('Inpatients', _n(d, 'activeAdmissions'), Icons.bed_rounded, AppColors.accent, route: '/app/admissions'),
          Kpi('Staff present', _n(d, 'staffPresentToday'), Icons.badge_rounded, AppColors.primaryDark,
              caption: 'of ${_n(d, 'activeEmployees')} employees', route: '/app/staff?tab=1'),
        ],
        actions: const [
          QuickAction('Add user', Icons.person_add_alt_1_rounded, '/app/users?new=1', primary: true),
          QuickAction('Illness & medicines', Icons.vaccines_rounded, '/app/reports?type=dispensed',
              hint: 'What patients had and which medicines they got'),
          QuickAction('Reports', Icons.insights_rounded, '/app/reports'),
          QuickAction('Audit log', Icons.policy_rounded, '/app/audit'),
        ],
        main: [
          PanelPair(_appointmentTrend(d), _revenueTrend(d)),
          PanelPair(StaffOnDutyPanel(reloadKey: reload), LeaveRequestsPanel(reloadKey: reload)),
        ],
        rail: [alerts, _statusDonut(d), attendance],
      );
  }
}
