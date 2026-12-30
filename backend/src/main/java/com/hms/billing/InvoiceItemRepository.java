package com.hms.billing;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface InvoiceItemRepository extends JpaRepository<InvoiceItem, Long> {

    /** Of the given charges, those on a fully paid invoice (paid at the counter or online). */
    @Query("""
            select i.sourceId from InvoiceItem i where i.sourceType = :type and i.sourceId in :ids
            and i.invoice.status = com.hms.billing.InvoiceStatus.PAID
            """)
    java.util.List<Long> findPaidSourceIds(@org.springframework.data.repository.query.Param("type") String type,
                                           @org.springframework.data.repository.query.Param("ids") java.util.Collection<Long> ids);

    @Query("""
            select it.category, sum(it.amount) from InvoiceItem it
            where it.invoice.status <> com.hms.billing.InvoiceStatus.CANCELLED
            and it.invoice.createdAt >= :from and it.invoice.createdAt < :to group by it.category
            """)
    List<Object[]> totalsByCategory(@Param("from") Instant from, @Param("to") Instant to);
}
