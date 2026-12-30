package com.hms.payment;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface OnlinePaymentRepository extends JpaRepository<OnlinePayment, Long> {

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from OnlinePayment p where p.orderId = :orderId")
    Optional<OnlinePayment> findByOrderIdForUpdate(@Param("orderId") String orderId);

    Optional<OnlinePayment> findByOrderId(String orderId);

    Optional<OnlinePayment> findByCheckoutToken(String token);

    List<OnlinePayment> findByPatientIdOrderByCreatedAtDesc(Long patientId);

    List<OnlinePayment> findByStatusAndExpiresAtBefore(OnlinePayment.Status status, Instant before);

    List<OnlinePayment> findByAppointmentIdAndStatus(Long appointmentId, OnlinePayment.Status status);

    List<OnlinePayment> findByPatientIdAndPurposeAndStatus(Long patientId, OnlinePayment.Purpose purpose,
                                                           OnlinePayment.Status status);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from OnlinePayment p where p.id = :id")
    Optional<OnlinePayment> findByIdForUpdate(@Param("id") Long id);

    List<OnlinePayment> findByAppointmentId(Long appointmentId);

    List<OnlinePayment> findByInvoiceIdAndPurposeAndStatus(Long invoiceId, OnlinePayment.Purpose purpose,
                                                           OnlinePayment.Status status);

    List<OnlinePayment> findByStatusOrderByCreatedAtAsc(OnlinePayment.Status status);

    long countByStatus(OnlinePayment.Status status);

    long countByPatientIdAndPurposeAndMethodAndStatus(Long patientId, OnlinePayment.Purpose purpose,
                                                      OnlinePayment.Method method, OnlinePayment.Status status);

    /** PayHere payments that were started but never confirmed. */
    @Query("""
            select p from OnlinePayment p where p.method = com.hms.payment.OnlinePayment.Method.PAYHERE
            and p.status in (com.hms.payment.OnlinePayment.Status.PENDING, com.hms.payment.OnlinePayment.Status.EXPIRED,
                             com.hms.payment.OnlinePayment.Status.CANCELED)
            and p.createdAt >= :since order by p.createdAt desc
            """)
    List<OnlinePayment> findUnconfirmed(@Param("since") Instant since);

    @Query("""
            select p.purpose, p.method, sum(p.amount) from OnlinePayment p
            where p.status in (com.hms.payment.OnlinePayment.Status.SUCCESS, com.hms.payment.OnlinePayment.Status.REFUND_DUE)
            and p.paidAt >= :from and p.paidAt < :to group by p.purpose, p.method
            """)
    List<Object[]> receivedByPurpose(@Param("from") Instant from, @Param("to") Instant to);
}
