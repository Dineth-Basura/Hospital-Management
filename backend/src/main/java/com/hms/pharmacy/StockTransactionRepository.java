package com.hms.pharmacy;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface StockTransactionRepository extends JpaRepository<StockTransaction, Long> {

    @EntityGraph(attributePaths = {"medicine", "batch"})
    @Query("select t from StockTransaction t where (:medicineId is null or t.medicine.id = :medicineId)")
    Page<StockTransaction> search(@Param("medicineId") Long medicineId, Pageable pageable);

    @Query("select t.type, sum(t.quantity) from StockTransaction t where t.createdAt >= :from and t.createdAt < :to group by t.type")
    List<Object[]> totalsByType(@Param("from") Instant from, @Param("to") Instant to);
}
