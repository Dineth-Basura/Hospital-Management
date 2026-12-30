package com.hms.appointment;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;

public final class AppointmentDtos {
    private AppointmentDtos() {
    }

    public record BookRequest(@NotNull Long patientId, @NotNull Long doctorId, @NotNull LocalDate date,
                              @NotNull LocalTime startTime, AppointmentType type, @Size(max = 500) String reason) {
    }

    /** {@code doctorId} moves the appointment to another doctor; null keeps the current one. */
    public record RescheduleRequest(@NotNull LocalDate date, @NotNull LocalTime startTime, Long doctorId) {
    }

    public record RejectRequest(@NotBlank @Size(max = 255) String reason) {
    }

    public record CancelRequest(@NotBlank @Size(max = 255) String reason) {
    }

    public record StatusRequest(@NotNull AppointmentStatus status) {
    }

    public record AppointmentResponse(Long id, String appointmentNo, Long patientId, String patientNo,
                                      String patientName, Long doctorId, String doctorName, String departmentName,
                                      LocalDate date, LocalTime startTime, LocalTime endTime, AppointmentType type,
                                      AppointmentStatus status, String reason, String cancelReason, BigDecimal fee,
                                      boolean billed, boolean needsReschedule,
                                      java.time.Instant requestedAt, java.time.Instant decidedAt,
                                      java.time.Instant holdUntil, String paymentState) {
        public static AppointmentResponse from(Appointment a) {
            return new AppointmentResponse(a.getId(), a.getAppointmentNo(), a.getPatient().getId(),
                    a.getPatient().getPatientNo(), a.getPatient().getFullName(), a.getDoctor().getId(),
                    a.getDoctor().getFullName(),
                    a.getDoctor().getDepartment() == null ? null : a.getDoctor().getDepartment().getName(),
                    a.getAppointmentDate(), a.getStartTime(), a.getEndTime(), a.getType(), a.getStatus(),
                    a.getReason(), a.getCancelReason(), a.getFee(), a.isBilled(), a.isNeedsReschedule(),
                    a.getApprovalRequestedAt(), a.getDecidedAt(), a.getHoldUntil(), null);
        }

        /** Portal only: how the patient chose to pay a booking that still waits for payment approval. */
        public AppointmentResponse withPaymentState(String state) {
            return new AppointmentResponse(id, appointmentNo, patientId, patientNo, patientName, doctorId, doctorName,
                    departmentName, date, startTime, endTime, type, status, reason, cancelReason, fee, billed,
                    needsReschedule, requestedAt, decidedAt, holdUntil, state);
        }
    }
}
