package com.hms.dashboard;

import com.hms.admission.AdmissionRepository;
import com.hms.admission.AdmissionStatus;
import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentStatus;
import com.hms.billing.InvoiceRepository;
import com.hms.billing.PaymentRepository;
import com.hms.doctor.DoctorAccess;
import com.hms.doctor.DoctorRepository;
import com.hms.emr.PrescriptionRepository;
import com.hms.emr.PrescriptionStatus;
import com.hms.lab.LabTestRepository;
import com.hms.lab.LabTestStatus;
import com.hms.patient.PatientRepository;
import com.hms.pharmacy.MedicineBatchRepository;
import com.hms.pharmacy.MedicineRepository;
import com.hms.pharmacy.PharmacyService;
import com.hms.security.CurrentUser;
import com.hms.staff.Attendance;
import com.hms.staff.AttendanceRepository;
import com.hms.staff.EmployeeRepository;
import com.hms.staff.LeaveRecord;
import com.hms.staff.LeaveRecordRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.*;

/** Role-aware dashboard summary. Financial figures are only included for ADMIN and ACCOUNTANT. */
@RestController
@RequiredArgsConstructor
public class DashboardController {

    private final PatientRepository patients;
    private final AppointmentRepository appointments;
    private final AdmissionRepository admissions;
    private final LabTestRepository labTests;
    private final PrescriptionRepository prescriptions;
    private final MedicineRepository medicines;
    private final MedicineBatchRepository batches;
    private final InvoiceRepository invoices;
    private final PaymentRepository payments;
    private final DoctorRepository doctors;
    private final EmployeeRepository employees;
    private final AttendanceRepository attendance;
    private final LeaveRecordRepository leaves;
    private final DoctorAccess doctorAccess;
    private final com.hms.user.UserRepository users;
    private final com.hms.billing.BillingService billing;
    private final com.hms.payment.PaymentDeskService paymentDesk;
    private final com.hms.appointment.AppointmentService appointmentService;
    private final com.hms.patient.PatientService patientService;
    private final com.hms.donation.DonationRepository donations;

    /** Appointments that are (or were) really going to happen: not cancelled, rejected or still unconfirmed. */
    private static final List<AppointmentStatus> REAL = List.of(AppointmentStatus.SCHEDULED, AppointmentStatus.CHECKED_IN,
            AppointmentStatus.COMPLETED, AppointmentStatus.NO_SHOW);

    public record Point(String label, BigDecimal value) {
    }

    @GetMapping("/api/dashboard")
    @Transactional(readOnly = true)
    public Map<String, Object> dashboard() {
        ZoneId zone = ZoneId.systemDefault();
        LocalDate today = LocalDate.now();
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("date", today);
        m.put("totalPatients", patients.count());
        m.put("newPatientsToday", patients.countByCreatedAtGreaterThanEqual(today.atStartOfDay(zone).toInstant()));
        m.put("todaysAppointments", appointments.countByAppointmentDateAndStatusIn(today, REAL));
        m.put("todaysCompletedAppointments", appointments.countByAppointmentDateAndStatus(today, AppointmentStatus.COMPLETED));
        m.put("todaysWaiting", appointments.countByAppointmentDateAndStatus(today, AppointmentStatus.CHECKED_IN));
        m.put("activeAdmissions", admissions.countByStatus(AdmissionStatus.ADMITTED));
        m.put("activeDoctors", doctors.countByActiveTrue());
        m.put("pendingLabRequests", labTests.countByStatusIn(List.of(LabTestStatus.REQUESTED)));
        m.put("samplesAwaitingResults", labTests.countByStatusIn(List.of(LabTestStatus.SAMPLE_COLLECTED)));
        m.put("pendingPrescriptions", prescriptions.countByStatus(PrescriptionStatus.PENDING)
                + prescriptions.countByStatus(PrescriptionStatus.PARTIALLY_DISPENSED));
        long lowStock = medicines.countLowStock();
        long expiring = batches.countExpiringBy(today.plusDays(PharmacyService.EXPIRY_WARNING_DAYS));
        m.put("lowStockCount", lowStock);
        m.put("expiringBatchCount", expiring);
        m.put("pharmacyAlerts", lowStock + expiring);

        List<Point> apptTrend = new ArrayList<>();
        Map<LocalDate, Long> byDate = new HashMap<>();
        for (Object[] row : appointments.countByDate(today.minusDays(6), today)) {
            byDate.put((LocalDate) row[0], (Long) row[1]);
        }
        for (int i = 6; i >= 0; i--) {
            LocalDate d = today.minusDays(i);
            apptTrend.add(new Point(d.toString(), BigDecimal.valueOf(byDate.getOrDefault(d, 0L))));
        }
        m.put("appointmentTrend", apptTrend);

        Map<String, Long> status = new LinkedHashMap<>();
        for (AppointmentStatus s : AppointmentStatus.values()) {
            status.put(s.name(), 0L);
        }
        for (Object[] row : appointments.countByStatus(today, today)) {
            status.put(((AppointmentStatus) row[0]).name(), (Long) row[1]);
        }
        m.put("todaysAppointmentStatus", status);

        if (CurrentUser.hasRole("ADMIN") || CurrentUser.hasRole("ACCOUNTANT")) {
            var dayStart = today.atStartOfDay(zone).toInstant();
            var tomorrow = today.plusDays(1).atStartOfDay(zone).toInstant();
            var monthStart = today.withDayOfMonth(1).atStartOfDay(zone).toInstant();
            Map<String, Object> revenue = new LinkedHashMap<>();
            revenue.put("collectedToday", payments.totalReceived(dayStart, tomorrow));
            revenue.put("collectedThisMonth", payments.totalReceived(monthStart, tomorrow));
            revenue.put("billedThisMonth", invoices.totalBilled(monthStart, tomorrow));
            revenue.put("outstanding", invoices.totalOutstanding());
            m.put("revenue", revenue);
            List<Point> revTrend = new ArrayList<>();
            for (int i = 6; i >= 0; i--) {
                LocalDate d = today.minusDays(i);
                revTrend.add(new Point(d.toString(), payments.totalReceived(d.atStartOfDay(zone).toInstant(),
                        d.plusDays(1).atStartOfDay(zone).toInstant())));
            }
            m.put("revenueTrend", revTrend);
            m.put("donationsThisMonth", donations.received(monthStart, tomorrow));
        }
        if (CurrentUser.hasRole("ADMIN")) {
            m.put("activeEmployees", employees.countByActiveTrue());
            m.put("staffPresentToday", attendance.countByWorkDateAndStatusIn(today,
                    List.of(Attendance.Status.PRESENT, Attendance.Status.LATE, Attendance.Status.HALF_DAY)));
            m.put("pendingLeaves", leaves.countByStatus(LeaveRecord.Status.PENDING));
            m.put("pendingRegistrations", users.countByAccountStatus(com.hms.user.AccountStatus.PENDING_APPROVAL));
            m.put("doctorsMissingProfile", (long) doctors.findDoctorUsersWithoutProfile().size());
        }
        m.put("urgentLabPending", labTests.countByPriorityAndStatusIn(com.hms.lab.LabTest.Priority.URGENT,
                List.of(LabTestStatus.REQUESTED, LabTestStatus.SAMPLE_COLLECTED)));
        if (CurrentUser.hasRole("ADMIN") || CurrentUser.hasRole("ACCOUNTANT") || CurrentUser.hasRole("RECEPTIONIST")) {
            m.put("unpaidInvoices", invoices.countByStatusIn(
                    List.of(com.hms.billing.InvoiceStatus.UNPAID, com.hms.billing.InvoiceStatus.PARTIALLY_PAID)));
            m.put("readyToBill", billing.unbilledPatients().size());
            var desk = paymentDesk.counts();
            m.put("paymentsToApprove", desk.toApprove());
            m.put("refundsDue", desk.refundsDue());
            m.put("paymentsUnconfirmed", desk.unconfirmed());
        }
        if (CurrentUser.hasRole("ADMIN") || CurrentUser.hasRole("RECEPTIONIST")) {
            m.put("overdueRequests", appointmentService.countOverdueRequests());
            m.put("toReschedule", appointments.countByStatusAndNeedsRescheduleTrue(AppointmentStatus.SCHEDULED));
        }
        if (CurrentUser.hasRole("DOCTOR")) {
            doctorAccess.currentDoctorId().ifPresent(id -> {
                m.put("myTodaysAppointments", appointments.countByAppointmentDateAndDoctorIdAndStatusIn(today, id, REAL));
                m.put("myAppointmentRequests", appointments.countByStatusAndDoctorId(
                        AppointmentStatus.PENDING_DOCTOR_APPROVAL, id));
                m.put("myNewUploads", patientService.newUploadsFor(id).size());
                m.put("myPendingLabResults", labTests.countByDoctorIdAndStatusIn(id,
                        List.of(LabTestStatus.REQUESTED, LabTestStatus.SAMPLE_COLLECTED)));
                m.put("myWaiting", appointments.countByAppointmentDateAndDoctorIdAndStatus(today, id,
                        AppointmentStatus.CHECKED_IN));
                m.put("myCompletedToday", appointments.countByAppointmentDateAndDoctorIdAndStatus(today, id,
                        AppointmentStatus.COMPLETED));
                m.put("myInpatients", admissions.countByStatusAndDoctorId(AdmissionStatus.ADMITTED, id));
                m.put("myResultsReady", labTests.countByDoctorIdAndStatusAndCompletedAtGreaterThanEqual(id,
                        LabTestStatus.COMPLETED, today.minusDays(7).atStartOfDay(zone).toInstant()));
                m.put("myResultsToReview", labTests.countByDoctorIdAndStatusAndReviewedAtIsNull(id, LabTestStatus.COMPLETED));
            });
        }
        return m;
    }
}
