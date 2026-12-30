package com.hms.audit;

import com.hms.security.ClientIp;
import com.hms.security.CurrentUser;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;

import java.util.Set;

/**
 * Records every state-changing API call (who, what, when, from where, outcome).
 * Request bodies are never logged so no passwords or clinical data end up in the audit trail.
 */
@Component
@RequiredArgsConstructor
public class AuditInterceptor implements HandlerInterceptor {

    private static final Logger log = LoggerFactory.getLogger(AuditInterceptor.class);
    private static final Set<String> MUTATING = Set.of("POST", "PUT", "PATCH", "DELETE");

    private final AuditService auditService;

    @Override
    public void afterCompletion(HttpServletRequest request, HttpServletResponse response, Object handler,
                                Exception ex) {
        String uri = request.getRequestURI();
        if (!MUTATING.contains(request.getMethod()) || uri.startsWith("/api/auth/")) {
            return;
        }
        try {
            String[] parts = uri.replaceFirst("^/api/", "").split("/");
            String entity = parts.length > 0 ? parts[0] : uri;
            Long id = null;
            for (String p : parts) {
                if (p.matches("\\d{1,18}")) {
                    id = Long.parseLong(p);
                    break;
                }
            }
            String action = request.getMethod() + (response.getStatus() >= 400 ? "_FAILED" : "");
            auditService.record(CurrentUser.username().orElse("anonymous"), action, entity, id,
                    request.getMethod() + " " + uri + " -> " + response.getStatus(), ClientIp.of(request));
        } catch (RuntimeException e) {
            log.warn("Could not write audit log for {}", uri);
        }
    }
}
