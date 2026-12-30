enum Role {
  admin('ADMIN', 'Administrator'),
  doctor('DOCTOR', 'Doctor'),
  nurse('NURSE', 'Nurse'),
  receptionist('RECEPTIONIST', 'Receptionist'),
  labStaff('LAB_STAFF', 'Laboratory Staff'),
  pharmacist('PHARMACIST', 'Pharmacist'),
  accountant('ACCOUNTANT', 'Accountant'),

  /// Patient-portal account. Never offered in staff role pickers.
  patient('PATIENT', 'Patient');

  const Role(this.code, this.label);

  final String code;
  final String label;

  bool get isStaff => this != Role.patient;

  /// Roles that belong to hospital staff (every role except [patient]).
  static List<Role> get staff => values.where((r) => r.isStaff).toList();

  /// Roles a person may request when signing up as staff (no administrator).
  static List<Role> get requestable => staff.where((r) => r != Role.admin).toList();

  /// Landing route after sign-in.
  String get homePath => isStaff ? '/app/dashboard' : '/portal';

  static Role fromCode(String code) =>
      Role.values.firstWhere((r) => r.code == code, orElse: () => throw ArgumentError('Unknown role $code'));
}
