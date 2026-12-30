package com.hms.pharmacy;

import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDate;
import java.util.List;

public interface MedicineBatchRepository extends JpaRepository<MedicineBatch, Long> {

    List<MedicineBatch> findByMedicineIdOrderByExpiryDateAsc(Long medicineId);

    boolean existsByMedicineIdAndBatchNoIgnoreCase(Long medicineId, String batchNo);

    /** First-expiry-first-out candidates for dispensing. */
    @Query("select b from MedicineBatch b where b.medicine.id = :medicineId and b.quantity > 0 and b.expiryDate > :today order by b.expiryDate asc")
    List<MedicineBatch> findDispensable(@Param("medicineId") Long medicineId, @Param("today") LocalDate today);

    @EntityGraph(attributePaths = "medicine")
    @Query("select b from MedicineBatch b where b.quantity > 0 and b.expiryDate <= :until order by b.expiryDate asc")
    List<MedicineBatch> findExpiringBy(@Param("until") LocalDate until);

    @Query("select count(b) from MedicineBatch b where b.quantity > 0 and b.expiryDate <= :until")
    long countExpiringBy(@Param("until") LocalDate until);
}
