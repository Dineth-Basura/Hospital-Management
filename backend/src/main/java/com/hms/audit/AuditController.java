package com.hms.audit;

import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;

@RestController
@RequestMapping("/api/audit-logs")
@RequiredArgsConstructor
@PreAuthorize("hasRole('ADMIN')")
public class AuditController {

    private final AuditLogRepository repository;

    public record AuditLogResponse(Long id, Instant occurredAt, String username, String action, String entityType,
                                   Long entityId, String details, String ipAddress) {
    }

    @GetMapping
    @Transactional(readOnly = true)
    public PageResponse<AuditLogResponse> search(@RequestParam(required = false) String q,
                                                 @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                                 @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                                                 @RequestParam(defaultValue = "0") int page,
                                                 @RequestParam(defaultValue = "25") int size) {
        Instant f = from == null ? null : from.atStartOfDay().toInstant(ZoneOffset.UTC);
        Instant t = to == null ? null : to.plusDays(1).atStartOfDay().toInstant(ZoneOffset.UTC);
        return PageResponse.of(repository.search(StringUtils.hasText(q) ? q.trim() : null, f, t,
                        Pages.of(page, size, Sort.by(Sort.Direction.DESC, "occurredAt"))),
                a -> new AuditLogResponse(a.getId(), a.getOccurredAt(), a.getUsername(), a.getAction(),
                        a.getEntityType(), a.getEntityId(), a.getDetails(), a.getIpAddress()));
    }
}
