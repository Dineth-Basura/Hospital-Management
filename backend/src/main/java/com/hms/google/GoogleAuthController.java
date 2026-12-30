package com.hms.google;

import com.hms.common.RateLimiter;
import com.hms.google.GoogleDtos.*;
import com.hms.security.AuthDtos.AuthResponse;
import com.hms.security.ClientIp;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.time.Duration;

@RestController
@RequestMapping("/api/auth/google")
@RequiredArgsConstructor
public class GoogleAuthController {

    private final GoogleSignInService service;
    private final RateLimiter limiter = new RateLimiter(60, Duration.ofMinutes(15));

    @PostMapping
    public GoogleSignInResponse signIn(@Valid @RequestBody GoogleSignInRequest req, HttpServletRequest http) {
        return service.signIn(req.credential(), limit(http));
    }

    @PostMapping("/link")
    public AuthResponse link(@Valid @RequestBody GoogleLinkRequest req, HttpServletRequest http) {
        return service.link(req, limit(http));
    }

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public AuthResponse register(@Valid @RequestBody GoogleRegisterRequest req, HttpServletRequest http) {
        return service.register(req, limit(http));
    }

    private String limit(HttpServletRequest http) {
        String ip = ClientIp.of(http);
        if (!limiter.tryAcquire(ip)) {
            throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS,
                    "Too many sign-in attempts. Please try again later.");
        }
        return ip;
    }
}
