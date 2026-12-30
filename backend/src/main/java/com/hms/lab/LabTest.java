package com.hms.lab;

import com.hms.common.crypto.EncryptedStringConverter;
import com.hms.common.entity.BaseEntity;
import com.hms.doctor.Doctor;
import com.hms.emr.MedicalRecord;
import com.hms.patient.Patient;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.math.BigDecimal;
import java.time.Instant;

@Getter
@Setter
@Entity
@Table(name = "lab_tests", indexes = {
        @Index(name = "idx_lab_status", columnList = "status"),
        @Index(name = "idx_lab_patient", columnList = "patient_id")})
public class LabTest extends BaseEntity {

    public enum Priority { ROUTINE, URGENT }

    @Column(name = "request_no", nullable = false, unique = true, length = 20)
    private String requestNo;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "patient_id", nullable = false, foreignKey = @ForeignKey(name = "fk_lab_patient"))
    private Patient patient;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "doctor_id", nullable = false, foreignKey = @ForeignKey(name = "fk_lab_doctor"))
    private Doctor doctor;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "test_type_id", nullable = false, foreignKey = @ForeignKey(name = "fk_lab_type"))
    private LabTestType testType;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "medical_record_id", foreignKey = @ForeignKey(name = "fk_lab_record"))
    private MedicalRecord medicalRecord;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private Priority priority = Priority.ROUTINE;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private LabTestStatus status = LabTestStatus.REQUESTED;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(name = "clinical_notes", columnDefinition = "TEXT")
    private String clinicalNotes;

    @Column(name = "sample_id", length = 30)
    private String sampleId;

    @Column(name = "sample_collected_at")
    private Instant sampleCollectedAt;

    @Column(name = "sample_collected_by", length = 50)
    private String sampleCollectedBy;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(name = "result_value", columnDefinition = "TEXT")
    private String resultValue;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(name = "result_notes", columnDefinition = "TEXT")
    private String resultNotes;

    @Column(nullable = false)
    private boolean abnormal;

    @Column(name = "completed_at")
    private Instant completedAt;

    @Column(name = "performed_by", length = 50)
    private String performedBy;

    @Column(nullable = false, precision = 12, scale = 2)
    private BigDecimal price;

    @Column(nullable = false)
    private boolean billed;

    /** Paid by the patient online (PayHere); unlocks the report in the patient portal. */
    @Column(name = "paid_online", nullable = false, columnDefinition = "bit(1) not null default 0")
    private boolean paidOnline;

    /** When the ordering doctor reviewed the completed result, and their interpretation for the patient's record. */
    @Column(name = "reviewed_at")
    private Instant reviewedAt;

    @Column(name = "reviewed_by", length = 120)
    private String reviewedBy;

    @Column(name = "doctor_comment", length = 2000)
    private String doctorComment;
}
