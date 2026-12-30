package com.hms.patient;

import com.hms.common.entity.BaseEntity;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

@Getter
@Setter
@Entity
@Table(name = "patient_documents", indexes = @Index(name = "idx_documents_patient", columnList = "patient_id"))
public class PatientDocument extends BaseEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "patient_id", nullable = false, foreignKey = @ForeignKey(name = "fk_documents_patient"))
    private Patient patient;

    @Column(name = "original_name", nullable = false, length = 255)
    private String originalName;

    @Column(name = "stored_name", nullable = false, unique = true, length = 64)
    private String storedName;

    @Column(name = "content_type", nullable = false, length = 100)
    private String contentType;

    @Column(name = "size_bytes", nullable = false)
    private long sizeBytes;

    @Column(length = 40)
    private String category;

    @Column(length = 255)
    private String description;

    /** True when the patient uploaded it from the portal; only those can be deleted by the patient. */
    @Column(name = "uploaded_by_patient", nullable = false, columnDefinition = "bit(1) not null default 0")
    private boolean uploadedByPatient;

    /** When a doctor first opened a document the patient uploaded; until then it counts as new. */
    @Column(name = "seen_at")
    private java.time.Instant seenAt;
}
