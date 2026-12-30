package com.hms.admission;

import com.hms.common.crypto.EncryptedStringConverter;
import com.hms.common.entity.BaseEntity;
import com.hms.department.Department;
import com.hms.doctor.Doctor;
import com.hms.patient.Patient;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;

@Getter
@Setter
@Entity
@Table(name = "admissions", indexes = {
        @Index(name = "idx_adm_patient", columnList = "patient_id"),
        @Index(name = "idx_adm_status", columnList = "status")})
public class Admission extends BaseEntity {

    @Column(name = "admission_no", nullable = false, unique = true, length = 20)
    private String admissionNo;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "patient_id", nullable = false, foreignKey = @ForeignKey(name = "fk_adm_patient"))
    private Patient patient;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "doctor_id", nullable = false, foreignKey = @ForeignKey(name = "fk_adm_doctor"))
    private Doctor doctor;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "department_id", foreignKey = @ForeignKey(name = "fk_adm_department"))
    private Department department;

    @Column(nullable = false, length = 60)
    private String ward;

    @Column(name = "bed_no", nullable = false, length = 20)
    private String bedNo;

    @Column(name = "admitted_at", nullable = false)
    private Instant admittedAt;

    @Column(name = "discharged_at")
    private Instant dischargedAt;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(columnDefinition = "TEXT")
    private String reason;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(name = "discharge_summary", columnDefinition = "TEXT")
    private String dischargeSummary;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private AdmissionStatus status = AdmissionStatus.ADMITTED;

    @Column(name = "daily_rate", nullable = false, precision = 12, scale = 2)
    private BigDecimal dailyRate;

    @Column(nullable = false)
    private boolean billed;

    /** Charged days: every started 24h period, minimum one day. */
    public long chargeableDays() {
        Instant end = dischargedAt != null ? dischargedAt : Instant.now();
        long hours = Duration.between(admittedAt, end).toHours();
        return Math.max(1, (hours + 23) / 24);
    }
}
