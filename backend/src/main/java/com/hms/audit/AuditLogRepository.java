package com.hms.audit;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;

public interface AuditLogRepository extends JpaRepository<AuditLog, Long> {
    @Query("""
            select a from AuditLog a where (:q is null or lower(a.username) like lower(concat('%', :q, '%'))
                or lower(a.action) like lower(concat('%', :q, '%')) or lower(a.details) like lower(concat('%', :q, '%')))
            and (:from is null or a.occurredAt >= :from) and (:to is null or a.occurredAt < :to)
            """)
    Page<AuditLog> search(@Param("q") String q, @Param("from") Instant from, @Param("to") Instant to, Pageable pageable);
}
