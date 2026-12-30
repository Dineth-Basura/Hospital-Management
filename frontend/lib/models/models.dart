import 'common.dart';

export 'common.dart';

class Department {
  Department({required this.id, required this.name, required this.code, this.description, this.location, this.active = true});

  final int id;
  final String name;
  final String code;
  final String? description;
  final String? location;
  final bool active;

  factory Department.fromJson(Map<String, dynamic> j) => Department(
        id: j['id'], name: j['name'], code: j['code'], description: j['description'], location: j['location'],
        active: j['active'] ?? true);

  Map<String, dynamic> toJson() =>
      {'name': name, 'code': code, 'description': description, 'location': location, 'active': active};
}

class Doctor {
  Doctor(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get firstName => j['firstName'];
  String get lastName => j['lastName'];
  String get fullName => j['fullName'];
  String get specialization => j['specialization'];
  String? get qualifications => j['qualifications'];
  String get licenseNo => j['licenseNo'];
  String? get phone => j['phone'];
  String? get email => j['email'];
  double get consultationFee => asDouble(j['consultationFee']);
  int? get experienceYears => j['experienceYears'];
  int? get departmentId => j['departmentId'];
  String? get departmentName => j['departmentName'];
  bool get active => j['active'] ?? true;
  String? get username => j['username'];

  /// The doctor accepts or rejects bookings made by reception as well.
  bool get requireApproval => j['requireApproval'] ?? false;
}

class Patient {
  Patient(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get patientNo => j['patientNo'];
  String get fullName => j['fullName'];
  String get firstName => j['firstName'];
  String get lastName => j['lastName'];
  DateTime get dateOfBirth => DateTime.parse(j['dateOfBirth']);
  int get age => j['age'];
  String get gender => j['gender'];
  String? get nationalId => j['nationalId'];
  String get phone => j['phone'];
  String? get email => j['email'];
  String? get address => j['address'];
  String? get bloodGroup => j['bloodGroup'];
  String? get emergencyContactName => j['emergencyContactName'];
  String? get emergencyContactPhone => j['emergencyContactPhone'];
  String? get allergies => j['allergies'];
  String? get chronicConditions => j['chronicConditions'];
  DateTime? get createdAt => asDate(j['createdAt']);
}

class Appointment {
  Appointment(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get appointmentNo => j['appointmentNo'];
  int get patientId => j['patientId'];
  String get patientNo => j['patientNo'];
  String get patientName => j['patientName'];
  int get doctorId => j['doctorId'];
  String get doctorName => j['doctorName'];
  String? get departmentName => j['departmentName'];
  DateTime get date => DateTime.parse(j['date']);
  String get startTime => (j['startTime'] as String).substring(0, 5);
  String get endTime => (j['endTime'] as String).substring(0, 5);
  String get type => j['type'];
  String get status => j['status'];
  String? get reason => j['reason'];
  String? get cancelReason => j['cancelReason'];
  double get fee => asDouble(j['fee']);
  bool get needsReschedule => j['needsReschedule'] ?? false;

  /// When the doctor was asked to accept the booking, and until when an unpaid booking is kept.
  DateTime? get requestedAt => asDate(j['requestedAt']);
  DateTime? get holdUntil => asDate(j['holdUntil']);

  /// Portal only: CASH or BANK_SLIP while staff still have to approve that payment.
  String? get paymentState => j['paymentState'];
}

class Admission {
  Admission(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get admissionNo => j['admissionNo'];
  int get patientId => j['patientId'];
  String get patientNo => j['patientNo'];
  String get patientName => j['patientName'];
  String get doctorName => j['doctorName'];
  String? get departmentName => j['departmentName'];
  String get ward => j['ward'];
  String get bedNo => j['bedNo'];
  DateTime get admittedAt => asDate(j['admittedAt'])!;
  DateTime? get dischargedAt => asDate(j['dischargedAt']);
  String? get reason => j['reason'];
  String? get dischargeSummary => j['dischargeSummary'];
  String get status => j['status'];
  double get dailyRate => asDouble(j['dailyRate']);
  int get days => asInt(j['days'])!;
}

class PrescriptionItem {
  PrescriptionItem(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  int get medicineId => j['medicineId'];
  String get medicineName => j['medicineName'];
  String? get strength => j['strength'];
  String get dosage => j['dosage'];
  String get frequency => j['frequency'];
  int get durationDays => j['durationDays'];
  int get quantity => j['quantity'];
  int get dispensedQuantity => j['dispensedQuantity'];
  int get remaining => quantity - dispensedQuantity;
  String? get instructions => j['instructions'];
  double get unitPrice => asDouble(j['unitPrice']);
  int get stockQuantity => j['stockQuantity'];
}

class Prescription {
  Prescription(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get prescriptionNo => j['prescriptionNo'];
  int get patientId => j['patientId'];
  String get patientNo => j['patientNo'];
  String get patientName => j['patientName'];
  String get doctorName => j['doctorName'];
  String get status => j['status'];
  String? get notes => j['notes'];
  DateTime? get createdAt => asDate(j['createdAt']);
  List<PrescriptionItem> get items => (j['items'] as List).map((e) => PrescriptionItem(e)).toList();
}

class MedicalRecord {
  MedicalRecord(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  int get patientId => j['patientId'];
  String get patientName => j['patientName'];
  String get patientNo => j['patientNo'];
  int get doctorId => j['doctorId'];
  String get doctorName => j['doctorName'];
  DateTime get visitDate => DateTime.parse(j['visitDate']);
  DateTime? get editedAt => asDate(j['editedAt']);
  String? get chiefComplaint => j['chiefComplaint'];
  String? get symptoms => j['symptoms'];
  String get diagnosis => j['diagnosis'];
  String? get treatment => j['treatment'];
  String? get notes => j['notes'];
  String? get bloodPressure => j['bloodPressure'];
  int? get pulseRate => j['pulseRate'];
  double? get temperature => j['temperature'] == null ? null : asDouble(j['temperature']);
  double? get weightKg => j['weightKg'] == null ? null : asDouble(j['weightKg']);
  String? get followUpDate => j['followUpDate'];
  List<Prescription> get prescriptions => (j['prescriptions'] as List).map((e) => Prescription(e)).toList();
}

class LabTestType {
  LabTestType(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get code => j['code'];
  String get name => j['name'];
  String? get category => j['category'];
  String? get sampleType => j['sampleType'];
  String? get normalRange => j['normalRange'];
  String? get unit => j['unit'];
  double get price => asDouble(j['price']);
  int? get turnaroundHours => j['turnaroundHours'];
  bool get active => j['active'] ?? true;
}

class LabTest {
  LabTest(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get requestNo => j['requestNo'];
  int get patientId => j['patientId'];
  String get patientNo => j['patientNo'];
  String get patientName => j['patientName'];
  int? get patientAge => j['patientAge'];
  String? get patientGender => j['patientGender'];
  String get doctorName => j['doctorName'];
  String get testName => j['testName'];
  String? get category => j['category'];
  String? get sampleType => j['sampleType'];
  String? get normalRange => j['normalRange'];
  String? get unit => j['unit'];
  String get priority => j['priority'];
  String get status => j['status'];
  String? get clinicalNotes => j['clinicalNotes'];
  String? get sampleId => j['sampleId'];
  DateTime? get sampleCollectedAt => asDate(j['sampleCollectedAt']);
  String? get resultValue => j['resultValue'];
  String? get resultNotes => j['resultNotes'];
  bool get abnormal => j['abnormal'] ?? false;
  DateTime? get completedAt => asDate(j['completedAt']);
  String? get performedBy => j['performedBy'];
  double get price => asDouble(j['price']);
  DateTime? get requestedAt => asDate(j['requestedAt']);
  int get doctorId => j['doctorId'];
  String? get doctorSpecialization => j['doctorSpecialization'];
  String? get sampleCollectedBy => j['sampleCollectedBy'];
  int? get recordId => j['recordId'];
  int? get appointmentId => j['appointmentId'];
  DateTime? get visitDate => asDate(j['visitDate']);
  DateTime? get reviewedAt => asDate(j['reviewedAt']);
  String? get reviewedBy => j['reviewedBy'];
  String? get doctorComment => j['doctorComment'];
  bool get reviewed => reviewedAt != null;
  bool get paidOnline => j['paidOnline'] ?? false;
  bool get billed => j['billed'] ?? false;

  /// Patient portal only: the report is ready but must be paid for before the result is shown.
  bool get reportLocked => j['reportLocked'] ?? false;

  /// "Dr. A Perera (Cardiology)" for reports and lists.
  String get orderedBy => doctorSpecialization == null || doctorSpecialization!.isEmpty
      ? doctorName
      : '$doctorName ($doctorSpecialization)';
}

/// A patient's payment: online through PayHere, cash at reception or a bank slip.
class OnlinePayment {
  OnlinePayment(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get orderId => j['orderId'];
  String get purpose => j['purpose'];
  bool get isAppointment => purpose == 'APPOINTMENT';
  bool get isLab => purpose == 'LAB';
  bool get isInvoice => purpose == 'INVOICE';
  String get description => j['description'] ?? '';
  double get amount => asDouble(j['amount']);
  String get currency => j['currency'] ?? 'LKR';
  String get status => j['status'];
  String? get statusMessage => j['statusMessage'];
  int? get appointmentId => j['appointmentId'];
  int? get invoiceId => j['invoiceId'];
  List<int> get labTestIds => ((j['labTestIds'] as List?) ?? const []).cast<int>();
  DateTime? get createdAt => asDate(j['createdAt']);
  DateTime? get expiresAt => asDate(j['expiresAt']);
  DateTime? get paidAt => asDate(j['paidAt']);
  String? get payherePaymentId => j['payherePaymentId'];

  /// Relative link (/pay/...) to PayHere's checkout while the payment can still be made.
  String? get checkoutUrl => j['checkoutUrl'];
  bool get simulateAvailable => j['simulateAvailable'] ?? false;
  String get method => j['method'] ?? 'PAYHERE';
  bool get isPayHere => method == 'PAYHERE';

  /// The patient went to PayHere's page for this payment, so it may already be paid there.
  bool get checkoutOpened => j['checkoutOpened'] ?? false;
  bool get pending => status == 'PENDING';
  bool get waitingForStaff => status == 'PENDING_VERIFICATION';
  bool get paid => status == 'SUCCESS';
}

/// What the app needs to know before asking a patient to pay.
class PaymentSettings {
  PaymentSettings(this.j);

  final Map<String, dynamic> j;

  bool get payHereReady => j['configured'] ?? false;
  bool get sandbox => j['sandbox'] ?? false;
  int get holdMinutes => asInt(j['holdMinutes']) ?? 15;
  int get cashHoldHours => asInt(j['cashHoldHours']) ?? 24;
  String get bankDetails => j['bankDetails'] ?? '';
}

/// A payment as reception, accounts and administrators see it.
class StaffPayment {
  StaffPayment(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get reference => j['orderId'];
  String get purpose => j['purpose'];
  String get description => j['description'] ?? '';
  double get amount => asDouble(j['amount']);
  String get method => j['method'];
  String get status => j['status'];
  String? get statusMessage => j['statusMessage'];
  int? get patientId => j['patientId'];
  String? get patientNo => j['patientNo'];
  String get payerName => j['payerName'] ?? '-';
  String? get payerPhone => j['payerPhone'];
  int? get invoiceId => j['invoiceId'];
  DateTime? get createdAt => asDate(j['createdAt']);
  DateTime? get expiresAt => asDate(j['expiresAt']);
  DateTime? get paidAt => asDate(j['paidAt']);
  bool get checkoutOpened => j['checkoutOpened'] ?? false;
  bool get hasSlip => j['hasSlip'] ?? false;
  String? get slipName => j['slipName'];
  String? get slipType => j['slipType'];
  String? get slipBank => j['slipBank'];
  String? get slipReference => j['slipReference'];
  String? get slipDate => j['slipDate'];
}

/// The donor's own view of a donation (opened with its private link).
class PublicDonation {
  PublicDonation(this.j);

  final Map<String, dynamic> j;

  String get token => j['token'];
  String get reference => j['reference'];
  String get purpose => j['purpose'];
  double get amount => asDouble(j['amount']);
  String get method => j['method'];
  String get status => j['status'];
  String? get statusMessage => j['statusMessage'];
  String? get donorName => j['donorName'];
  DateTime? get createdAt => asDate(j['createdAt']);
  DateTime? get paidAt => asDate(j['paidAt']);
  String? get checkoutUrl => j['checkoutUrl'];
  bool get simulateAvailable => j['simulateAvailable'] ?? false;
}

class Medicine {
  Medicine(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get code => j['code'];
  String get name => j['name'];
  String? get genericName => j['genericName'];
  String? get category => j['category'];
  String? get form => j['form'];
  String? get strength => j['strength'];
  String? get manufacturer => j['manufacturer'];
  double get unitPrice => asDouble(j['unitPrice']);
  int get reorderLevel => j['reorderLevel'];
  int get stockQuantity => j['stockQuantity'];
  bool get lowStock => j['lowStock'] ?? false;
  bool get active => j['active'] ?? true;
  String get display => strength == null ? name : '$name $strength';
}

class MedicineBatch {
  MedicineBatch(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  int get medicineId => j['medicineId'];
  String get medicineName => j['medicineName'];
  String get batchNo => j['batchNo'];
  DateTime get expiryDate => DateTime.parse(j['expiryDate']);
  int get quantity => j['quantity'];
  int get initialQuantity => j['initialQuantity'];
  String? get supplier => j['supplier'];
  bool get expired => j['expired'] ?? false;
  int get daysToExpiry => asInt(j['daysToExpiry'])!;
}

class ChargeLine {
  ChargeLine(this.j);

  final Map<String, dynamic> j;

  String get sourceType => j['sourceType'];
  int get sourceId => j['sourceId'];
  String get category => j['category'];
  String get description => j['description'];
  int get quantity => j['quantity'];
  double get unitPrice => asDouble(j['unitPrice']);
  double get amount => asDouble(j['amount']);
  String get key => '$sourceType-$sourceId';
  DateTime? get date => asDate(j['date']);
}

class Invoice {
  Invoice(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get invoiceNo => j['invoiceNo'];
  int get patientId => j['patientId'];
  String get patientNo => j['patientNo'];
  String get patientName => j['patientName'];
  String? get patientPhone => j['patientPhone'];
  String get status => j['status'];
  double get subtotal => asDouble(j['subtotal']);
  double get discount => asDouble(j['discount']);
  double get taxPercent => asDouble(j['taxPercent']);
  double get taxAmount => asDouble(j['taxAmount']);
  double get total => asDouble(j['total']);
  double get paidAmount => asDouble(j['paidAmount']);
  double get balance => asDouble(j['balance']);
  String? get notes => j['notes'];
  String? get createdBy => j['createdBy'];
  DateTime? get createdAt => asDate(j['createdAt']);
  List<Map<String, dynamic>> get items => ((j['items'] as List?) ?? []).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get payments => ((j['payments'] as List?) ?? []).cast<Map<String, dynamic>>();
}

class Employee {
  Employee(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get employeeNo => j['employeeNo'];
  String get fullName => j['fullName'];
  String get designation => j['designation'];
  String get staffType => j['staffType'];
  String? get departmentName => j['departmentName'];
  int? get departmentId => j['departmentId'];
  String? get phone => j['phone'];
  String? get email => j['email'];
  bool get active => j['active'] ?? true;
  String? get username => j['username'];
}

class LeaveRecord {
  LeaveRecord(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get employeeName => j['employeeName'];
  String get employeeNo => j['employeeNo'];
  String get leaveType => j['leaveType'];
  DateTime get startDate => DateTime.parse(j['startDate']);
  DateTime get endDate => DateTime.parse(j['endDate']);
  int get days => asInt(j['days'])!;
  String? get reason => j['reason'];
  String get status => j['status'];
  String? get reviewedBy => j['reviewedBy'];
  String? get reviewNote => j['reviewNote'];
}

class AppUser {
  AppUser(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get username => j['username'];
  String get fullName => j['fullName'];
  String? get email => j['email'];
  String? get phone => j['phone'];
  String get role => j['role'];
  bool get enabled => j['enabled'] ?? true;
  bool get locked => j['locked'] ?? false;
  DateTime? get lastLoginAt => asDate(j['lastLoginAt']);
}

/// Staff sign-up waiting for administrator approval.
class PendingUser {
  PendingUser(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'];
  String get username => j['username'];
  String get fullName => j['fullName'];
  String? get email => j['email'];
  String? get phone => j['phone'];
  String get requestedRole => j['requestedRole'];
  DateTime? get requestedAt => asDate(j['requestedAt']);
}

class ReportData {
  ReportData(this.j);

  final Map<String, dynamic> j;

  String get title => j['title'];
  List<MapEntry<String, double>> get metrics =>
      (j['metrics'] as List).map((m) => MapEntry(m['label'] as String, asDouble(m['value']))).toList();
  String get chartTitle => j['chartTitle'];
  List<MapEntry<String, double>> get chart =>
      (j['chart'] as List).map((m) => MapEntry(m['label'] as String, asDouble(m['value']))).toList();
  List<String> get columns => (j['columns'] as List).cast<String>();
  List<List<String>> get rows => (j['rows'] as List).map((r) => (r as List).map((c) => '$c').toList()).toList();
}

/// Whether the AI assistant can be used, with example questions for the person asking.
class AssistantStatus {
  AssistantStatus(Map<String, dynamic> j)
      : available = j['available'] == true,
        examples = (j['examples'] as List? ?? const []).cast<String>(),
        message = j['message'] as String?;

  final bool available;
  final List<String> examples;
  final String? message;
}
