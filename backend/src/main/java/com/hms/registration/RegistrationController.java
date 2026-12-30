package com.hms.registration;

import com.hms.common.dto.PageResponse;
import com.hms.google.GoogleProperties;
import com.hms.registration.RegistrationDtos.*;
import com.hms.security.ClientIp;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.util.Map;

@RestController
@RequiredArgsConstructor
public class RegistrationController {

    private final RegistrationService service;
    private final RegistrationRateLimiter rateLimiter;
    private final jakarta.validation.Validator validator;
    private final GoogleProperties google;

    /** Public staff self-registration; off by default (staff accounts are created by an administrator). */
    @Value("${hms.registration.staff-signup-enabled:false}")
    private boolean staffSignupEnabled;

    /** Public, non-sensitive settings the app needs before sign-in. */
    @GetMapping("/api/public/config")
    public Map<String, Object> publicConfig() {
        return Map.of("staffSignupEnabled", staffSignupEnabled, "googleClientId", google.clientId());
    }

    @PostMapping("/api/auth/register")
    @ResponseStatus(HttpStatus.CREATED)
    public RegisterResponse registerStaff(@RequestBody StaffRegisterRequest req, HttpServletRequest http) {
        if (!staffSignupEnabled) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,
                    "Staff self-registration is disabled. Ask the hospital administrator to create your account.");
        }
        var violations = validator.validate(req);
        if (!violations.isEmpty()) {
            throw new jakarta.validation.ConstraintViolationException(violations);
        }
        String ip = limit(http);
        return service.registerStaff(req, ip);
    }

    @PostMapping("/api/auth/register-patient")
    @ResponseStatus(HttpStatus.CREATED)
    public RegisterResponse registerPatient(@Valid @RequestBody PatientRegisterRequest req, HttpServletRequest http) {
        String ip = limit(http);
        return service.registerPatient(req, ip);
    }

    @GetMapping("/api/users/pending")
    @PreAuthorize("hasRole('ADMIN')")
    public PageResponse<PendingUserResponse> pending(@RequestParam(defaultValue = "0") int page,
                                                     @RequestParam(defaultValue = "20") int size) {
        return service.pending(page, size);
    }

    @GetMapping("/api/users/pending/count")
    @PreAuthorize("hasRole('ADMIN')")
    public Map<String, Long> pendingCount() {
        return Map.of("count", service.pendingCount());
    }

    @PostMapping("/api/users/{id}/approve")
    @PreAuthorize("hasRole('ADMIN')")
    public PendingUserResponse approve(@PathVariable Long id, @Valid @RequestBody ApproveRequest req,
                                       Authentication auth, HttpServletRequest http) {
        return service.approve(id, req, auth.getName(), ClientIp.of(http));
    }

    @PostMapping("/api/users/{id}/reject")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @PreAuthorize("hasRole('ADMIN')")
    public void reject(@PathVariable Long id, @Valid @RequestBody RejectRequest req,
                       Authentication auth, HttpServletRequest http) {
        service.reject(id, req.reason(), auth.getName(), ClientIp.of(http));
    }

    private String limit(HttpServletRequest http) {
        String ip = ClientIp.of(http);
        if (!rateLimiter.tryAcquire(ip)) {
            throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS,
                    "Too many registration attempts. Please try again later.");
        }
        return ip;
    }
}
