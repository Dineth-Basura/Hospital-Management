import '../core/network/api_client.dart';
import '../models/models.dart';

typedef Json = Map<String, dynamic>;

String _d(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Formats a date as ISO yyyy-MM-dd for the API.
String isoDate(DateTime d) => _d(d);

class PublicService {
  PublicService(this._api);

  final ApiClient _api;

  Future<List<Department>> departments() async =>
      (await _api.get<List>('/public/departments')).map((e) => Department.fromJson(e)).toList();

  Future<List<Json>> doctors() async => (await _api.get<List>('/public/doctors')).cast<Json>();

  /// Public settings, e.g. whether staff self-registration is switched on.
  Future<Json> config() => _api.get<Json>('/public/config');

  /// Whether the server has the Android app to download.
  Future<bool> androidAppAvailable() async => (await _api.get<Json>('/public/mobile-app'))['available'] == true;

  // ------------------------------------------------------------ donations

  /// {purposes, minAmount, currency, onlineAvailable, sandbox, bankDetails}
  Future<Json> donationSettings() => _api.get<Json>('/public/donations/settings');

  Future<PublicDonation> donate(Json body) async =>
      PublicDonation(await _api.post<Json>('/public/donations', body: body, noAuth: true));

  Future<PublicDonation> donateWithSlip(Json fields, List<int> bytes, String filename) async =>
      PublicDonation(await _api.upload<Json>('/public/donations/slip', bytes: bytes, filename: filename, fields: fields));

  Future<PublicDonation> donation(String token) async => PublicDonation(await _api.get<Json>('/public/donations/$token'));

  /// Sandbox testing only.
  Future<PublicDonation> simulateDonation(String token) async =>
      PublicDonation(await _api.post<Json>('/public/donations/$token/simulate', noAuth: true));
}

/// Cash and bank slip approvals, refunds and PayHere payments without a confirmation.
class PaymentDeskService {
  PaymentDeskService(this._api);

  final ApiClient _api;

  Future<List<StaffPayment>> _list(String name) async =>
      (await _api.get<List>('/payments/$name')).map((e) => StaffPayment(e)).toList();

  Future<List<StaffPayment>> toApprove() => _list('to-approve');

  Future<List<StaffPayment>> refundsDue() => _list('refunds-due');

  Future<List<StaffPayment>> unconfirmed() => _list('unconfirmed');

  Future<void> approve(int id) => _api.post('/payments/$id/approve');

  Future<void> reject(int id, String reason) => _api.post('/payments/$id/reject', body: {'reason': reason});

  /// Asks PayHere again whether the payment was made.
  Future<StaffPayment> check(int id) async => StaffPayment(await _api.post<Json>('/payments/$id/check'));

  Future<void> confirmPayHere(int id, String payherePaymentId) =>
      _api.post('/payments/$id/confirm-payhere', body: {'payherePaymentId': payherePaymentId});

  Future<void> refund(int id, {required bool refunded, required String note}) =>
      _api.post('/payments/$id/refund', body: {'refunded': refunded, 'note': note});

  Future<List<int>> slip(int id) => _api.download('/payments/$id/slip');
}

/// Donations received (administrators and accountants).
class DonationService {
  DonationService(this._api);

  final ApiClient _api;

  Future<Json> report(DateTime from, DateTime to, {String? purpose, String? status, String? method, bool export = false}) =>
      _api.get<Json>('/donations', query: {
        'from': _d(from),
        'to': _d(to),
        'purpose': purpose,
        'status': status,
        'method': method,
        if (export) 'export': true,
      });
}

class DashboardService {
  DashboardService(this._api);

  final ApiClient _api;

  Future<Json> summary() => _api.get<Json>('/dashboard');

  /// Role-aware alerts for the notification bell.
  Future<List<Json>> notifications() async => (await _api.get<List>('/notifications')).cast<Json>();
}

class DepartmentService {
  DepartmentService(this._api);

  final ApiClient _api;

  Future<List<Department>> list() async =>
      (await _api.get<List>('/departments')).map((e) => Department.fromJson(e)).toList();

  Future<void> save(int? id, Json body) =>
      id == null ? _api.post('/departments', body: body) : _api.put('/departments/$id', body: body);
}

class DoctorService {
  DoctorService(this._api);

  final ApiClient _api;

  Future<PageResult<Doctor>> search({String? q, int? departmentId, bool activeOnly = false, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/doctors',
              query: {'q': q, 'departmentId': departmentId, 'activeOnly': activeOnly, 'page': page, 'size': size}),
          (j) => Doctor(j));

  Future<List<Doctor>> allActive() async => (await search(activeOnly: true, size: 100)).content;

  Future<Doctor> save(int? id, Json body) async =>
      Doctor(id == null ? await _api.post<Json>('/doctors', body: body) : await _api.put<Json>('/doctors/$id', body: body));

  Future<List<Json>> schedule(int id) async => (await _api.get<List>('/doctors/$id/schedule')).cast<Json>();

  Future<void> saveSchedule(int id, List<Json> slots) => _api.put('/doctors/$id/schedule', body: {'slots': slots});

  Future<List<Json>> slots(int id, DateTime date) async =>
      (await _api.get<List>('/doctors/$id/slots', query: {'date': _d(date)})).cast<Json>();

  /// Slots with a reason for each unavailable one, a message when nothing is bookable and the next free date.
  Future<Json> availability(int id, DateTime date) => _api.get<Json>('/doctors/$id/availability', query: {'date': _d(date)});

  /// Day-by-day status (AVAILABLE, FULL, PASSED, LEAVE, OFF) starting at [from].
  Future<List<Json>> calendar(int id, DateTime from, {int days = 14}) async =>
      (await _api.get<List>('/doctors/$id/calendar', query: {'from': _d(from), 'days': days})).cast<Json>();

  Future<List<Json>> leaves(int id) async => (await _api.get<List>('/doctors/$id/leaves')).cast<Json>();

  /// Booked appointments a leave would cover, without saving it.
  Future<List<Json>> previewLeave(int id, Json body) async =>
      (await _api.post<List>('/doctors/$id/leaves/preview', body: body)).cast<Json>();

  Future<Json> addLeave(int id, Json body) => _api.post<Json>('/doctors/$id/leaves', body: body);

  Future<void> deleteLeave(int id, int leaveId) => _api.delete('/doctors/$id/leaves/$leaveId');

  /// Whether bookings made by reception also wait for this doctor's answer.
  Future<Doctor> setRequireApproval(int id, bool value) async =>
      Doctor(await _api.patch<Json>('/doctors/$id/approval-setting', body: {'requireApproval': value}));

  Future<Doctor> get(int id) async => Doctor(await _api.get<Json>('/doctors/$id'));
}

class PatientService {
  PatientService(this._api);

  final ApiClient _api;

  Future<PageResult<Patient>> search({String? q, String? gender, int page = 0, int size = 20}) async =>
      PageResult.fromJson(await _api.get<Json>('/patients', query: {'q': q, 'gender': gender, 'page': page, 'size': size}),
          (j) => Patient(j));

  Future<Patient> get(int id) async => Patient(await _api.get<Json>('/patients/$id'));

  Future<Patient> save(int? id, Json body) async =>
      Patient(id == null ? await _api.post<Json>('/patients', body: body) : await _api.put<Json>('/patients/$id', body: body));

  Future<Json> history(int id) => _api.get<Json>('/patients/$id/history');

  Future<List<Json>> documents(int id) async => (await _api.get<List>('/patients/$id/documents')).cast<Json>();

  Future<void> upload(int id, List<int> bytes, String filename, String category, String? description) =>
      _api.upload('/patients/$id/documents',
          bytes: bytes, filename: filename, fields: {'category': category, 'description': description ?? ''});

  Future<List<int>> download(int id, int documentId) => _api.download('/patients/$id/documents/$documentId');

  /// Documents the signed-in doctor's patients uploaded and the doctor has not opened yet.
  Future<List<Json>> newUploads() async => (await _api.get<List>('/patients/new-uploads')).cast<Json>();
}

class AppointmentService {
  AppointmentService(this._api);

  final ApiClient _api;

  Future<PageResult<Appointment>> search(
          {String? q, int? doctorId, int? patientId, String? status, DateTime? from, DateTime? to, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/appointments', query: {
            'q': q,
            'doctorId': doctorId,
            'patientId': patientId,
            'status': status,
            'from': from == null ? null : _d(from),
            'to': to == null ? null : _d(to),
            'page': page,
            'size': size,
          }),
          (j) => Appointment(j));

  Future<Appointment> book(Json body) async => Appointment(await _api.post<Json>('/appointments', body: body));

  Future<Appointment> reschedule(int id, DateTime date, String start, {int? doctorId}) async => Appointment(
      await _api.patch<Json>('/appointments/$id/reschedule', body: {'date': _d(date), 'startTime': start, 'doctorId': doctorId}));

  Future<Appointment> accept(int id) async => Appointment(await _api.patch<Json>('/appointments/$id/accept'));

  Future<Appointment> reject(int id, String reason) async =>
      Appointment(await _api.patch<Json>('/appointments/$id/reject', body: {'reason': reason}));

  /// Requests a doctor has not answered in time; reception may move or cancel them.
  Future<List<Appointment>> overdueRequests() async =>
      (await _api.get<List>('/appointments/overdue-requests')).map((e) => Appointment(e)).toList();

  Future<Appointment> cancel(int id, String reason) async =>
      Appointment(await _api.patch<Json>('/appointments/$id/cancel', body: {'reason': reason}));

  Future<Appointment> setStatus(int id, String status) async =>
      Appointment(await _api.patch<Json>('/appointments/$id/status', body: {'status': status}));

  /// Booked appointments inside a doctor's leave that reception still has to move or cancel.
  Future<List<Appointment>> toReschedule() async =>
      (await _api.get<List>('/appointments/to-reschedule')).map((e) => Appointment(e)).toList();
}

class AdmissionService {
  AdmissionService(this._api);

  final ApiClient _api;

  Future<PageResult<Admission>> search({String? q, String? status, bool mine = false, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/admissions', query: {'q': q, 'status': status, 'mine': mine, 'page': page, 'size': size}),
          (j) => Admission(j));

  Future<void> admit(Json body) => _api.post('/admissions', body: body);

  Future<void> transfer(int id, String ward, String bed) => _api.patch('/admissions/$id/transfer', body: {'ward': ward, 'bedNo': bed});

  Future<void> discharge(int id, String summary) => _api.patch('/admissions/$id/discharge', body: {'summary': summary});
}

class EmrService {
  EmrService(this._api);

  final ApiClient _api;

  Future<PageResult<MedicalRecord>> records({int? patientId, bool mine = false, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/medical-records', query: {'patientId': patientId, 'mine': mine, 'page': page, 'size': size}),
          (j) => MedicalRecord(j));

  Future<MedicalRecord> create(Json body) async => MedicalRecord(await _api.post<Json>('/medical-records', body: body));

  /// Corrects a record; only the doctor who wrote it may do this and the record is marked as edited.
  Future<MedicalRecord> update(int id, Json body) async =>
      MedicalRecord(await _api.put<Json>('/medical-records/$id', body: body));

  Future<PageResult<Prescription>> prescriptions({String? q, String? status, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/prescriptions', query: {'q': q, 'status': status, 'page': page, 'size': size}),
          (j) => Prescription(j));

  Future<Prescription> dispense(int id, List<Json> lines) async =>
      Prescription(await _api.post<Json>('/prescriptions/$id/dispense', body: {'lines': lines}));

  Future<void> cancelPrescription(int id) => _api.patch('/prescriptions/$id/cancel');
}

class LabService {
  LabService(this._api);

  final ApiClient _api;

  Future<List<LabTestType>> types() async => (await _api.get<List>('/lab/test-types')).map((e) => LabTestType(e)).toList();

  Future<void> saveType(int? id, Json body) =>
      id == null ? _api.post('/lab/test-types', body: body) : _api.put('/lab/test-types/$id', body: body);

  Future<PageResult<LabTest>> tests(
          {String? q, String? status, int? patientId, bool mine = false, bool unreviewed = false, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/lab/tests', query: {
            'q': q,
            'status': status,
            'patientId': patientId,
            'mine': mine,
            'unreviewed': unreviewed,
            'page': page,
            'size': size,
          }),
          (j) => LabTest(j));

  /// The ordering doctor confirms they have seen a completed result, with an optional interpretation.
  Future<LabTest> review(int id, String? comment) async =>
      LabTest(await _api.patch<Json>('/lab/tests/$id/review', body: {'comment': comment}));

  Future<void> request(Json body, {int? doctorId}) => _api.post('/lab/tests', body: body, query: {'doctorId': doctorId});

  Future<LabTest> collect(int id, String? sampleId) async =>
      LabTest(await _api.patch<Json>('/lab/tests/$id/collect', body: {'sampleId': sampleId}));

  Future<LabTest> result(int id, Json body) async => LabTest(await _api.patch<Json>('/lab/tests/$id/result', body: body));

  Future<void> cancel(int id) => _api.patch('/lab/tests/$id/cancel');
}

class PharmacyService {
  PharmacyService(this._api);

  final ApiClient _api;

  Future<PageResult<Medicine>> medicines({String? q, bool lowStock = false, bool activeOnly = false, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/pharmacy/medicines',
              query: {'q': q, 'lowStock': lowStock, 'activeOnly': activeOnly, 'page': page, 'size': size}),
          (j) => Medicine(j));

  Future<void> saveMedicine(int? id, Json body) =>
      id == null ? _api.post('/pharmacy/medicines', body: body) : _api.put('/pharmacy/medicines/$id', body: body);

  Future<List<MedicineBatch>> batches(int id) async =>
      (await _api.get<List>('/pharmacy/medicines/$id/batches')).map((e) => MedicineBatch(e)).toList();

  Future<void> receive(int id, Json body) => _api.post('/pharmacy/medicines/$id/batches', body: body);

  Future<void> adjust(int id, Json body) => _api.post('/pharmacy/medicines/$id/adjust', body: body);

  Future<void> writeOff(int id, int batchId) => _api.post('/pharmacy/medicines/$id/batches/$batchId/write-off');

  Future<Json> alerts() => _api.get<Json>('/pharmacy/alerts');

  Future<PageResult<Json>> transactions({int? medicineId, int page = 0, int size = 20}) async => PageResult.fromJson(
      await _api.get<Json>('/pharmacy/transactions', query: {'medicineId': medicineId, 'page': page, 'size': size}), (j) => j);
}

class BillingService {
  BillingService(this._api);

  final ApiClient _api;

  Future<List<ChargeLine>> unbilled(int patientId) async =>
      (await _api.get<List>('/billing/unbilled', query: {'patientId': patientId})).map((e) => ChargeLine(e)).toList();

  Future<PageResult<Invoice>> invoices({String? q, String? status, int? patientId, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/billing/invoices',
              query: {'q': q, 'status': status, 'patientId': patientId, 'page': page, 'size': size}),
          (j) => Invoice(j));

  /// Patients with completed services that are not invoiced yet, longest waiting first.
  Future<List<Json>> unbilledPatients() async => (await _api.get<List>('/billing/unbilled-patients')).cast<Json>();

  Future<Invoice> get(int id) async => Invoice(await _api.get<Json>('/billing/invoices/$id'));

  Future<Invoice> create(Json body) async => Invoice(await _api.post<Json>('/billing/invoices', body: body));

  Future<Invoice> pay(int id, Json body) async => Invoice(await _api.post<Json>('/billing/invoices/$id/payments', body: body));

  Future<Invoice> cancel(int id) async => Invoice(await _api.patch<Json>('/billing/invoices/$id/cancel'));
}

class StaffService {
  StaffService(this._api);

  final ApiClient _api;

  Future<PageResult<Employee>> employees({String? q, int? departmentId, String? staffType, int page = 0, int size = 20}) async =>
      PageResult.fromJson(
          await _api.get<Json>('/employees',
              query: {'q': q, 'departmentId': departmentId, 'staffType': staffType, 'page': page, 'size': size}),
          (j) => Employee(j));

  Future<void> saveEmployee(int? id, Json body) => id == null ? _api.post('/employees', body: body) : _api.put('/employees/$id', body: body);

  Future<List<Json>> sheet(DateTime date) async => (await _api.get<List>('/attendance/sheet', query: {'date': _d(date)})).cast<Json>();

  Future<void> mark(DateTime date, List<Json> entries) => _api.post('/attendance', body: {'date': _d(date), 'entries': entries});

  Future<PageResult<LeaveRecord>> leaves({String? status, int page = 0, int size = 20}) async => PageResult.fromJson(
      await _api.get<Json>('/leaves', query: {'status': status, 'page': page, 'size': size}), (j) => LeaveRecord(j));

  Future<void> createLeave(Json body) => _api.post('/leaves', body: body);

  Future<void> decide(int id, String status, String? note) => _api.patch('/leaves/$id/decision', body: {'status': status, 'note': note});

  Future<Json> myAttendance() => _api.get<Json>('/me/attendance');

  Future<void> checkIn() => _api.post('/me/check-in');

  Future<void> checkOut() => _api.post('/me/check-out');

  Future<PageResult<LeaveRecord>> myLeaves() async =>
      PageResult.fromJson(await _api.get<Json>('/me/leaves', query: {'size': 50}), (j) => LeaveRecord(j));

  Future<void> requestLeave(Json body) => _api.post('/me/leaves', body: body);
}

class AdminService {
  AdminService(this._api);

  final ApiClient _api;

  Future<PageResult<AppUser>> users({String? q, String? role, int page = 0, int size = 20}) async => PageResult.fromJson(
      await _api.get<Json>('/users', query: {'q': q, 'role': role, 'page': page, 'size': size}), (j) => AppUser(j));

  Future<void> createUser(Json body) => _api.post('/users', body: body);

  /// Creates a staff member: login plus employee record (and a bookable doctor profile for doctors).
  Future<Json> createStaff(Json body) => _api.post<Json>('/users/staff', body: body);

  /// Doctor logins that have no doctor profile yet.
  Future<List<Json>> doctorsMissingProfile() async => (await _api.get<List>('/doctors/missing-profiles')).cast<Json>();

  Future<void> completeDoctorProfile(int userId, Json body) => _api.post('/doctors/missing-profiles/$userId', body: body);

  Future<void> updateUser(int id, Json body) => _api.put('/users/$id', body: body);

  Future<void> setEnabled(int id, bool enabled) => _api.patch('/users/$id/status', body: {'enabled': enabled});

  Future<void> resetPassword(int id, String password) => _api.post('/users/$id/reset-password', body: {'newPassword': password});

  Future<void> unlock(int id) => _api.post('/users/$id/unlock');

  Future<PageResult<PendingUser>> pendingUsers({int page = 0, int size = 20}) async => PageResult.fromJson(
      await _api.get<Json>('/users/pending', query: {'page': page, 'size': size}), (j) => PendingUser(j));

  Future<int> pendingCount() async => asInt((await _api.get<Json>('/users/pending/count'))['count']) ?? 0;

  Future<void> approve(int id, String role, {int? doctorId}) =>
      _api.post('/users/$id/approve', body: {'role': role, 'doctorId': doctorId});

  Future<void> reject(int id, String reason) => _api.post('/users/$id/reject', body: {'reason': reason});

  Future<PageResult<Json>> auditLogs({String? q, int page = 0, int size = 25}) async =>
      PageResult.fromJson(await _api.get<Json>('/audit-logs', query: {'q': q, 'page': page, 'size': size}), (j) => j);
}

class ReportService {
  ReportService(this._api);

  final ApiClient _api;

  Future<ReportData> load(String type, DateTime from, DateTime to) async =>
      ReportData(await _api.get<Json>('/reports/$type', query: {'from': _d(from), 'to': _d(to)}));

  /// Illnesses and the medicines given for them (administrators only; every view is logged).
  Future<Json> dispensed(DateTime from, DateTime to,
          {String? medicine, String? diagnosis, int? doctorId, int? departmentId, bool export = false}) =>
      _api.get<Json>('/reports/dispensed-medicines', query: {
        'from': _d(from),
        'to': _d(to),
        'medicine': medicine,
        'diagnosis': diagnosis,
        'doctorId': doctorId,
        'departmentId': departmentId,
        if (export) 'export': true,
      });
}

/// Public self-registration (no sign-in needed).
class RegistrationService {
  RegistrationService(this._api);

  final ApiClient _api;

  /// Patient-portal sign-up: active immediately.
  Future<Json> registerPatient(Json body) => _api.post<Json>('/auth/register-patient', body: body, noAuth: true);
}

/// Patient-portal API. The backend always scopes these calls to the signed-in patient.
class PortalService {
  PortalService(this._api);

  final ApiClient _api;

  Future<Patient> me() async => Patient(await _api.get<Json>('/portal/me'));

  Future<Patient> updateMe(Json body) async => Patient(await _api.put<Json>('/portal/me', body: body));

  Future<List<Appointment>> appointments() async =>
      PageResult.fromJson(await _api.get<Json>('/portal/appointments', query: {'size': 100}), (j) => Appointment(j)).content;

  Future<Appointment> book(Json body) async => Appointment(await _api.post<Json>('/portal/appointments', body: body));

  Future<Appointment> cancel(int id) async => Appointment(await _api.patch<Json>('/portal/appointments/$id/cancel'));

  Future<List<Json>> slots(int doctorId, DateTime date) async =>
      (await _api.get<List>('/portal/doctors/$doctorId/slots', query: {'date': _d(date)})).cast<Json>();

  Future<Json> availability(int doctorId, DateTime date) =>
      _api.get<Json>('/portal/doctors/$doctorId/availability', query: {'date': _d(date)});

  Future<List<Json>> calendar(int doctorId, DateTime from, {int days = 14}) async =>
      (await _api.get<List>('/portal/doctors/$doctorId/calendar', query: {'from': _d(from), 'days': days})).cast<Json>();

  /// Every lab test of the patient, whatever its status.
  Future<List<LabTest>> labTests() async =>
      PageResult.fromJson(await _api.get<Json>('/portal/lab-tests', query: {'size': 100}), (j) => LabTest(j)).content;

  Future<Json> labInfo() => _api.get<Json>('/portal/lab-info');

  Future<List<Json>> documents() async => (await _api.get<List>('/portal/documents')).cast<Json>();

  Future<void> uploadDocument(List<int> bytes, String filename, String? category, String? description) =>
      _api.upload('/portal/documents', bytes: bytes, filename: filename, fields: {
        if (category != null && category.isNotEmpty) 'category': category,
        if (description != null && description.isNotEmpty) 'description': description,
      });

  Future<List<int>> downloadDocument(int id) => _api.download('/portal/documents/$id');

  Future<void> deleteDocument(int id) => _api.delete('/portal/documents/$id');

  Future<List<Prescription>> prescriptions() async =>
      PageResult.fromJson(await _api.get<Json>('/portal/prescriptions', query: {'size': 100}), (j) => Prescription(j)).content;

  Future<List<LabTest>> labResults() async =>
      PageResult.fromJson(await _api.get<Json>('/portal/lab-results', query: {'size': 100}), (j) => LabTest(j)).content;

  Future<List<Invoice>> invoices() async =>
      PageResult.fromJson(await _api.get<Json>('/portal/invoices', query: {'size': 100}), (j) => Invoice(j)).content;

  Future<Invoice> invoice(int id) async => Invoice(await _api.get<Json>('/portal/invoices/$id'));

  /// News for the patient: accepted or rejected bookings, payment decisions, lab reports.
  Future<List<Json>> notifications() async => (await _api.get<List>('/portal/notifications')).cast<Json>();

  // ------------------------------------------------------------ payments (PayHere, cash at reception, bank slip)

  Future<PaymentSettings> paymentSettings() async => PaymentSettings(await _api.get<Json>('/portal/payments/settings'));

  Future<List<OnlinePayment>> payments() async =>
      (await _api.get<List>('/portal/payments')).cast<Json>().map(OnlinePayment.new).toList();

  Future<OnlinePayment> payment(int id) async => OnlinePayment(await _api.get<Json>('/portal/payments/$id'));

  /// Starts (or resumes) the payment of a booking that is waiting for payment.
  Future<OnlinePayment> payAppointment(int appointmentId, {String method = 'PAYHERE'}) async =>
      OnlinePayment(await _api.post<Json>('/portal/appointments/$appointmentId/pay', query: {'method': method}));

  Future<OnlinePayment> payAppointmentBySlip(int appointmentId, List<int> bytes, String filename, Json details) async =>
      OnlinePayment(await _api.upload<Json>('/portal/appointments/$appointmentId/pay-slip',
          bytes: bytes, filename: filename, fields: details));

  /// {labTestIds, amount, currency, count, waiting}: completed lab reports not paid yet, and a payment for them that
  /// is still waiting for PayHere or for staff.
  Future<Json> labDue() => _api.get<Json>('/portal/lab-tests/due');

  Future<OnlinePayment> payLab({String method = 'PAYHERE'}) async =>
      OnlinePayment(await _api.post<Json>('/portal/lab-tests/pay', query: {'method': method}));

  Future<OnlinePayment> payLabBySlip(List<int> bytes, String filename, Json details) async => OnlinePayment(
      await _api.upload<Json>('/portal/lab-tests/pay-slip', bytes: bytes, filename: filename, fields: details));

  /// "Pay at reception" for what is still owed on an invoice; it counts once staff approve it.
  Future<OnlinePayment> payInvoiceInCash(int invoiceId) async =>
      OnlinePayment(await _api.post<Json>('/portal/invoices/$invoiceId/pay-cash'));

  /// Sandbox testing only.
  Future<OnlinePayment> simulatePayment(int id) async =>
      OnlinePayment(await _api.post<Json>('/portal/payments/$id/simulate'));
}

/// Groups every API service so screens can obtain them with `context.read<Services>()`.
/// The AI assistant. The server decides from the sign-in what it may look up; the app only sends the question.
class AssistantService {
  AssistantService(this._api);

  final ApiClient _api;

  /// Several look-ups can be needed for one answer.
  static const _patience = Duration(seconds: 150);

  Future<AssistantStatus> status() async => AssistantStatus(await _api.get<Json>('/assistant'));

  Future<AssistantStatus> visitorStatus() async => AssistantStatus(await _api.get<Json>('/public/assistant'));

  Future<String> ask(String question, List<Json> history, {int? patientId}) async => (await _api.post<Json>('/assistant',
      body: {'question': question, 'history': history, 'patientId': patientId}, timeout: _patience))['answer'] as String;

  Future<String> askVisitor(String question, List<Json> history) async => (await _api.post<Json>('/public/assistant',
      body: {'question': question, 'history': history}, noAuth: true, timeout: _patience))['answer'] as String;
}

class Services {
  Services(ApiClient api)
      : public = PublicService(api),
        dashboard = DashboardService(api),
        departments = DepartmentService(api),
        doctors = DoctorService(api),
        patients = PatientService(api),
        appointments = AppointmentService(api),
        admissions = AdmissionService(api),
        emr = EmrService(api),
        lab = LabService(api),
        pharmacy = PharmacyService(api),
        billing = BillingService(api),
        staff = StaffService(api),
        admin = AdminService(api),
        reports = ReportService(api),
        registration = RegistrationService(api),
        portal = PortalService(api),
        paymentDesk = PaymentDeskService(api),
        donations = DonationService(api),
        assistant = AssistantService(api);

  final PublicService public;
  final DashboardService dashboard;
  final DepartmentService departments;
  final DoctorService doctors;
  final PatientService patients;
  final AppointmentService appointments;
  final AdmissionService admissions;
  final EmrService emr;
  final LabService lab;
  final PharmacyService pharmacy;
  final BillingService billing;
  final StaffService staff;
  final AdminService admin;
  final ReportService reports;
  final RegistrationService registration;
  final PortalService portal;
  final PaymentDeskService paymentDesk;
  final DonationService donations;
  final AssistantService assistant;
}
