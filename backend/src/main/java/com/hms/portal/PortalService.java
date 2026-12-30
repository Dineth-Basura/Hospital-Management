package com.hms.portal;

import com.hms.appointment.AppointmentDtos.AppointmentResponse;
import com.hms.appointment.AppointmentDtos.BookRequest;
import com.hms.appointment.AppointmentService;
import com.hms.appointment.AppointmentStatus;
import com.hms.appointment.AppointmentType;
import com.hms.billing.BillingDtos.InvoiceResponse;
import com.hms.billing.BillingDtos.InvoiceSummary;
import com.hms.billing.BillingService;
import com.hms.common.dto.PageResponse;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.doctor.DoctorDtos.AvailableSlot;
import com.hms.doctor.DoctorService;
import com.hms.emr.EmrDtos.PrescriptionResponse;
import com.hms.emr.EmrService;
import com.hms.lab.LabDtos.LabTestResponse;
import com.hms.lab.LabService;
import com.hms.lab.LabTestStatus;
import com.hms.patient.Patient;
import com.hms.patient.PatientDtos.PatientResponse;
import com.hms.patient.PatientRepository;
import com.hms.portal.PortalDtos.*;
import com.hms.security.CurrentUser;
import com.hms.user.User;
import com.hms.user.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/**
 * Patient-portal operations. Every call is scoped to the patient record linked to the signed-in account;
 * a patient id is never taken from the client.
 */
@Service
@RequiredArgsConstructor
public class PortalService {

    private final PatientRepository patients;
    private final UserRepository users;
    private final AppointmentService appointments;
    private final DoctorService doctors;
    private final EmrService emr;
    private final LabService lab;
    private final BillingService billing;
    private final com.hms.patient.PatientService patientService;
    private final com.hms.config.HmsProperties properties;
    private final UploadRateLimiter uploadLimiter;
    private final com.hms.payment.OnlinePaymentService payments;
    private final PaymentRateLimiter paymentLimiter;

    @Transactional(readOnly = true)
    public PatientResponse profile() {
        return PatientResponse.from(self());
    }

    @Transactional
    public PatientResponse updateContact(ContactUpdateRequest req) {
        Patient p = self();
        String email = req.email().trim().toLowerCase();
        User u = p.getUser();
        if (!email.equalsIgnoreCase(u.getEmail()) && users.existsByEmailIgnoreCase(email)) {
            throw new BusinessException("An account with this email address already exists.");
        }
        p.setPhone(req.phone().trim());
        p.setEmail(email);
        p.setAddress(StringUtils.hasText(req.address()) ? req.address().trim() : null);
        p.setEmergencyContactName(StringUtils.hasText(req.emergencyContactName()) ? req.emergencyContactName().trim() : null);
        p.setEmergencyContactPhone(StringUtils.hasText(req.emergencyContactPhone()) ? req.emergencyContactPhone().trim() : null);
        u.setEmail(email);
        u.setPhone(p.getPhone());
        return PatientResponse.from(p);
    }

    @Transactional(readOnly = true)
    public PageResponse<AppointmentResponse> appointments(AppointmentStatus status, LocalDate from, LocalDate to,
                                                          int page, int size) {
        Long me = selfId();
        var found = appointments.search(null, null, me, status, from, to, true, page, size);
        var waiting = payments.waitingMethods(me);
        return new PageResponse<>(found.content().stream().map(a -> a.status() == AppointmentStatus.PENDING_PAYMENT
                && waiting.containsKey(a.id()) ? a.withPaymentState(waiting.get(a.id())) : a).toList(), found.page(),
                found.size(), found.totalElements(), found.totalPages());
    }

    /**
     * Books online. When payment is required, the slot is held as PENDING_PAYMENT until the consultation fee is paid
     * (online, or in cash / by bank slip approved by staff). The doctor then accepts or rejects the booking.
     */
    @Transactional
    public AppointmentResponse book(PortalBookRequest req) {
        BookRequest b = new BookRequest(selfId(), req.doctorId(), req.date(), req.startTime(),
                AppointmentType.CONSULTATION, StringUtils.hasText(req.reason()) ? req.reason().trim() : null);
        var doctor = doctors.find(req.doctorId());
        boolean payFirst = payments.required() && doctor.getConsultationFee() != null
                && doctor.getConsultationFee().signum() > 0;
        if (!payFirst) {
            return appointments.request(b);
        }
        return AppointmentResponse.from(appointments.bookAwaitingPayment(b, payments.newHold()));
    }

    /** Starts (or resumes) the payment for a booking that is waiting for payment. */
    @Transactional
    public com.hms.payment.PaymentDtos.PaymentResponse payAppointment(Long appointmentId,
                                                                      com.hms.payment.OnlinePayment.Method method,
                                                                      com.hms.common.storage.SecureFileStore.Checked slip,
                                                                      com.hms.payment.PaymentDtos.SlipDetails details) {
        limitPayments();
        var a = appointments.find(appointmentId);
        Patient me = self();
        if (!a.getPatient().getId().equals(me.getId())) {
            throw new ResourceNotFoundException("Appointment", appointmentId);
        }
        return method == com.hms.payment.OnlinePayment.Method.PAYHERE ? payments.startForAppointment(me, a)
                : payments.payManually(me, a, slip, details);
    }

    @Transactional(readOnly = true)
    public com.hms.payment.PaymentDtos.LabDue labDue() {
        return payments.labDue(selfId());
    }

    @Transactional
    public com.hms.payment.PaymentDtos.PaymentResponse payLab(com.hms.payment.OnlinePayment.Method method,
                                                              com.hms.common.storage.SecureFileStore.Checked slip,
                                                              com.hms.payment.PaymentDtos.SlipDetails details) {
        limitPayments();
        return method == com.hms.payment.OnlinePayment.Method.PAYHERE ? payments.startForLab(self())
                : payments.payLabManually(self(), slip, details);
    }

    @Transactional(readOnly = true)
    public List<com.hms.payment.PaymentDtos.PaymentResponse> payments() {
        return payments.list(selfId());
    }

    @Transactional(readOnly = true)
    public com.hms.payment.PaymentDtos.PaymentResponse payment(Long id) {
        return payments.get(selfId(), id);
    }

    public com.hms.payment.PaymentDtos.PaymentSettings paymentSettings() {
        return payments.settings();
    }

    @Transactional
    public com.hms.payment.PaymentDtos.PaymentResponse simulatePayment(Long id) {
        Long me = selfId();
        payments.simulate(me, id);
        return payments.get(me, id);
    }

    private void limitPayments() {
        if (!paymentLimiter.tryAcquire(String.valueOf(CurrentUser.userId()))) {
            throw new org.springframework.web.server.ResponseStatusException(
                    org.springframework.http.HttpStatus.TOO_MANY_REQUESTS,
                    "Too many payment attempts. Please wait a few minutes and try again.");
        }
    }

    @Transactional
    public AppointmentResponse cancel(Long appointmentId) {
        var a = appointments.find(appointmentId);
        if (!a.getPatient().getId().equals(selfId())) {
            throw new ResourceNotFoundException("Appointment", appointmentId);
        }
        if (a.getStatus() == AppointmentStatus.PENDING_PAYMENT) {
            appointments.releaseUnpaid(appointmentId, "Cancelled by patient before payment");
            payments.cancelOpenFor(appointmentId);
            return AppointmentResponse.from(a);
        }
        if (a.getStatus() != AppointmentStatus.SCHEDULED && a.getStatus() != AppointmentStatus.PENDING_DOCTOR_APPROVAL) {
            throw new BusinessException("Only upcoming appointments can be cancelled online");
        }
        if (!LocalDateTime.of(a.getAppointmentDate(), a.getStartTime()).isAfter(LocalDateTime.now())) {
            throw new BusinessException("Past appointments cannot be cancelled");
        }
        return appointments.cancel(appointmentId, "Cancelled by patient via portal");
    }

    @Transactional(readOnly = true)
    public List<AvailableSlot> slots(Long doctorId, LocalDate date) {
        return doctors.availableSlots(doctorId, date);
    }

    @Transactional(readOnly = true)
    public com.hms.doctor.DoctorDtos.DayAvailability availability(Long doctorId, LocalDate date) {
        requireBookable(doctorId);
        return doctors.availability(doctorId, date);
    }

    @Transactional(readOnly = true)
    public List<com.hms.doctor.DoctorDtos.DayStatus> calendar(Long doctorId, LocalDate from, int days) {
        requireBookable(doctorId);
        return doctors.calendar(doctorId, from, days);
    }

    /** Patients only see availability of active doctors. */
    private void requireBookable(Long doctorId) {
        if (!doctors.find(doctorId).isActive()) {
            throw new ResourceNotFoundException("Doctor", doctorId);
        }
    }

    @Transactional(readOnly = true)
    public PageResponse<PrescriptionResponse> prescriptions(int page, int size) {
        return emr.prescriptions(null, null, selfId(), page, size);
    }

    @Transactional(readOnly = true)
    public PageResponse<LabTestResponse> labResults(int page, int size) {
        return guard(lab.search(null, LabTestStatus.COMPLETED, selfId(), null, page, size));
    }

    /** Results of completed tests stay hidden until the report is paid (when online payment is required). */
    private PageResponse<LabTestResponse> guard(PageResponse<LabTestResponse> page) {
        return new PageResponse<>(payments.forPatient(page.content()), page.page(), page.size(), page.totalElements(),
                page.totalPages());
    }

    /** All of the patient's lab tests (requested, collected, completed, cancelled), newest first. */
    @Transactional(readOnly = true)
    public PageResponse<LabTestResponse> labTests(int page, int size) {
        return guard(lab.search(null, null, selfId(), null, page, size));
    }

    @Transactional(readOnly = true)
    public LabTestResponse labTest(Long id) {
        LabTestResponse t = lab.get(id);
        if (!t.patientId().equals(selfId())) {
            throw new ResourceNotFoundException("Lab test", id);
        }
        return payments.forPatient(List.of(t)).getFirst();
    }

    public LabInfo labInfo() {
        var l = properties.lab();
        return l == null ? new LabInfo(null, null, null) : new LabInfo(l.location(), l.hours(), l.instructions());
    }

    @Transactional(readOnly = true)
    public List<com.hms.patient.PatientDtos.DocumentResponse> documents() {
        return patientService.documents(selfId());
    }

    @Transactional
    public com.hms.patient.PatientDtos.DocumentResponse upload(org.springframework.web.multipart.MultipartFile file,
                                                               String category, String description) {
        if (!uploadLimiter.tryAcquire("portal-upload:" + CurrentUser.userId())) {
            throw new BusinessException("Too many uploads. Please try again later.");
        }
        return patientService.upload(selfId(), file, category, description, true);
    }

    @Transactional(readOnly = true)
    public com.hms.patient.PatientService.DocumentContent download(Long documentId) {
        return patientService.download(selfId(), documentId);
    }

    @Transactional
    public void deleteDocument(Long documentId) {
        patientService.deleteDocument(selfId(), documentId, true);
    }

    @Transactional(readOnly = true)
    public PageResponse<InvoiceSummary> invoices(int page, int size) {
        return billing.search(null, null, selfId(), null, null, page, size);
    }

    @Transactional(readOnly = true)
    public InvoiceResponse invoice(Long id) {
        InvoiceResponse inv = billing.get(id);
        if (!inv.patientId().equals(selfId())) {
            throw new ResourceNotFoundException("Invoice", id);
        }
        return inv;
    }

    /** "Pay at reception" for what is still owed on an invoice; staff approve it when they have the cash. */
    @Transactional
    public com.hms.payment.PaymentDtos.PaymentResponse payInvoice(Long id) {
        limitPayments();
        return payments.payInvoiceInCash(self(), invoice(id));
    }

    /** What changed in the last two weeks, newest first; worked out from the records, so it is always current. */
    @Transactional(readOnly = true)
    public List<PortalNotice> notices() {
        Long me = selfId();
        java.time.Instant since = java.time.Instant.now().minus(java.time.Duration.ofDays(14));
        List<PortalNotice> out = new java.util.ArrayList<>();
        for (AppointmentResponse a : appointments.search(null, null, me, null, null, null, true, 0, 100).content()) {
            if (a.decidedAt() == null || a.decidedAt().isBefore(since)) {
                continue;
            }
            String when = a.date() + " at " + a.startTime();
            if (a.status() == AppointmentStatus.SCHEDULED) {
                out.add(new PortalNotice("appt-" + a.id(), "SUCCESS", "Appointment confirmed",
                        a.doctorName() + " accepted your appointment on " + when + ".", "/portal/appointments", a.decidedAt()));
            } else if (a.status() == AppointmentStatus.REJECTED) {
                out.add(new PortalNotice("appt-" + a.id(), "WARNING", "Appointment not accepted",
                        a.doctorName() + " cannot see you on " + when + ": " + a.cancelReason()
                                + ". You can book another time.", "/portal/appointments?tab=past", a.decidedAt()));
            }
        }
        for (var p : payments.list(me)) {
            java.time.Instant at = p.paidAt() != null ? p.paidAt() : p.createdAt();
            if (at.isBefore(since)) {
                continue;
            }
            String route = "/portal/payments/" + p.id();
            switch (p.status()) {
                case REJECTED -> out.add(new PortalNotice("pay-" + p.id(), "WARNING", "Payment not approved",
                        p.description() + ": " + p.statusMessage() + ". Please try again.", route, at));
                case REFUND_DUE -> out.add(new PortalNotice("pay-" + p.id(), "INFO", "Refund on the way",
                        p.statusMessage(), route, at));
                case REFUNDED -> out.add(new PortalNotice("pay-" + p.id(), "SUCCESS", "Payment refunded",
                        p.description(), route, at));
                default -> {
                    if (p.status() == com.hms.payment.OnlinePayment.Status.SUCCESS
                            && p.purpose() == com.hms.payment.OnlinePayment.Purpose.LAB) {
                        out.add(new PortalNotice("pay-" + p.id(), "SUCCESS", "Lab reports are open",
                                "Your payment was received. You can read and download the reports.",
                                "/portal/lab-results", at));
                    } else if (p.status() == com.hms.payment.OnlinePayment.Status.SUCCESS
                            && p.purpose() == com.hms.payment.OnlinePayment.Purpose.INVOICE) {
                        out.add(new PortalNotice("pay-" + p.id(), "SUCCESS", "Payment received",
                                p.description() + " was paid. Thank you.", "/portal/invoices", at));
                    }
                }
            }
        }
        var due = payments.required() ? payments.labDue(me) : null;
        if (due != null && due.count() > 0 && due.waiting() == null) {
            out.add(new PortalNotice("lab-due", "INFO", "Lab reports ready",
                    due.count() + " report" + (due.count() == 1 ? " is" : "s are") + " ready. Pay LKR "
                            + due.amount().toPlainString() + " to open " + (due.count() == 1 ? "it." : "them."),
                    "/portal/lab-results", java.time.Instant.now()));
        }
        out.sort(java.util.Comparator.comparing(PortalNotice::at).reversed());
        return out.size() > 12 ? out.subList(0, 12) : out;
    }

    private Long selfId() {
        return self().getId();
    }

    private Patient self() {
        return patients.findByUserId(CurrentUser.userId())
                .orElseThrow(() -> new AccessDeniedException("No patient record is linked to this account"));
    }
}
