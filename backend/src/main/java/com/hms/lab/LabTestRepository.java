package com.hms.lab;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Collection;
import java.util.List;

public interface LabTestRepository extends JpaRepository<LabTest, Long> {

    @EntityGraph(attributePaths = {"patient", "doctor", "testType"})
    @Query("""
            select t from LabTest t where (:status is null or t.status = :status)
            and (:patientId is null or t.patient.id = :patientId)
            and (:doctorId is null or t.doctor.id = :doctorId)
            and (:unreviewed = false or (t.status = com.hms.lab.LabTestStatus.COMPLETED and t.reviewedAt is null))
            and (:q is null or lower(concat(t.patient.firstName, ' ', t.patient.lastName)) like lower(concat('%', :q, '%'))
                 or lower(t.patient.patientNo) like lower(concat('%', :q, '%'))
                 or lower(t.requestNo) like lower(concat('%', :q, '%'))
                 or lower(t.testType.name) like lower(concat('%', :q, '%')))
            """)
    Page<LabTest> search(@Param("q") String q, @Param("status") LabTestStatus status,
                         @Param("patientId") Long patientId, @Param("doctorId") Long doctorId,
                         @Param("unreviewed") boolean unreviewed, Pageable pageable);

    @EntityGraph(attributePaths = {"doctor", "testType"})
    List<LabTest> findByPatientIdOrderByCreatedAtDesc(Long patientId);

    @EntityGraph(attributePaths = {"testType"})
    List<LabTest> findByPatientIdAndStatusAndBilledFalse(Long patientId, LabTestStatus status);

    long countByStatusIn(Collection<LabTestStatus> statuses);

    boolean existsByDoctorIdAndPatientId(Long doctorId, Long patientId);

    long countByDoctorIdAndStatusIn(Long doctorId, Collection<LabTestStatus> statuses);

    long countByPriorityAndStatusIn(LabTest.Priority priority, Collection<LabTestStatus> statuses);

    long countByDoctorIdAndStatusAndCompletedAtGreaterThanEqual(Long doctorId, LabTestStatus status, Instant since);

    @Query("select t.status, count(t) from LabTest t where t.createdAt >= :from and t.createdAt < :to group by t.status")
    List<Object[]> countByStatus(@Param("from") Instant from, @Param("to") Instant to);

    @Query("""
            select t.testType.name, count(t), sum(case when t.abnormal = true then 1 else 0 end) from LabTest t
            where t.createdAt >= :from and t.createdAt < :to group by t.testType.id, t.testType.name order by count(t) desc
            """)
    List<Object[]> countByType(@Param("from") Instant from, @Param("to") Instant to);

    /** Patients with a completed lab test that has not been invoiced yet. */
    @Query("select distinct t.patient.id from LabTest t where t.status = com.hms.lab.LabTestStatus.COMPLETED and t.billed = false")
    List<Long> findUnbilledPatientIds();

    /** Completed results the ordering doctor has not reviewed yet. */
    long countByDoctorIdAndStatusAndReviewedAtIsNull(Long doctorId, LabTestStatus status);
}
