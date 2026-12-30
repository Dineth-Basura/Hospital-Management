import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/account_page.dart';
import '../../features/admin/audit_page.dart';
import '../../features/admin/users_page.dart';
import '../../features/admissions/admissions_page.dart';
import '../../features/appointments/appointments_page.dart';
import '../../features/auth/login_page.dart';
import '../../features/auth/register_page.dart';
import '../../features/auth/server_page.dart';
import '../../features/portal/portal_lab_docs.dart';
import '../../features/portal/portal_pages.dart';
import '../../features/portal/portal_payments.dart';
import '../../features/portal/portal_shell.dart';
import '../../features/auth/splash_page.dart';
import '../../features/billing/billing_page.dart';
import '../../features/billing/invoice_detail_page.dart';
import '../../features/billing/new_invoice_page.dart';
import '../../features/dashboard/dashboard_page.dart';
import '../../features/departments/departments_page.dart';
import '../../features/doctors/doctors_page.dart';
import '../../features/donations/donate_page.dart';
import '../../features/donations/donations_page.dart';
import '../../features/emr/consultation_page.dart';
import '../../features/emr/records_page.dart';
import '../../features/lab/lab_page.dart';
import '../../features/home/home_page.dart';
import '../../features/patients/patient_detail_page.dart';
import '../../features/patients/patients_page.dart';
import '../../features/payments/payments_page.dart';
import '../../features/pharmacy/pharmacy_page.dart';
import '../../features/reports/reports_page.dart';
import '../../features/staff/staff_page.dart';
import '../../widgets/app_shell.dart';
import '../auth/auth_state.dart';
import 'back_history.dart';
import 'navigation.dart';

CustomTransitionPage<void> _page(GoRouterState state, Widget child) => CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      transitionsBuilder: (context, animation, secondary, child) {
        if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );

GoRoute _r(String path, Widget Function(GoRouterState s) build) =>
    GoRoute(path: path, pageBuilder: (context, state) => _page(state, build(state)));

GoRouter buildRouter(AuthState auth, GlobalKey<NavigatorState> navigatorKey) {
  return GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: '/',
    refreshListenable: auth,
    redirect: (context, state) {
      final loc = state.uri.path;
      final full = state.uri.toString();
      if (auth.status == AuthStatus.unknown || auth.status == AuthStatus.offline) {
        return loc == '/splash' || loc == '/server' ? null : '/splash?next=${Uri.encodeComponent(full)}';
      }
      if (loc == '/splash') {
        final next = state.uri.queryParameters['next'];
        return next == null || next.startsWith('/splash') ? '/' : next;
      }
      final inApp = loc.startsWith('/app');
      final inPortal = loc == '/portal' || loc.startsWith('/portal/');
      if (!auth.isAuthenticated) {
        return inApp || inPortal ? '/login?next=${Uri.encodeComponent(full)}' : null;
      }
      final user = auth.user!;
      if (loc == '/' || loc == '/login' || loc == '/register') {
        final next = state.uri.queryParameters['next'];
        if (next != null && canOpen(user.role, Uri.parse(next).path)) return next;
        return user.role.homePath;
      }
      // Patients use only the portal; staff never see it.
      if (!user.role.isStaff) {
        return inApp ? '/portal' : null;
      }
      if (inPortal) return '/app/dashboard';
      if (inApp) {
        if (user.mustChangePassword && loc != '/app/account') return '/app/account';
        if (!canAccess(user.role, loc)) return '/app/dashboard';
      }
      return null;
    },
    routes: [
      _r('/', (_) => const HomePage()),
      _r('/splash', (_) => const SplashPage()),
      _r('/login', (_) => const BackTo('/', child: LoginPage())),
      _r('/register', (_) => const BackTo('/login', child: RegisterPage())),
      _r('/server', (_) => const BackTo('/', child: ServerPage())),
      _r('/donate', (_) => const BackTo('/', child: DonatePage())),
      _r('/donate/thanks/:token', (s) => BackTo('/', child: DonationThanksPage(
          token: s.pathParameters['token']!, cancelled: s.uri.queryParameters['cancelled'] == '1'))),
      ShellRoute(
        builder: (context, state, child) => PortalShell(uri: state.uri, child: child),
        routes: [
          _r('/portal', (_) => const PortalHomePage()),
          _r('/portal/appointments', (s) => PortalAppointmentsPage(
              book: s.uri.queryParameters['book'] == '1', past: s.uri.queryParameters['tab'] == 'past')),
          _r('/portal/prescriptions', (_) => const PortalPrescriptionsPage()),
          _r('/portal/lab-results', (s) => PortalLabTestsPage(testId: int.tryParse(s.uri.queryParameters['test'] ?? ''))),
          _r('/portal/documents', (_) => const PortalDocumentsPage()),
          _r('/portal/payments', (_) => const PortalPaymentsPage()),
          _r('/portal/payments/:id', (s) => PortalPaymentPage(
              id: int.parse(s.pathParameters['id']!),
              cancelled: s.uri.queryParameters['cancelled'] == '1',
              viewOnly: s.uri.queryParameters['view'] == '1')),
          _r('/portal/invoices', (_) => const PortalInvoicesPage()),
          _r('/portal/profile', (_) => const PortalProfilePage()),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(uri: state.uri, child: child),
        routes: [
          _r('/app/dashboard', (_) => const DashboardPage()),
          _r('/app/patients', (_) => const PatientsPage()),
          _r('/app/patients/:id',
              (s) => PatientDetailPage(id: int.parse(s.pathParameters['id']!), tab: s.uri.queryParameters['tab'])),
          _r('/app/appointments', (_) => const AppointmentsPage()),
          _r('/app/admissions', (_) => const AdmissionsPage()),
          _r('/app/records', (_) => const RecordsPage()),
          _r('/app/consultation', (s) => ConsultationPage(
                patientId: int.tryParse(s.uri.queryParameters['patientId'] ?? ''),
                appointmentId: int.tryParse(s.uri.queryParameters['appointmentId'] ?? ''),
              )),
          _r('/app/lab', (_) => const LabPage()),
          _r('/app/pharmacy', (_) => const PharmacyPage()),
          _r('/app/billing', (_) => const BillingPage()),
          _r('/app/billing/new', (s) => NewInvoicePage(patientId: int.tryParse(s.uri.queryParameters['patientId'] ?? ''))),
          _r('/app/billing/:id', (s) => InvoiceDetailPage(id: int.parse(s.pathParameters['id']!))),
          _r('/app/payments', (s) => PaymentsPage(tab: s.uri.queryParameters['tab'])),
          _r('/app/donations', (_) => const DonationsPage()),
          _r('/app/doctors', (_) => const DoctorsPage()),
          _r('/app/departments', (_) => const DepartmentsPage()),
          _r('/app/staff', (_) => const StaffPage()),
          _r('/app/reports', (s) => ReportsPage(type: s.uri.queryParameters['type'])),
          _r('/app/users', (s) => UsersPage(showPending: s.uri.queryParameters['tab'] == 'pending')),
          _r('/app/audit', (_) => const AuditPage()),
          _r('/app/account', (_) => const AccountPage()),
        ],
      ),
    ],
  );
}
