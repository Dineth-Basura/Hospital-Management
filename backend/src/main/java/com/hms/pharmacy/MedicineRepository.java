package com.hms.pharmacy;

import jakarta.persistence.LockModeType;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface MedicineRepository extends JpaRepository<Medicine, Long> {

    boolean existsByCodeIgnoreCase(String code);

    @Query("""
            select m from Medicine m where (:q is null or lower(m.name) like lower(concat('%', :q, '%'))
                or lower(m.genericName) like lower(concat('%', :q, '%')) or lower(m.code) like lower(concat('%', :q, '%')))
            and (:lowStock = false or m.stockQuantity <= m.reorderLevel)
            and (:activeOnly = false or m.active = true)
            """)
    Page<Medicine> search(@Param("q") String q, @Param("lowStock") boolean lowStock,
                          @Param("activeOnly") boolean activeOnly, Pageable pageable);

    @Query("select m from Medicine m where m.active = true and m.stockQuantity <= m.reorderLevel order by m.stockQuantity")
    List<Medicine> findLowStock();

    @Query("select count(m) from Medicine m where m.active = true and m.stockQuantity <= m.reorderLevel")
    long countLowStock();

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select m from Medicine m where m.id = :id")
    Optional<Medicine> findByIdForUpdate(@Param("id") Long id);

    @Query("select coalesce(sum(m.stockQuantity * m.unitPrice), 0) from Medicine m where m.active = true")
    java.math.BigDecimal stockValue();
}
