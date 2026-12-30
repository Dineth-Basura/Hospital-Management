package com.hms.dashboard;

import com.hms.admission.AdmissionRepository;
import com.hms.admission.AdmissionStatus;
import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentStatus;
import com.hms.billing.InvoiceRepository;
import com.hms.billing.InvoiceStatus;
import com.hms.doctor.DoctorAccess;
import com.hms.doctor.DoctorRepository;
import com.hms.emr.PrescriptionRepository;
import com.hms.emr.PrescriptionStatus;
import com.hms.lab.LabTest;
import com.hms.lab.LabTestRepository;
import com.hms.lab.LabTestStatus;
import com.hms.pharmacy.MedicineBatchRepository;
import com.hms.pharmacy.MedicineRepository;
import com.hms.pharmacy.PharmacyService;
import com.hms.security.CurrentUser;
import com.hms.staff.LeaveRecord;
import com.hms.staff.LeaveRecordRepository;
import com.hms.user.AccountStatus;
import com.hms.user.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;

/**
 * Role-aware alerts for the notification bell. Each alert only appears when its count is above zero and only
 * for roles that may open the screen it links to.
 */
@RestController
@RequiredArgsConstructor
public class NotificationController {

    public enum Severity { INFO, WARNING, CRITICAL }

    public record Notification(String id, Severity severity, String title, String message, String route, long count) {
    }

    private final MedicineRepository medicines;
    private final MedicineBatchRepository batches;
    private final LabTestRepository labTests;
    private final LeaveRecordRepository leaves;
    private final AppointmentRepository appointments;
    private final AdmissionRepository admissions;
    private final PrescriptionRepository prescriptions;
    private final InvoiceRepository invoices;
    private final DoctorRepository doctors;
    private final UserRepository users;
    private final DoctorAccess doctorAccess;
    private final com.hms.billing.BillingService billing;
    private final com.hms.payment.PaymentDeskService paymentDesk;
    private final com.hms.appointment.AppointmentService appointmentService;
    private final com.hms.patient.PatientService patientService;

    @Value("${hms.registration.staff-signup-enabled:false}")
    private boolean staffSignupEnabled;

    @GetMapping("/api/notifications")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE','RECEPTIONIST','LAB_STAFF','PHARMACIST','ACCOUNTANT')")
    @Transactional(readOnly = true)
    public List<Notification> notifications() {
        List<Notification> out = new ArrayList<>();
        LocalDate today = LocalDate.now();
        boolean admin = CurrentUser.hasRole("ADMIN");
        List<LabTestStatus> open = List.of(LabTestStatus.REQUESTED, LabTestStatus.SAMPLE_COLLECTED);

        if (admin) {
            add(out, "doctor-profiles", Severity.CRITICAL, "Doctor profiles missing",
                    "doctor accounts cannot be booked until their profile is completed", "/app/doctors",
                    doctors.findDoctorUsersWithoutProfile().size());
            add(out, "leave", Severity.WARNING, "Leave requests", "waiting for your decision", "/app/staff?tab=2",
                    leaves.countByStatus(LeaveRecord.Status.PENDING));
            if (staffSignupEnabled) {
                add(out, "signups", Severity.WARNING, "Staff sign-ups", "waiting for approval", "/app/users?tab=pending",
                        users.countByAccountStatus(AccountStatus.PENDING_APPROVAL));
            }
        }
        if (admin || CurrentUser.hasRole("PHARMACIST")) {
            add(out, "low-stock", Severity.WARNING, "Low stock", "medicines at or below reorder level", "/app/pharmacy?tab=2",
                    medicines.countLowStock());
            add(out, "expiring", Severity.WARNING, "Expiring stock",
                    "batches expired or expiring within " + PharmacyService.EXPIRY_WARNING_DAYS + " days", "/app/pharmacy?tab=2",
                    batches.countExpiringBy(today.plusDays(PharmacyService.EXPIRY_WARNING_DAYS)));
        }
        if (CurrentUser.hasRole("PHARMACIST")) {
            add(out, "to-dispense", Severity.INFO, "Prescriptions to dispense", "pending or partly dispensed",
                    "/app/pharmacy", prescriptions.countByStatus(PrescriptionStatus.PENDING)
                            + prescriptions.countByStatus(PrescriptionStatus.PARTIALLY_DISPENSED));
        }
        if (admin || CurrentUser.hasRole("LAB_STAFF") || CurrentUser.hasRole("NURSE")) {
            add(out, "urgent-lab", Severity.CRITICAL, "Urgent lab requests", "urgent tests not yet reported", "/app/lab?status=REQUESTED",
                    labTests.countByPriorityAndStatusIn(LabTest.Priority.URGENT, open));
        }
        if (CurrentUser.hasRole("DOCTOR")) {
            doctorAccess.currentDoctorId().ifPresent(id -> {
                add(out, "my-requests", Severity.WARNING, "Appointment requests", "waiting for you to accept or reject",
                        "/app/appointments?status=PENDING_DOCTOR_APPROVAL", appointments.countByStatusAndDoctorId(
                                AppointmentStatus.PENDING_DOCTOR_APPROVAL, id));
                var uploads = patientService.newUploadsFor(id);
                if (!uploads.isEmpty()) {
                    var first = uploads.getFirst();
                    out.add(new Notification("my-uploads", Severity.INFO, "New document from " + first.patientName(),
                            uploads.size() == 1 ? first.name() : "and " + (uploads.size() - 1) + " more waiting to be read",
                            "/app/patients/" + first.patientId() + "?tab=documents", uploads.size()));
                }
                add(out, "my-waiting", Severity.WARNING, "Patients waiting", "checked in and waiting for you",
                        "/app/appointments?status=CHECKED_IN&today=1", appointments.countByAppointmentDateAndDoctorIdAndStatus(today, id,
                                AppointmentStatus.CHECKED_IN));
                add(out, "my-results", Severity.WARNING, "Lab results to review", "completed tests you ordered",
                        "/app/lab?review=1", labTests.countByDoctorIdAndStatusAndReviewedAtIsNull(id, LabTestStatus.COMPLETED));
            });
        }
        if (admin || CurrentUser.hasRole("RECEPTIONIST") || CurrentUser.hasRole("ACCOUNTANT")) {
            var desk = paymentDesk.counts();
            add(out, "payments-approve", Severity.WARNING, "Payments to approve", "cash or bank slip payments waiting",
                    "/app/payments", desk.toApprove());
            if (!CurrentUser.hasRole("RECEPTIONIST")) {
                add(out, "refunds", Severity.WARNING, "Refunds due", "payments to give back", "/app/payments?tab=refunds",
                        desk.refundsDue());
                add(out, "payhere-unconfirmed", Severity.INFO, "PayHere not confirmed",
                        "payments started but never confirmed", "/app/payments?tab=unconfirmed", desk.unconfirmed());
            }
        }
        if (admin || CurrentUser.hasRole("RECEPTIONIST")) {
            add(out, "overdue-requests", Severity.WARNING, "Doctor has not answered",
                    "booking requests need to be moved or cancelled", "/app/appointments?overdue=1",
                    appointmentService.countOverdueRequests());
            add(out, "reschedule", Severity.WARNING, "Appointments to reschedule", "booked inside a doctor's leave",
                    "/app/appointments?reschedule=1", appointments.countByStatusAndNeedsRescheduleTrue(AppointmentStatus.SCHEDULED));
        }
        if (CurrentUser.hasRole("NURSE") || CurrentUser.hasRole("RECEPTIONIST")) {
            add(out, "waiting", Severity.INFO, "Checked-in patients", "waiting to be seen today", "/app/appointments?status=CHECKED_IN&today=1",
                    appointments.countByAppointmentDateAndStatus(today, AppointmentStatus.CHECKED_IN));
        }
        if (CurrentUser.hasRole("NURSE")) {
            add(out, "inpatients", Severity.INFO, "Inpatients", "currently admitted", "/app/admissions",
                    admissions.countByStatus(AdmissionStatus.ADMITTED));
        }
        if (CurrentUser.hasRole("ACCOUNTANT") || CurrentUser.hasRole("RECEPTIONIST")) {
            add(out, "unpaid", Severity.INFO, "Unpaid invoices", "unpaid or partly paid", "/app/billing?status=UNPAID",
                    invoices.countByStatusIn(List.of(InvoiceStatus.UNPAID, InvoiceStatus.PARTIALLY_PAID)));
        }
        if (admin || CurrentUser.hasRole("ACCOUNTANT")) {
            add(out, "ready-to-bill", Severity.INFO, "Ready to bill", "patients with completed services not yet invoiced",
                    "/app/billing?tab=ready", billing.unbilledPatients().size());
        }
        return out;
    }

    private static void add(List<Notification> out, String id, Severity severity, String title, String message,
                            String route, long count) {
        if (count > 0) {
            out.add(new Notification(id, severity, title, count + " " + message, route, count));
        }
    }
}
