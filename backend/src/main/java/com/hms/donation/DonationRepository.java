package com.hms.donation;

import com.hms.payment.OnlinePayment;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface DonationRepository extends JpaRepository<Donation, Long> {

    @EntityGraph(attributePaths = "payment")
    Optional<Donation> findByToken(String token);

    Optional<Donation> findByPaymentId(Long paymentId);

    @EntityGraph(attributePaths = "payment")
    @Query("""
            select d from Donation d where d.createdAt >= :from and d.createdAt < :to
            and (:purpose is null or d.purpose = :purpose)
            and (:status is null or d.payment.status = :status)
            and (:method is null or d.payment.method = :method)
            order by d.createdAt desc
            """)
    List<Donation> search(@Param("from") Instant from, @Param("to") Instant to, @Param("purpose") String purpose,
                          @Param("status") OnlinePayment.Status status, @Param("method") OnlinePayment.Method method);

    @Query("""
            select coalesce(sum(d.payment.amount), 0) from Donation d
            where d.payment.status = com.hms.payment.OnlinePayment.Status.SUCCESS
            and d.payment.paidAt >= :from and d.payment.paidAt < :to
            """)
    BigDecimal received(@Param("from") Instant from, @Param("to") Instant to);

    @Query("""
            select d.purpose, count(d), sum(d.payment.amount) from Donation d
            where d.payment.status = com.hms.payment.OnlinePayment.Status.SUCCESS
            and d.payment.paidAt >= :from and d.payment.paidAt < :to group by d.purpose order by sum(d.payment.amount) desc
            """)
    List<Object[]> receivedByPurpose(@Param("from") Instant from, @Param("to") Instant to);
}
