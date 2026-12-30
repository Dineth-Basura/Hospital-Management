package com.hms.appointment;

import com.hms.common.entity.BaseEntity;
import com.hms.doctor.Doctor;
import com.hms.patient.Patient;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;

@Getter
@Setter
@Entity
@Table(name = "appointments", indexes = {
        @Index(name = "idx_appt_doctor_date", columnList = "doctor_id, appointment_date"),
        @Index(name = "idx_appt_patient", columnList = "patient_id"),
        @Index(name = "idx_appt_date_status", columnList = "appointment_date, status")})
public class Appointment extends BaseEntity {

    @Column(name = "appointment_no", nullable = false, unique = true, length = 20)
    private String appointmentNo;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "patient_id", nullable = false, foreignKey = @ForeignKey(name = "fk_appt_patient"))
    private Patient patient;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "doctor_id", nullable = false, foreignKey = @ForeignKey(name = "fk_appt_doctor"))
    private Doctor doctor;

    @Column(name = "appointment_date", nullable = false)
    private LocalDate appointmentDate;

    @Column(name = "start_time", nullable = false)
    private LocalTime startTime;

    @Column(name = "end_time", nullable = false)
    private LocalTime endTime;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private AppointmentType type = AppointmentType.CONSULTATION;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 30)
    private AppointmentStatus status = AppointmentStatus.SCHEDULED;

    @Column(length = 500)
    private String reason;

    @Column(name = "cancel_reason", length = 255)
    private String cancelReason;

    @Column(nullable = false, precision = 12, scale = 2)
    private BigDecimal fee;

    @Column(nullable = false)
    private boolean billed;

    /** Set when the doctor blocked this time after it was booked; reception should move or cancel it. */
    @Column(name = "needs_reschedule", nullable = false, columnDefinition = "bit(1) not null default 0")
    private boolean needsReschedule;

    /** Until when an unpaid online booking keeps its slot; null for bookings that are not waiting for payment. */
    @Column(name = "hold_until")
    private java.time.Instant holdUntil;

    /** When the doctor was asked to accept this booking. */
    @Column(name = "approval_requested_at")
    private java.time.Instant approvalRequestedAt;

    /** When and by whom the request was accepted or rejected. */
    @Column(name = "decided_at")
    private java.time.Instant decidedAt;

    @Column(name = "decided_by", length = 50)
    private String decidedBy;
}
