import 'package:flutter/material.dart';

import '../auth/role.dart';

class NavItem {
  const NavItem(this.path, this.label, this.icon, this.roles, {this.section = 'Overview'});

  final String path;
  final String label;
  final IconData icon;
  final Set<Role> roles;
  final String section;
}

const _all = {Role.admin, Role.doctor, Role.nurse, Role.receptionist, Role.labStaff, Role.pharmacist, Role.accountant};

/// Single source of truth for which role may open which screen (mirrors backend @PreAuthorize rules).
const List<NavItem> navItems = [
  NavItem('/app/dashboard', 'Dashboard', Icons.space_dashboard_rounded, _all),
  NavItem('/app/patients', 'Patients', Icons.people_alt_rounded,
      {Role.admin, Role.doctor, Role.nurse, Role.receptionist, Role.labStaff, Role.pharmacist, Role.accountant},
      section: 'Patient care'),
  NavItem('/app/appointments', 'Appointments', Icons.event_available_rounded,
      {Role.admin, Role.doctor, Role.nurse, Role.receptionist}, section: 'Patient care'),
  NavItem('/app/admissions', 'Inpatients', Icons.bed_rounded, {Role.admin, Role.doctor, Role.nurse, Role.receptionist},
      section: 'Patient care'),
  NavItem('/app/records', 'Medical Records', Icons.medical_information_rounded, {Role.admin, Role.doctor, Role.nurse},
      section: 'Patient care'),
  NavItem('/app/lab', 'Laboratory', Icons.biotech_rounded, {Role.admin, Role.labStaff, Role.doctor, Role.nurse},
      section: 'Services'),
  NavItem('/app/pharmacy', 'Pharmacy', Icons.medication_rounded, {Role.admin, Role.pharmacist}, section: 'Services'),
  NavItem('/app/billing', 'Billing', Icons.receipt_long_rounded, {Role.admin, Role.accountant, Role.receptionist},
      section: 'Services'),
  NavItem('/app/payments', 'Payments', Icons.price_check_rounded, {Role.admin, Role.accountant, Role.receptionist},
      section: 'Services'),
  NavItem('/app/donations', 'Donations', Icons.volunteer_activism_rounded, {Role.admin, Role.accountant}, section: 'Services'),
  NavItem('/app/doctors', 'Doctors', Icons.medical_services_rounded, {Role.admin, Role.receptionist, Role.nurse},
      section: 'Administration'),
  NavItem('/app/departments', 'Departments', Icons.apartment_rounded, {Role.admin}, section: 'Administration'),
  NavItem('/app/staff', 'Staff', Icons.badge_rounded, {Role.admin}, section: 'Administration'),
  NavItem('/app/reports', 'Reports', Icons.insights_rounded,
      {Role.admin, Role.receptionist, Role.accountant, Role.pharmacist, Role.labStaff}, section: 'Administration'),
  NavItem('/app/users', 'Users & Roles', Icons.admin_panel_settings_rounded, {Role.admin}, section: 'Administration'),
  NavItem('/app/audit', 'Audit Log', Icons.policy_rounded, {Role.admin}, section: 'Administration'),
  NavItem('/app/account', 'My Account', Icons.person_rounded, _all, section: 'Account'),
];

/// Extra routes not shown in the sidebar, keyed by path prefix.
const Map<String, Set<Role>> hiddenRoutes = {
  '/app/consultation': {Role.doctor},
  '/app/billing/new': {Role.admin, Role.accountant},
};

bool canAccess(Role role, String location) {
  for (final e in hiddenRoutes.entries) {
    if (location.startsWith(e.key)) return e.value.contains(role);
  }
  NavItem? best;
  for (final item in navItems) {
    if (location == item.path || location.startsWith('${item.path}/')) {
      if (best == null || item.path.length > best.path.length) best = item;
    }
  }
  return best != null && best.roles.contains(role);
}

/// Whether [role] may open [location] anywhere in the app (staff area or patient portal).
bool canOpen(Role role, String location) {
  if (location == '/portal' || location.startsWith('/portal/')) return !role.isStaff;
  if (location.startsWith('/app')) return role.isStaff && canAccess(role, location);
  return false;
}

List<NavItem> itemsFor(Role role) => navItems.where((i) => i.roles.contains(role)).toList();

/// Page title for the top bar (sidebar label, or a name for pages that are not in the sidebar).
String titleFor(String location) {
  if (location.startsWith('/app/consultation')) return 'Consultation';
  if (location.startsWith('/app/billing/new')) return 'New invoice';
  if (RegExp(r'^/app/patients/\d+').hasMatch(location)) return 'Patient details';
  if (RegExp(r'^/app/billing/\d+').hasMatch(location)) return 'Invoice';
  NavItem? best;
  for (final item in navItems) {
    if (location == item.path || location.startsWith('${item.path}/')) {
      if (best == null || item.path.length > best.path.length) best = item;
    }
  }
  return best?.label ?? 'MediCare HMS';
}

/// Sidebar section of the page at [location] (shown as a breadcrumb).
String sectionFor(String location) {
  for (final item in navItems) {
    if (location == item.path || location.startsWith('${item.path}/')) return item.section;
  }
  return 'Overview';
}
