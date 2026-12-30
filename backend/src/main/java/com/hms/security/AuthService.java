package com.hms.security;

import com.hms.audit.AuditService;
import com.hms.config.HmsProperties;
import com.hms.doctor.DoctorRepository;
import com.hms.security.AuthDtos.*;
import com.hms.patient.PatientRepository;
import com.hms.user.AccountStatus;
import com.hms.user.RoleName;
import com.hms.user.User;
import com.hms.user.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.DisabledException;
import org.springframework.security.authentication.LockedException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;

@Service
@RequiredArgsConstructor
public class AuthService {

    private static final String INVALID = "Invalid username or password";

    private final UserRepository users;
    private final RefreshTokenRepository refreshTokens;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final HmsProperties properties;
    private final AuditService audit;
    private final DoctorRepository doctors;
    private final PatientRepository patients;
    private final SecureRandom random = new SecureRandom();
    /** Hash checked for unknown usernames so response time does not reveal which usernames exist. */
    private volatile String dummyHash;

    @Transactional(noRollbackFor = {BadCredentialsException.class, LockedException.class, DisabledException.class})
    public AuthResponse login(LoginRequest req, String ip) {
        Instant now = Instant.now();
        User user = users.findByUsernameIgnoreCase(req.username().trim()).orElse(null);
        if (user == null || !user.hasPassword()) {
            passwordEncoder.matches(req.password(), dummyHash());
            audit.record(req.username(), "LOGIN_FAILED", "User", user == null ? null : user.getId(),
                    user == null ? "Unknown username" : "Account uses Google sign-in", ip);
            throw new BadCredentialsException(INVALID);
        }
        requireUnlocked(user, now, ip);
        if (!passwordEncoder.matches(req.password(), user.getPasswordHash())) {
            int attempts = user.getFailedAttempts() + 1;
            user.setFailedAttempts(attempts);
            if (attempts >= properties.security().maxFailedAttempts()) {
                user.setLockedUntil(now.plus(Duration.ofMinutes(properties.security().lockoutMinutes())));
                user.setFailedAttempts(0);
                audit.record(user.getUsername(), "ACCOUNT_LOCKED", "User", user.getId(), "Too many failed logins", ip);
            } else {
                audit.record(user.getUsername(), "LOGIN_FAILED", "User", user.getId(), "Wrong password", ip);
            }
            throw new BadCredentialsException(INVALID);
        }
        requireActive(user, ip);
        return startSession(user, now, null, ip);
    }

    /** Signs in a user whose Google account has already been verified and matched. */
    @Transactional(noRollbackFor = {LockedException.class, DisabledException.class})
    public AuthResponse loginWithGoogle(User user, String ip) {
        Instant now = Instant.now();
        requireUnlocked(user, now, ip);
        requireActive(user, ip);
        return startSession(user, now, "Google sign-in", ip);
    }

    private void requireUnlocked(User user, Instant now, String ip) {
        if (user.isLocked(now)) {
            audit.record(user.getUsername(), "LOGIN_BLOCKED", "User", user.getId(), "Account locked", ip);
            throw new LockedException("Account is temporarily locked after repeated failed logins. Try again later.");
        }
    }

    private void requireActive(User user, String ip) {
        if (user.getAccountStatus() == AccountStatus.PENDING_APPROVAL) {
            audit.record(user.getUsername(), "LOGIN_BLOCKED", "User", user.getId(), "Awaiting approval", ip);
            throw new DisabledException("Your account is awaiting administrator approval");
        }
        if (user.getAccountStatus() == AccountStatus.REJECTED) {
            audit.record(user.getUsername(), "LOGIN_BLOCKED", "User", user.getId(), "Registration rejected", ip);
            throw new DisabledException("Your registration was not approved. Contact the administrator.");
        }
        if (!user.isEnabled()) {
            audit.record(user.getUsername(), "LOGIN_BLOCKED", "User", user.getId(), "Account disabled", ip);
            throw new DisabledException("Account is disabled. Contact the administrator.");
        }
    }

    private AuthResponse startSession(User user, Instant now, String detail, String ip) {
        user.setFailedAttempts(0);
        user.setLockedUntil(null);
        user.setLastLoginAt(now);
        audit.record(user.getUsername(), "LOGIN", "User", user.getId(), detail, ip);
        return issueTokens(user, ip);
    }

    @Transactional(noRollbackFor = BadCredentialsException.class)
    public AuthResponse refresh(String rawToken, String ip) {
        RefreshToken token = refreshTokens.findByTokenHash(hash(rawToken))
                .orElseThrow(() -> new BadCredentialsException("Session expired. Please sign in again."));
        Instant now = Instant.now();
        Duration idle = Duration.ofMinutes(properties.security().sessionIdleMinutes());
        if (token.isRevoked() || token.getExpiresAt().isBefore(now) || token.getLastUsedAt().plus(idle).isBefore(now)) {
            token.setRevoked(true);
            throw new BadCredentialsException("Session expired. Please sign in again.");
        }
        User user = token.getUser();
        if (!user.isEnabled() || user.isLocked(now)) {
            token.setRevoked(true);
            throw new BadCredentialsException("Session expired. Please sign in again.");
        }
        token.setRevoked(true); // rotate
        return issueTokens(user, ip, token.getExpiresAt());
    }

    @Transactional
    public void logout(String rawToken, String ip) {
        refreshTokens.findByTokenHash(hash(rawToken)).ifPresent(t -> {
            t.setRevoked(true);
            audit.record(t.getUser().getUsername(), "LOGOUT", "User", t.getUser().getId(), null, ip);
        });
    }

    @Transactional
    public void changePassword(Long userId, String current, String next, String ip) {
        User user = users.findById(userId).orElseThrow(() -> new BadCredentialsException(INVALID));
        if (!passwordEncoder.matches(current, user.getPasswordHash())) {
            throw new BadCredentialsException("Current password is incorrect");
        }
        if (passwordEncoder.matches(next, user.getPasswordHash())) {
            throw new IllegalArgumentException("New password must be different from the current password");
        }
        user.setPasswordHash(passwordEncoder.encode(next));
        user.setPasswordChangedAt(Instant.now());
        user.setMustChangePassword(false);
        audit.record(user.getUsername(), "PASSWORD_CHANGED", "User", user.getId(), null, ip);
    }

    @Transactional(readOnly = true)
    public AuthUser me(Long userId) {
        User user = users.findById(userId).orElseThrow(() -> new BadCredentialsException(INVALID));
        return toAuthUser(user);
    }

    @Scheduled(cron = "0 15 3 * * *")
    @Transactional
    public void purgeExpiredTokens() {
        refreshTokens.purge(Instant.now());
    }

    private AuthResponse issueTokens(User user, String ip) {
        return issueTokens(user, ip, Instant.now().plus(Duration.ofHours(properties.security().refreshTokenHours())));
    }

    private AuthResponse issueTokens(User user, String ip, Instant absoluteExpiry) {
        byte[] bytes = new byte[48];
        random.nextBytes(bytes);
        String raw = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        Instant now = Instant.now();
        RefreshToken token = new RefreshToken();
        token.setTokenHash(hash(raw));
        token.setUser(user);
        token.setCreatedAt(now);
        token.setLastUsedAt(now);
        token.setExpiresAt(absoluteExpiry);
        token.setIpAddress(ip);
        refreshTokens.save(token);
        return new AuthResponse(jwtService.issueAccessToken(user), raw, "Bearer", jwtService.accessTtlSeconds(),
                properties.security().sessionIdleMinutes() * 60, toAuthUser(user));
    }

    private AuthUser toAuthUser(User user) {
        Long doctorId = doctors.findByUserId(user.getId()).map(d -> d.getId()).orElse(null);
        Long patientId = user.getRole().getName() == RoleName.PATIENT
                ? patients.findByUserId(user.getId()).map(p -> p.getId()).orElse(null) : null;
        return new AuthUser(user.getId(), user.getUsername(), user.getFullName(), user.getEmail(),
                user.getRole().getName(), user.isMustChangePassword(), doctorId, patientId,
                user.hasPassword());
    }

    private String dummyHash() {
        if (dummyHash == null) {
            dummyHash = passwordEncoder.encode("timing-equaliser-" + random.nextInt());
        }
        return dummyHash;
    }

    static String hash(String raw) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(raw.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
