package com.hms.emr;

import com.hms.common.entity.BaseEntity;
import com.hms.doctor.Doctor;
import com.hms.patient.Patient;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.util.ArrayList;
import java.util.List;

@Getter
@Setter
@Entity
@Table(name = "prescriptions", indexes = {
        @Index(name = "idx_rx_patient", columnList = "patient_id"),
        @Index(name = "idx_rx_status", columnList = "status")})
public class Prescription extends BaseEntity {

    @Column(name = "prescription_no", nullable = false, unique = true, length = 20)
    private String prescriptionNo;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "medical_record_id", nullable = false, foreignKey = @ForeignKey(name = "fk_rx_record"))
    private MedicalRecord medicalRecord;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "patient_id", nullable = false, foreignKey = @ForeignKey(name = "fk_rx_patient"))
    private Patient patient;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "doctor_id", nullable = false, foreignKey = @ForeignKey(name = "fk_rx_doctor"))
    private Doctor doctor;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 25)
    private PrescriptionStatus status = PrescriptionStatus.PENDING;

    @Column(length = 500)
    private String notes;

    @OneToMany(mappedBy = "prescription", cascade = CascadeType.ALL, orphanRemoval = true)
    @OrderBy("id")
    private List<PrescriptionItem> items = new ArrayList<>();

    public void addItem(PrescriptionItem item) {
        item.setPrescription(this);
        items.add(item);
    }
}
