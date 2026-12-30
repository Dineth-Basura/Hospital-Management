package com.hms.billing;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;

public interface PaymentRepository extends JpaRepository<Payment, Long> {

    @Query("select coalesce(sum(p.amount), 0) from Payment p where p.paidAt >= :from and p.paidAt < :to")
    BigDecimal totalReceived(@Param("from") Instant from, @Param("to") Instant to);

    @Query("select p.method, sum(p.amount) from Payment p where p.paidAt >= :from and p.paidAt < :to group by p.method")
    List<Object[]> byMethod(@Param("from") Instant from, @Param("to") Instant to);

    @Query("select p from Payment p where p.paidAt >= :from and p.paidAt < :to")
    List<Payment> findBetween(@Param("from") Instant from, @Param("to") Instant to);
}
