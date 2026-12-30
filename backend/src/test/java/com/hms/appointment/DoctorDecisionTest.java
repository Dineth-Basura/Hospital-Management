package com.hms.appointment;

import com.hms.appointment.AppointmentDtos.BookRequest;
import com.hms.appointment.AppointmentDtos.RescheduleRequest;
import com.hms.common.exception.BusinessException;
import com.hms.doctor.Doctor;
import com.hms.doctor.DoctorLeaveRepository;
import com.hms.doctor.DoctorRepository;
import com.hms.doctor.DoctorSchedule;
import com.hms.doctor.DoctorScheduleRepository;
import com.hms.patient.Patient;
import com.hms.patient.PatientService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.context.ApplicationEventPublisher;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

/** Doctors accept or reject bookings; reception can move unanswered ones. */
class DoctorDecisionTest {

    private final AppointmentRepository repo = mock(AppointmentRepository.class);
    private final DoctorRepository doctors = mock(DoctorRepository.class);
    private final DoctorScheduleRepository schedules = mock(DoctorScheduleRepository.class);
    private final DoctorLeaveRepository leaves = mock(DoctorLeaveRepository.class);
    private final PatientService patients = mock(PatientService.class);
    private final ApplicationEventPublisher events = mock(ApplicationEventPublisher.class);
    private final LocalDate day = LocalDate.now().plusDays(3);
    private AppointmentService service;
    private Doctor first;
    private Doctor second;

    @BeforeEach
    void setUp() {
        service = new AppointmentService(repo, doctors, schedules, leaves, patients, events);
        first = doctor(1L);
        second = doctor(2L);
        DoctorSchedule s = new DoctorSchedule();
        s.setStartTime(LocalTime.of(8, 0));
        s.setEndTime(LocalTime.of(18, 0));
        s.setSlotMinutes(20);
        when(schedules.findByDoctorIdAndDayOfWeek(anyLong(), any())).thenReturn(Optional.of(s));
        when(repo.findByDoctorIdAndAppointmentDateAndStatusNotIn(anyLong(), any(), anyList())).thenReturn(List.of());
        when(repo.findByPatientIdAndAppointmentDateAndStatusNotIn(anyLong(), any(), anyList())).thenReturn(List.of());
        when(leaves.findOverlapping(anyLong(), any(), any())).thenReturn(List.of());
        when(repo.save(any())).thenAnswer(i -> i.getArgument(0));
        when(patients.find(9L)).thenReturn(patient());
    }

    @Test
    void paidBookingWaitsForTheDoctorThenIsAccepted() {
        Appointment a = appointment(AppointmentStatus.PENDING_PAYMENT);
        assertThat(service.confirmPaid(5L)).isTrue();
        assertThat(a.getStatus()).isEqualTo(AppointmentStatus.PENDING_DOCTOR_APPROVAL);
        assertThat(a.getApprovalRequestedAt()).isNotNull();

        assertThat(service.accept(5L, "dr.one").status()).isEqualTo(AppointmentStatus.SCHEDULED);
        assertThat(a.getDecidedBy()).isEqualTo("dr.one");
        // Pressing Accept twice is harmless; rejecting afterwards is not possible.
        service.accept(5L, "dr.one");
        assertThatThrownBy(() -> service.reject(5L, "late", "dr.one")).isInstanceOf(BusinessException.class);
        verifyNoInteractions(events);
    }

    @Test
    void rejectionFreesTheSlotAndAsksForARefund() {
        Appointment a = appointment(AppointmentStatus.PENDING_DOCTOR_APPROVAL);
        service.reject(5L, " In surgery ", "dr.one");
        assertThat(a.getStatus()).isEqualTo(AppointmentStatus.REJECTED);
        assertThat(a.getCancelReason()).isEqualTo("In surgery");
        assertThat(AppointmentStatus.FREES_SLOT).contains(AppointmentStatus.REJECTED)
                .doesNotContain(AppointmentStatus.PENDING_DOCTOR_APPROVAL, AppointmentStatus.PENDING_PAYMENT);
        verify(events).publishEvent(any(AppointmentClosedEvent.class));
    }

    @Test
    void receptionBookingsAreConfirmedUnlessTheDoctorWantsToApprove() {
        BookRequest req = new BookRequest(9L, 1L, day, LocalTime.of(10, 0), null, null);
        assertThat(service.book(req).status()).isEqualTo(AppointmentStatus.SCHEDULED);
        first.setRequireApproval(true);
        assertThat(service.book(req).status()).isEqualTo(AppointmentStatus.PENDING_DOCTOR_APPROVAL);
        first.setRequireApproval(false);
        assertThat(service.request(req).status()).isEqualTo(AppointmentStatus.PENDING_DOCTOR_APPROVAL);
    }

    @Test
    void receptionCanMoveAnUnansweredRequestToAnotherDoctor() {
        Appointment a = appointment(AppointmentStatus.PENDING_DOCTOR_APPROVAL);
        a.setApprovalRequestedAt(Instant.now().minus(Duration.ofDays(2)));
        service.reschedule(5L, new RescheduleRequest(day, LocalTime.of(11, 0), 2L));
        assertThat(a.getDoctor().getId()).isEqualTo(2L);
        assertThat(a.getStatus()).isEqualTo(AppointmentStatus.PENDING_DOCTOR_APPROVAL);
        assertThat(a.getApprovalRequestedAt()).isAfter(Instant.now().minusSeconds(60));
    }

    @Test
    void theOnlyWayOutOfAWaitingRequestIsAcceptOrReject() {
        appointment(AppointmentStatus.PENDING_DOCTOR_APPROVAL);
        assertThatThrownBy(() -> service.updateStatus(5L, AppointmentStatus.SCHEDULED)).isInstanceOf(BusinessException.class);
        assertThatThrownBy(() -> service.updateStatus(5L, AppointmentStatus.CHECKED_IN)).isInstanceOf(BusinessException.class);
    }

    @Test
    void heldSlotsAreReleasedExceptThoseBeingChecked() {
        Appointment stale = appointment(AppointmentStatus.PENDING_PAYMENT);
        stale.setHoldUntil(Instant.now().minusSeconds(10));
        Appointment checking = new Appointment();
        checking.setId(6L);
        checking.setStatus(AppointmentStatus.PENDING_PAYMENT);
        checking.setHoldUntil(Instant.now().minusSeconds(10));
        when(repo.findByStatus(AppointmentStatus.PENDING_PAYMENT)).thenReturn(List.of(stale, checking));
        service.releaseStaleHolds(Duration.ofMinutes(15), List.of(6L));
        assertThat(stale.getStatus()).isEqualTo(AppointmentStatus.CANCELLED);
        assertThat(checking.getStatus()).isEqualTo(AppointmentStatus.PENDING_PAYMENT);
    }

    @Test
    void paymentAfterTheAppointmentTimeConfirmsNothing() {
        Appointment a = appointment(AppointmentStatus.PENDING_PAYMENT);
        a.setAppointmentDate(LocalDate.now().minusDays(1));
        assertThat(service.confirmPaid(5L)).isFalse();
        assertThat(a.getStatus()).isEqualTo(AppointmentStatus.CANCELLED);
    }

    private Appointment appointment(AppointmentStatus status) {
        Appointment a = new Appointment();
        a.setId(5L);
        a.setDoctor(first);
        a.setPatient(patient());
        a.setAppointmentDate(day);
        a.setStartTime(LocalTime.of(10, 0));
        a.setEndTime(LocalTime.of(10, 20));
        a.setStatus(status);
        when(repo.findById(5L)).thenReturn(Optional.of(a));
        return a;
    }

    private Doctor doctor(Long id) {
        Doctor d = new Doctor();
        d.setId(id);
        d.setFirstName("Doc");
        d.setLastName("No" + id);
        when(doctors.findByIdForUpdate(id)).thenReturn(Optional.of(d));
        return d;
    }

    private static Patient patient() {
        Patient p = new Patient();
        p.setId(9L);
        p.setFirstName("Pat");
        p.setLastName("Ient");
        return p;
    }
}
