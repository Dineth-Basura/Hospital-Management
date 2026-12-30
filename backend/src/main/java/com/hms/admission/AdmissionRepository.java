package com.hms.admission;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface AdmissionRepository extends JpaRepository<Admission, Long> {

    boolean existsByPatientIdAndStatus(Long patientId, AdmissionStatus status);

    boolean existsByWardIgnoreCaseAndBedNoIgnoreCaseAndStatus(String ward, String bedNo, AdmissionStatus status);

    @EntityGraph(attributePaths = {"patient", "doctor", "department"})
    @Query("""
            select a from Admission a where (:status is null or a.status = :status)
            and (:doctorId is null or a.doctor.id = :doctorId)
            and (:q is null or lower(concat(a.patient.firstName, ' ', a.patient.lastName)) like lower(concat('%', :q, '%'))
                 or lower(a.patient.patientNo) like lower(concat('%', :q, '%'))
                 or lower(a.admissionNo) like lower(concat('%', :q, '%')) or lower(a.ward) like lower(concat('%', :q, '%')))
            """)
    Page<Admission> search(@Param("q") String q, @Param("status") AdmissionStatus status,
                           @Param("doctorId") Long doctorId, Pageable pageable);

    @EntityGraph(attributePaths = {"doctor", "department"})
    List<Admission> findByPatientIdOrderByAdmittedAtDesc(Long patientId);

    @EntityGraph(attributePaths = {"doctor"})
    List<Admission> findByPatientIdAndStatusAndBilledFalse(Long patientId, AdmissionStatus status);

    long countByStatus(AdmissionStatus status);

    boolean existsByDoctorIdAndPatientId(Long doctorId, Long patientId);

    long countByStatusAndDoctorId(AdmissionStatus status, Long doctorId);

    /** Discharged patients whose stay has not been invoiced yet. */
    @Query("select distinct a.patient.id from Admission a where a.status = com.hms.admission.AdmissionStatus.DISCHARGED and a.billed = false")
    List<Long> findUnbilledPatientIds();
}
