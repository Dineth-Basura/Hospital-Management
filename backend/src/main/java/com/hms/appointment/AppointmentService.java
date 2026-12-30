package com.hms.appointment;

import com.hms.appointment.AppointmentDtos.*;
import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.doctor.Doctor;
import com.hms.doctor.DoctorRepository;
import com.hms.doctor.DoctorSchedule;
import com.hms.doctor.DoctorScheduleRepository;
import com.hms.patient.Patient;
import com.hms.patient.PatientService;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

@Service
@RequiredArgsConstructor
public class AppointmentService {

    private static final List<AppointmentStatus> INACTIVE = AppointmentStatus.FREES_SLOT;
    private static final Map<AppointmentStatus, Set<AppointmentStatus>> TRANSITIONS = Map.of(
            AppointmentStatus.SCHEDULED, EnumSet.of(AppointmentStatus.CHECKED_IN, AppointmentStatus.NO_SHOW,
                    AppointmentStatus.COMPLETED),
            AppointmentStatus.CHECKED_IN, EnumSet.of(AppointmentStatus.COMPLETED),
            AppointmentStatus.COMPLETED, EnumSet.noneOf(AppointmentStatus.class),
            AppointmentStatus.CANCELLED, EnumSet.noneOf(AppointmentStatus.class),
            AppointmentStatus.NO_SHOW, EnumSet.noneOf(AppointmentStatus.class),
            // Confirmed or released only by the online payment flow.
            AppointmentStatus.PENDING_PAYMENT, EnumSet.noneOf(AppointmentStatus.class),
            // Decided only through accept / reject.
            AppointmentStatus.PENDING_DOCTOR_APPROVAL, EnumSet.noneOf(AppointmentStatus.class),
            AppointmentStatus.REJECTED, EnumSet.noneOf(AppointmentStatus.class));

    private final AppointmentRepository appointments;
    private final DoctorRepository doctors;
    private final DoctorScheduleRepository schedules;
    private final com.hms.doctor.DoctorLeaveRepository leaves;
    private final PatientService patientService;
    private final org.springframework.context.ApplicationEventPublisher events;

    /** Hours a doctor has to answer a booking request before reception is asked to step in. */
    @org.springframework.beans.factory.annotation.Value("${hms.appointments.approval-hours:24}")
    private int approvalHours = 24;

    @Transactional(readOnly = true)
    public PageResponse<AppointmentResponse> search(String q, Long doctorId, Long patientId, AppointmentStatus status,
                                                    LocalDate from, LocalDate to, int page, int size) {
        return search(q, doctorId, patientId, status, from, to, false, page, size);
    }

    /** {@code includePending}: also list bookings still waiting for online payment (the patient's own view). */
    @Transactional(readOnly = true)
    public PageResponse<AppointmentResponse> search(String q, Long doctorId, Long patientId, AppointmentStatus status,
                                                    LocalDate from, LocalDate to, boolean includePending, int page,
                                                    int size) {
        return PageResponse.of(appointments.search(StringUtils.hasText(q) ? q.trim() : null, doctorId, patientId,
                status, from, to, includePending, Pages.of(page, size, Sort.by("appointmentDate", "startTime"))),
                AppointmentResponse::from);
    }

    @Transactional(readOnly = true)
    public List<AppointmentResponse> toReschedule() {
        return appointments.findByStatusAndNeedsRescheduleTrueOrderByAppointmentDateAscStartTimeAsc(AppointmentStatus.SCHEDULED)
                .stream().map(AppointmentResponse::from).toList();
    }

    @Transactional(readOnly = true)
    public AppointmentResponse get(Long id) {
        return AppointmentResponse.from(find(id));
    }

    /** Booked by staff: confirmed straight away unless the doctor wants to accept every appointment. */
    @Transactional
    public AppointmentResponse book(BookRequest req) {
        Appointment a = create(req, AppointmentStatus.SCHEDULED);
        if (a.getDoctor().isRequireApproval()) {
            askDoctor(a);
        }
        return AppointmentResponse.from(a);
    }

    /** Booked by a patient without an online payment: waits for the doctor to accept. */
    @Transactional
    public AppointmentResponse request(BookRequest req) {
        Appointment a = create(req, AppointmentStatus.PENDING_DOCTOR_APPROVAL);
        askDoctor(a);
        return AppointmentResponse.from(a);
    }

    /** Books the slot but holds it until the patient's payment is confirmed. */
    @Transactional
    public Appointment bookAwaitingPayment(BookRequest req, java.time.Instant holdUntil) {
        Appointment a = create(req, AppointmentStatus.PENDING_PAYMENT);
        a.setHoldUntil(holdUntil);
        return a;
    }

    /** Keeps the slot of an unpaid booking until the given time (e.g. while reception checks a payment). */
    @Transactional
    public void holdUntil(Long id, java.time.Instant until) {
        Appointment a = find(id);
        if (a.getStatus() == AppointmentStatus.PENDING_PAYMENT) {
            a.setHoldUntil(until);
        }
    }

    private static void askDoctor(Appointment a) {
        a.setStatus(AppointmentStatus.PENDING_DOCTOR_APPROVAL);
        a.setApprovalRequestedAt(java.time.Instant.now());
        a.setDecidedAt(null);
        a.setDecidedBy(null);
        a.setHoldUntil(null);
    }

    // ---------------------------------------------------------------- doctor decisions

    @Transactional
    public AppointmentResponse accept(Long id, String by) {
        Appointment a = find(id);
        if (a.getStatus() == AppointmentStatus.SCHEDULED) {
            return AppointmentResponse.from(a);
        }
        requireWaitingForDoctor(a);
        if (!LocalDateTime.of(a.getAppointmentDate(), a.getEndTime()).isAfter(LocalDateTime.now())) {
            throw new BusinessException("The time of this appointment has already passed. Reception can move it to a new time.");
        }
        a.setStatus(AppointmentStatus.SCHEDULED);
        a.setDecidedAt(java.time.Instant.now());
        a.setDecidedBy(by);
        return AppointmentResponse.from(a);
    }

    /** Frees the slot; a payment already made is put on the refund list. */
    @Transactional
    public AppointmentResponse reject(Long id, String reason, String by) {
        Appointment a = find(id);
        requireWaitingForDoctor(a);
        a.setStatus(AppointmentStatus.REJECTED);
        a.setCancelReason(reason.trim());
        a.setDecidedAt(java.time.Instant.now());
        a.setDecidedBy(by);
        a.setNeedsReschedule(false);
        events.publishEvent(new AppointmentClosedEvent(a.getId(), "Doctor could not take the appointment"));
        return AppointmentResponse.from(a);
    }

    private static void requireWaitingForDoctor(Appointment a) {
        if (a.getStatus() != AppointmentStatus.PENDING_DOCTOR_APPROVAL) {
            throw new BusinessException("This appointment is not waiting for the doctor's answer any more. Please refresh.");
        }
    }

    /** Requests the doctor has not answered within {@code hms.appointments.approval-hours}. */
    @Transactional(readOnly = true)
    public List<AppointmentResponse> overdueRequests() {
        return findOverdue().stream().map(AppointmentResponse::from).toList();
    }

    @Transactional(readOnly = true)
    public long countOverdueRequests() {
        return findOverdue().size();
    }

    private List<Appointment> findOverdue() {
        return appointments.findOverdueRequests(
                java.time.Instant.now().minus(java.time.Duration.ofHours(Math.max(1, approvalHours))),
                LocalDate.now(), LocalTime.now());
    }

    /**
     * Payment confirmed: the held booking goes to the doctor to accept. If the hold had already expired, the slot is
     * taken again when it is still free; returns false when it is not, or when the time has passed (the payment then
     * needs a refund).
     */
    @Transactional
    public boolean confirmPaid(Long id) {
        Appointment a = find(id);
        a.setBilled(true);
        if (a.getStatus() == AppointmentStatus.PENDING_PAYMENT) {
            if (!LocalDateTime.of(a.getAppointmentDate(), a.getStartTime()).isAfter(LocalDateTime.now())) {
                a.setStatus(AppointmentStatus.CANCELLED);
                a.setCancelReason("The appointment time passed before the payment was confirmed");
                return false;
            }
            askDoctor(a);
            return true;
        }
        if (a.getStatus() == AppointmentStatus.CANCELLED && PAYMENT_EXPIRED.equals(a.getCancelReason())) {
            Doctor doctor = doctors.findByIdForUpdate(a.getDoctor().getId()).orElseThrow();
            try {
                validateSlot(doctor, a.getPatient(), a.getAppointmentDate(), a.getStartTime(), a.getId());
            } catch (BusinessException e) {
                return false;
            }
            a.setCancelReason(null);
            askDoctor(a);
            return true;
        }
        return false;
    }

    /** The payment was not completed in time (or was cancelled): release the held slot. */
    @Transactional
    public void releaseUnpaid(Long id, String reason) {
        Appointment a = find(id);
        if (a.getStatus() == AppointmentStatus.PENDING_PAYMENT) {
            a.setStatus(AppointmentStatus.CANCELLED);
            a.setCancelReason(reason);
            a.setHoldUntil(null);
        }
    }

    /**
     * Online bookings still waiting for payment after their hold time give the slot back, except those whose cash or
     * bank slip payment is waiting for staff approval ({@code keep}).
     */
    @Transactional
    public void releaseStaleHolds(java.time.Duration defaultHold, java.util.Collection<Long> keep) {
        java.time.Instant now = java.time.Instant.now();
        for (Appointment a : appointments.findByStatus(AppointmentStatus.PENDING_PAYMENT)) {
            java.time.Instant until = a.getHoldUntil() != null ? a.getHoldUntil() : a.getCreatedAt().plus(defaultHold);
            if (until.isBefore(now) && !keep.contains(a.getId())) {
                a.setStatus(AppointmentStatus.CANCELLED);
                a.setCancelReason(PAYMENT_EXPIRED);
                a.setHoldUntil(null);
            }
        }
    }

    public static final String PAYMENT_EXPIRED = "Online payment was not completed in time";

    private Appointment create(BookRequest req, AppointmentStatus initialStatus) {
        Patient patient = patientService.find(req.patientId());
        if (!patient.isActive()) {
            throw new BusinessException("Patient record is inactive");
        }
        Doctor doctor = doctors.findByIdForUpdate(req.doctorId())
                .orElseThrow(() -> new ResourceNotFoundException("Doctor", req.doctorId()));
        if (!doctor.isActive()) {
            throw new BusinessException("Doctor is not currently accepting appointments");
        }
        LocalTime end = validateSlot(doctor, patient, req.date(), req.startTime(), null);
        Appointment a = new Appointment();
        a.setAppointmentNo("AP-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase());
        a.setPatient(patient);
        a.setDoctor(doctor);
        a.setAppointmentDate(req.date());
        a.setStartTime(req.startTime());
        a.setEndTime(end);
        a.setType(req.type() == null ? AppointmentType.CONSULTATION : req.type());
        a.setReason(req.reason());
        a.setFee(doctor.getConsultationFee());
        a.setStatus(initialStatus);
        return appointments.save(a);
    }

    @Transactional
    public AppointmentResponse reschedule(Long id, RescheduleRequest req) {
        Appointment a = find(id);
        boolean waiting = a.getStatus() == AppointmentStatus.PENDING_DOCTOR_APPROVAL;
        if (a.getStatus() != AppointmentStatus.SCHEDULED && !waiting) {
            throw new BusinessException("Only upcoming appointments can be moved");
        }
        Long doctorId = req.doctorId() == null ? a.getDoctor().getId() : req.doctorId();
        boolean otherDoctor = !doctorId.equals(a.getDoctor().getId());
        Doctor doctor = doctors.findByIdForUpdate(doctorId)
                .orElseThrow(() -> new ResourceNotFoundException("Doctor", doctorId));
        if (otherDoctor && !doctor.isActive()) {
            throw new BusinessException("Doctor is not currently accepting appointments");
        }
        LocalTime end = validateSlot(doctor, a.getPatient(), req.date(), req.startTime(), a.getId());
        a.setDoctor(doctor);
        if (waiting || (otherDoctor && doctor.isRequireApproval())) {
            askDoctor(a);
        }
        a.setAppointmentDate(req.date());
        a.setStartTime(req.startTime());
        a.setEndTime(end);
        a.setNeedsReschedule(false);
        return AppointmentResponse.from(a);
    }

    @Transactional
    public AppointmentResponse cancel(Long id, String reason) {
        Appointment a = find(id);
        if (a.getStatus() != AppointmentStatus.SCHEDULED && a.getStatus() != AppointmentStatus.CHECKED_IN
                && a.getStatus() != AppointmentStatus.PENDING_DOCTOR_APPROVAL) {
            throw new BusinessException("This appointment can no longer be cancelled");
        }
        a.setStatus(AppointmentStatus.CANCELLED);
        a.setCancelReason(reason.trim());
        a.setNeedsReschedule(false);
        events.publishEvent(new AppointmentClosedEvent(a.getId(), reason.trim()));
        return AppointmentResponse.from(a);
    }

    @Transactional
    public AppointmentResponse updateStatus(Long id, AppointmentStatus next) {
        Appointment a = find(id);
        if (next == AppointmentStatus.CANCELLED) {
            throw new BusinessException("Use the cancel action to cancel an appointment");
        }
        if (!TRANSITIONS.get(a.getStatus()).contains(next)) {
            throw new BusinessException("Cannot change status from " + a.getStatus() + " to " + next);
        }
        a.setStatus(next);
        return AppointmentResponse.from(a);
    }

    public Appointment find(Long id) {
        return appointments.findById(id).orElseThrow(() -> new ResourceNotFoundException("Appointment", id));
    }

    private LocalTime validateSlot(Doctor doctor, Patient patient, LocalDate date, LocalTime start, Long excludeId) {
        if (LocalDateTime.of(date, start).isBefore(LocalDateTime.now())) {
            throw new BusinessException("Appointments cannot be booked in the past");
        }
        if (date.isAfter(LocalDate.now().plusMonths(6))) {
            throw new BusinessException("Appointments can be booked at most 6 months ahead");
        }
        DoctorSchedule schedule = schedules.findByDoctorIdAndDayOfWeek(doctor.getId(), date.getDayOfWeek())
                .orElseThrow(() -> new BusinessException(doctor.getFullName() + " does not consult on "
                        + date.getDayOfWeek().name().charAt(0) + date.getDayOfWeek().name().substring(1).toLowerCase()));
        LocalTime end = start.plusMinutes(schedule.getSlotMinutes());
        if (start.isBefore(schedule.getStartTime()) || end.isAfter(schedule.getEndTime()) || !end.isAfter(start)) {
            throw new BusinessException("Selected time is outside the doctor's consulting hours ("
                    + schedule.getStartTime() + " - " + schedule.getEndTime() + ")");
        }
        leaves.findOverlapping(doctor.getId(), date, date).stream()
                .filter(l -> l.blocks(date, start, end)).findFirst()
                .ifPresent(l -> {
                    throw new BusinessException(doctor.getFullName() + " is on leave at this time"
                            + (l.getReason() == null || l.getReason().isBlank() ? "" : " (" + l.getReason() + ")")
                            + ". Please choose another time.");
                });
        List<Appointment> sameDay = appointments.findByDoctorIdAndAppointmentDateAndStatusNotIn(doctor.getId(), date, INACTIVE);
        boolean clash = sameDay.stream().filter(a -> !a.getId().equals(excludeId))
                .anyMatch(a -> a.getStartTime().isBefore(end) && a.getEndTime().isAfter(start));
        if (clash) {
            throw new BusinessException("This time slot is already booked for " + doctor.getFullName());
        }
        if (schedule.getMaxPatients() != null && sameDay.stream().filter(a -> !a.getId().equals(excludeId)).count()
                >= schedule.getMaxPatients()) {
            throw new BusinessException("The doctor's daily patient limit has been reached");
        }
        boolean patientClash = appointments.findByPatientIdAndAppointmentDateAndStatusNotIn(patient.getId(), date, INACTIVE)
                .stream().filter(a -> !a.getId().equals(excludeId))
                .anyMatch(a -> a.getStartTime().isBefore(end) && a.getEndTime().isAfter(start));
        if (patientClash) {
            throw new BusinessException("The patient already has an appointment at this time");
        }
        return end;
    }
}
