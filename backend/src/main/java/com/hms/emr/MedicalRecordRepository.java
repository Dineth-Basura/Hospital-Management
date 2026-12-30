package com.hms.emr;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface MedicalRecordRepository extends JpaRepository<MedicalRecord, Long> {

    @EntityGraph(attributePaths = {"doctor", "patient"})
    List<MedicalRecord> findByPatientIdOrderByVisitDateDescIdDesc(Long patientId);

    @EntityGraph(attributePaths = {"doctor", "patient"})
    @Query("""
            select r from MedicalRecord r where (:patientId is null or r.patient.id = :patientId)
            and (:doctorId is null or r.doctor.id = :doctorId)
            """)
    Page<MedicalRecord> search(@Param("patientId") Long patientId, @Param("doctorId") Long doctorId, Pageable pageable);

    boolean existsByAppointmentId(Long appointmentId);

    boolean existsByDoctorIdAndPatientId(Long doctorId, Long patientId);
}
