package com.hms.google;

import com.hms.audit.AuditService;
import com.hms.common.exception.BusinessException;
import com.hms.google.GoogleDtos.*;
import com.hms.google.GoogleTokenVerifier.GoogleIdentity;
import com.hms.registration.RegistrationService;
import com.hms.security.AuthDtos.AuthResponse;
import com.hms.security.AuthDtos.LoginRequest;
import com.hms.security.AuthService;
import com.hms.user.RoleName;
import com.hms.user.User;
import com.hms.user.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.DisabledException;
import org.springframework.security.authentication.LockedException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * "Sign in with Google" for patients. Staff keep using their username and password.
 * <p>
 * An existing account is never connected on a matching email address alone: this app does not verify the address typed
 * at sign-up, so the account could belong to someone else. Its password is asked once instead.
 */
@Service
@RequiredArgsConstructor
public class GoogleSignInService {

    private final GoogleTokenVerifier verifier;
    private final UserRepository users;
    private final AuthService authService;
    private final RegistrationService registration;
    private final AuditService audit;

    @Transactional(noRollbackFor = {BadCredentialsException.class, LockedException.class, DisabledException.class})
    public GoogleSignInResponse signIn(String credential, String ip) {
        GoogleIdentity google = verifier.verify(credential);
        User connected = users.findByGoogleSubject(google.subject()).orElse(null);
        if (connected != null) {
            requirePatient(connected);
            return new GoogleSignInResponse(GoogleStatus.SIGNED_IN,
                    authService.loginWithGoogle(connected, ip), null, null, null);
        }
        User sameEmail = users.findByEmailIgnoreCase(google.email()).orElse(null);
        if (sameEmail != null) {
            requireLinkable(sameEmail);
            return new GoogleSignInResponse(GoogleStatus.LINK_REQUIRED, null, google.email(), null, null);
        }
        return new GoogleSignInResponse(GoogleStatus.REGISTRATION_REQUIRED, null, google.email(), google.firstName(),
                google.lastName());
    }

    /** A wrong password counts towards the account lockout exactly like a normal sign-in. */
    @Transactional(noRollbackFor = {BadCredentialsException.class, LockedException.class, DisabledException.class})
    public AuthResponse link(GoogleLinkRequest req, String ip) {
        GoogleIdentity google = verifier.verify(req.credential());
        if (users.findByGoogleSubject(google.subject()).isPresent()) {
            throw new BusinessException("This Google account is already connected. Please sign in with Google again.");
        }
        User user = users.findByEmailIgnoreCase(google.email())
                .orElseThrow(() -> new BusinessException("No account uses this email address any more. Please sign in with Google again."));
        requireLinkable(user);
        AuthResponse session = authService.login(new LoginRequest(user.getUsername(), req.password()), ip);
        user.setGoogleSubject(google.subject());
        audit.record(user.getUsername(), "GOOGLE_LINKED", "User", user.getId(), "Google sign-in connected", ip);
        return session;
    }

    @Transactional(noRollbackFor = {BadCredentialsException.class, LockedException.class, DisabledException.class})
    public AuthResponse register(GoogleRegisterRequest req, String ip) {
        GoogleIdentity google = verifier.verify(req.credential());
        if (users.findByGoogleSubject(google.subject()).isPresent()) {
            throw new BusinessException("This Google account already has a patient account. Please sign in with Google again.");
        }
        return authService.loginWithGoogle(registration.registerGooglePatient(req, google, ip), ip);
    }

    private static void requirePatient(User user) {
        if (user.getRole().getName() != RoleName.PATIENT) {
            throw new BusinessException("Google sign-in is for patients. Staff sign in with their username and password.");
        }
    }

    private static void requireLinkable(User user) {
        requirePatient(user);
        if (!user.hasPassword()) {
            throw new BusinessException("The account with this email address uses a different Google account. "
                    + "Please contact reception.");
        }
    }
}
