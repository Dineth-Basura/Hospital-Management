package com.hms.pharmacy;

import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface DispensationRepository extends JpaRepository<Dispensation, Long> {

    @EntityGraph(attributePaths = {"medicine", "prescription"})
    List<Dispensation> findByPatientIdAndBilledFalse(Long patientId);

    @Query("""
            select d.medicine.name, sum(d.quantity), sum(d.amount) from Dispensation d
            where d.createdAt >= :from and d.createdAt < :to group by d.medicine.id, d.medicine.name order by sum(d.amount) desc
            """)
    List<Object[]> topMedicines(@Param("from") Instant from, @Param("to") Instant to);

    @Query("select coalesce(sum(d.amount), 0) from Dispensation d where d.createdAt >= :from and d.createdAt < :to")
    java.math.BigDecimal totalAmount(@Param("from") Instant from, @Param("to") Instant to);

    /** Everything dispensed in a period with its patient, prescriber and consultation (diagnosis is encrypted). */
    @EntityGraph(attributePaths = {"patient", "medicine", "prescription", "prescription.doctor",
            "prescription.doctor.department", "prescription.medicalRecord"})
    @Query("""
            select d from Dispensation d left join d.prescription.doctor.department dep
            where d.createdAt >= :from and d.createdAt < :to
            and (:medicine is null or lower(d.medicine.name) like lower(concat('%', :medicine, '%'))
                 or lower(d.medicine.genericName) like lower(concat('%', :medicine, '%')))
            and (:doctorId is null or d.prescription.doctor.id = :doctorId)
            and (:departmentId is null or dep.id = :departmentId)
            order by d.createdAt desc
            """)
    List<Dispensation> findForReport(@Param("from") Instant from, @Param("to") Instant to,
                                     @Param("medicine") String medicine, @Param("doctorId") Long doctorId,
                                     @Param("departmentId") Long departmentId);

    /** Patients with dispensed medicines that have not been invoiced yet. */
    @Query("select distinct d.patient.id from Dispensation d where d.billed = false")
    List<Long> findUnbilledPatientIds();
}
