package com.hms.audit;

import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

@Service
@RequiredArgsConstructor
public class AuditService {

    private final AuditLogRepository repository;

    /** Written in its own transaction so failed operations (e.g. failed logins) are still recorded. */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void record(String username, String action, String entityType, Long entityId, String details, String ip) {
        AuditLog log = new AuditLog();
        log.setOccurredAt(Instant.now());
        log.setUsername(trim(username, 50));
        log.setAction(trim(action, 40));
        log.setEntityType(trim(entityType, 60));
        log.setEntityId(entityId);
        log.setDetails(trim(details, 500));
        log.setIpAddress(trim(ip, 64));
        repository.save(log);
    }

    private static String trim(String s, int max) {
        return s == null ? null : s.length() <= max ? s : s.substring(0, max);
    }
}
