package com.hms.billing;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;

public interface InvoiceRepository extends JpaRepository<Invoice, Long> {

    @EntityGraph(attributePaths = {"patient"})
    @Query("""
            select i from Invoice i where (:status is null or i.status = :status)
            and (:patientId is null or i.patient.id = :patientId)
            and (:from is null or i.createdAt >= :from) and (:to is null or i.createdAt < :to)
            and (:q is null or lower(concat(i.patient.firstName, ' ', i.patient.lastName)) like lower(concat('%', :q, '%'))
                 or lower(i.patient.patientNo) like lower(concat('%', :q, '%'))
                 or lower(i.invoiceNo) like lower(concat('%', :q, '%')))
            """)
    Page<Invoice> search(@Param("q") String q, @Param("status") InvoiceStatus status, @Param("patientId") Long patientId,
                         @Param("from") Instant from, @Param("to") Instant to, Pageable pageable);

    @Query("select coalesce(sum(i.total), 0) from Invoice i where i.status <> com.hms.billing.InvoiceStatus.CANCELLED and i.createdAt >= :from and i.createdAt < :to")
    BigDecimal totalBilled(@Param("from") Instant from, @Param("to") Instant to);

    @Query("select coalesce(sum(i.total - i.paidAmount), 0) from Invoice i where i.status in (com.hms.billing.InvoiceStatus.UNPAID, com.hms.billing.InvoiceStatus.PARTIALLY_PAID)")
    BigDecimal totalOutstanding();

    long countByStatusIn(List<InvoiceStatus> statuses);
}
