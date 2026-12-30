package com.hms.emr;

import com.hms.appointment.Appointment;
import com.hms.common.crypto.EncryptedStringConverter;
import com.hms.common.entity.BaseEntity;
import com.hms.doctor.Doctor;
import com.hms.patient.Patient;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.math.BigDecimal;
import java.time.LocalDate;

/** One clinical encounter. Clinical free text is encrypted at rest (AES-256-GCM). */
@Getter
@Setter
@Entity
@Table(name = "medical_records", indexes = {
        @Index(name = "idx_records_patient", columnList = "patient_id, visit_date"),
        @Index(name = "idx_records_doctor", columnList = "doctor_id")})
public class MedicalRecord extends BaseEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "patient_id", nullable = false, foreignKey = @ForeignKey(name = "fk_records_patient"))
    private Patient patient;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "doctor_id", nullable = false, foreignKey = @ForeignKey(name = "fk_records_doctor"))
    private Doctor doctor;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "appointment_id", unique = true, foreignKey = @ForeignKey(name = "fk_records_appointment"))
    private Appointment appointment;

    @Column(name = "visit_date", nullable = false)
    private LocalDate visitDate;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(name = "chief_complaint", columnDefinition = "TEXT")
    private String chiefComplaint;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(columnDefinition = "TEXT")
    private String symptoms;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(nullable = false, columnDefinition = "TEXT")
    private String diagnosis;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(columnDefinition = "TEXT")
    private String treatment;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(columnDefinition = "TEXT")
    private String notes;

    @Column(name = "blood_pressure", length = 10)
    private String bloodPressure;

    @Column(name = "pulse_rate")
    private Integer pulseRate;

    @Column(precision = 4, scale = 1)
    private BigDecimal temperature;

    @Column(name = "weight_kg", precision = 5, scale = 1)
    private BigDecimal weightKg;

    @Column(name = "follow_up_date")
    private LocalDate followUpDate;

    /** When the authoring doctor last corrected the record; null if it was never changed. */
    @Column(name = "edited_at")
    private java.time.Instant editedAt;
}
