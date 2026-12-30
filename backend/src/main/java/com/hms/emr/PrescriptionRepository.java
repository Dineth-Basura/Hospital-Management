package com.hms.emr;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface PrescriptionRepository extends JpaRepository<Prescription, Long> {

    @EntityGraph(attributePaths = {"patient", "doctor"})
    @Query("""
            select p from Prescription p where (:status is null or p.status = :status)
            and (:patientId is null or p.patient.id = :patientId)
            and (:q is null or lower(concat(p.patient.firstName, ' ', p.patient.lastName)) like lower(concat('%', :q, '%'))
                 or lower(p.patient.patientNo) like lower(concat('%', :q, '%'))
                 or lower(p.prescriptionNo) like lower(concat('%', :q, '%')))
            """)
    Page<Prescription> search(@Param("q") String q, @Param("status") PrescriptionStatus status,
                              @Param("patientId") Long patientId, Pageable pageable);

    List<Prescription> findByMedicalRecordId(Long recordId);

    long countByStatus(PrescriptionStatus status);
}
