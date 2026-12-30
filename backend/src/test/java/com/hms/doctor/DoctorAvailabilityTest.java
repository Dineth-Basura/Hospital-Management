package com.hms.doctor;

import com.hms.appointment.Appointment;
import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentService;
import com.hms.appointment.AppointmentDtos.BookRequest;
import com.hms.common.exception.BusinessException;
import com.hms.doctor.DoctorDtos.AvailableSlot;
import com.hms.doctor.DoctorDtos.DayAvailability;
import com.hms.patient.Patient;
import com.hms.patient.PatientService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.temporal.TemporalAdjusters;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/** Slot generation (free / booked / passed / on leave / day off) and server-side refusal of bookings in a leave. */
class DoctorAvailabilityTest {

    private static final long DOCTOR_ID = 7L;
    /** A Monday at least a week ahead, so no slot is in the past. */
    private final LocalDate monday = LocalDate.now().plusWeeks(1).with(TemporalAdjusters.nextOrSame(DayOfWeek.MONDAY));

    private final DoctorRepository doctorRepo = mock(DoctorRepository.class);
    private final DoctorScheduleRepository schedules = mock(DoctorScheduleRepository.class);
    private final AppointmentRepository appointments = mock(AppointmentRepository.class);
    private final DoctorLeaveRepository leaves = mock(DoctorLeaveRepository.class);
    private final PatientService patients = mock(PatientService.class);

    private final org.springframework.context.ApplicationEventPublisher events =
            mock(org.springframework.context.ApplicationEventPublisher.class);
    private DoctorService doctorService;
    private AppointmentService appointmentService;
    private Doctor doctor;

    @BeforeEach
    void setUp() {
        doctor = new Doctor();
        doctor.setId(DOCTOR_ID);
        doctor.setFirstName("Test");
        doctor.setLastName("Doctor");
        when(doctorRepo.findById(DOCTOR_ID)).thenReturn(Optional.of(doctor));
        when(doctorRepo.findByIdForUpdate(DOCTOR_ID)).thenReturn(Optional.of(doctor));

        DoctorSchedule s = new DoctorSchedule();
        s.setDoctor(doctor);
        s.setDayOfWeek(DayOfWeek.MONDAY);
        s.setStartTime(LocalTime.of(9, 0));
        s.setEndTime(LocalTime.of(11, 0));
        s.setSlotMinutes(30);
        when(schedules.findByDoctorIdAndDayOfWeek(eq(DOCTOR_ID), any())).thenReturn(Optional.empty());
        when(schedules.findByDoctorIdAndDayOfWeek(DOCTOR_ID, DayOfWeek.MONDAY)).thenReturn(Optional.of(s));
        when(appointments.findByDoctorIdAndAppointmentDateAndStatusNotIn(anyLong(), any(), anyList())).thenReturn(List.of());
        when(appointments.findByPatientIdAndAppointmentDateAndStatusNotIn(anyLong(), any(), anyList())).thenReturn(List.of());
        when(leaves.findOverlapping(anyLong(), any(), any())).thenReturn(List.of());

        Patient p = new Patient();
        p.setId(1L);
        when(patients.find(1L)).thenReturn(p);

        doctorService = new DoctorService(doctorRepo, schedules, null, null, appointments, null, leaves);
        appointmentService = new AppointmentService(appointments, doctorRepo, schedules, leaves, patients, events);
    }

    @Test
    void workingDayWithNoBookingsIsAllFree() {
        List<AvailableSlot> slots = doctorService.availableSlots(DOCTOR_ID, monday);
        assertThat(slots).hasSize(4).allMatch(AvailableSlot::available);
        assertThat(doctorService.availability(DOCTOR_ID, monday).message()).isNull();
    }

    @Test
    void bookedSlotIsReservedOthersStayFree() {
        Appointment a = new Appointment();
        a.setId(99L);
        a.setStartTime(LocalTime.of(9, 30));
        a.setEndTime(LocalTime.of(10, 0));
        when(appointments.findByDoctorIdAndAppointmentDateAndStatusNotIn(eq(DOCTOR_ID), eq(monday), anyList()))
                .thenReturn(List.of(a));
        List<AvailableSlot> slots = doctorService.availableSlots(DOCTOR_ID, monday);
        assertThat(slots).filteredOn(x -> !x.available()).singleElement()
                .satisfies(x -> {
                    assertThat(x.start()).isEqualTo(LocalTime.of(9, 30));
                    assertThat(x.reason()).isEqualTo("BOOKED");
                });
        assertThat(slots).filteredOn(AvailableSlot::available).hasSize(3);
    }

    @Test
    void pastDateSlotsArePassedNotBooked() {
        LocalDate pastMonday = LocalDate.now().minusWeeks(1).with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
        assertThat(doctorService.availableSlots(DOCTOR_ID, pastMonday))
                .isNotEmpty().allMatch(x -> !x.available() && "PASSED".equals(x.reason()));
    }

    @Test
    void nonWorkingDayHasNoSlotsAndAClearMessage() {
        DayAvailability day = doctorService.availability(DOCTOR_ID, monday.plusDays(1));
        assertThat(day.working()).isFalse();
        assertThat(day.slots()).isEmpty();
        assertThat(day.message()).isEqualTo("Doctor not available on this day.");
        assertThat(day.nextAvailable()).isEqualTo(monday.plusWeeks(1));
    }

    @Test
    void partDayLeaveBlocksOnlyThoseSlots() {
        when(leaves.findOverlapping(eq(DOCTOR_ID), eq(monday), eq(monday))).thenReturn(List.of(leave(monday, monday,
                LocalTime.of(10, 0), LocalTime.of(11, 0))));
        List<AvailableSlot> slots = doctorService.availableSlots(DOCTOR_ID, monday);
        assertThat(slots).filteredOn(AvailableSlot::available).extracting(AvailableSlot::start)
                .containsExactly(LocalTime.of(9, 0), LocalTime.of(9, 30));
        assertThat(slots).filteredOn(x -> !x.available()).allMatch(x -> "ON_LEAVE".equals(x.reason()));
    }

    @Test
    void wholeDayLeaveSaysDoctorOnLeave() {
        when(leaves.findOverlapping(eq(DOCTOR_ID), eq(monday), eq(monday)))
                .thenReturn(List.of(leave(monday, monday, null, null)));
        DayAvailability day = doctorService.availability(DOCTOR_ID, monday);
        assertThat(day.onLeave()).isTrue();
        assertThat(day.message()).startsWith("Doctor on leave");
        assertThat(day.slots()).noneMatch(AvailableSlot::available);
    }

    @Test
    void bookingInsideLeaveIsRefusedByTheServer() {
        when(leaves.findOverlapping(eq(DOCTOR_ID), eq(monday), eq(monday)))
                .thenReturn(List.of(leave(monday, monday.plusDays(2), null, null)));
        assertThatThrownBy(() -> appointmentService.book(
                new BookRequest(1L, DOCTOR_ID, monday, LocalTime.of(9, 0), null, null)))
                .isInstanceOf(BusinessException.class)
                .hasMessageContaining("on leave");
    }

    @Test
    void leaveBlocksOnlyItsDatesAndHours() {
        DoctorLeave l = leave(monday, monday.plusDays(1), LocalTime.of(13, 0), LocalTime.of(15, 0));
        assertThat(l.blocks(monday, LocalTime.of(14, 0), LocalTime.of(14, 30))).isTrue();
        assertThat(l.blocks(monday, LocalTime.of(12, 30), LocalTime.of(13, 0))).isFalse();
        assertThat(l.blocks(monday.plusDays(2), LocalTime.of(14, 0), LocalTime.of(14, 30))).isFalse();
    }

    private DoctorLeave leave(LocalDate from, LocalDate to, LocalTime start, LocalTime end) {
        DoctorLeave l = new DoctorLeave();
        l.setDoctor(doctor);
        l.setStartDate(from);
        l.setEndDate(to);
        l.setStartTime(start);
        l.setEndTime(end);
        l.setReason("Conference");
        return l;
    }
}
