package com.hms.google;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.jwt.BadJwtException;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtClaimValidator;
import org.springframework.security.oauth2.jwt.JwtException;
import org.springframework.security.oauth2.jwt.JwtTimestampValidator;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.server.ResponseStatusException;

import java.time.Duration;
import java.util.Collection;
import java.util.List;
import java.util.Set;

/**
 * Checks the ID token the browser received from Google: signed by Google, issued for this app, not expired and with
 * an email address Google has verified. Nothing the browser says about the person is trusted without this.
 */
@Component
public class GoogleTokenVerifier {

    /** The verified person. {@code subject} is Google's permanent account id; the email address can change. */
    public record GoogleIdentity(String subject, String email, String firstName, String lastName) {
    }

    private static final Logger log = LoggerFactory.getLogger(GoogleTokenVerifier.class);
    private static final Set<String> ISSUERS = Set.of("https://accounts.google.com", "accounts.google.com");

    private final GoogleProperties properties;
    private final NimbusJwtDecoder decoder;

    public GoogleTokenVerifier(GoogleProperties properties) {
        this.properties = properties;
        SimpleClientHttpRequestFactory http = new SimpleClientHttpRequestFactory();
        http.setConnectTimeout(Duration.ofSeconds(5));
        http.setReadTimeout(Duration.ofSeconds(5));
        // Google's public keys are fetched on first use, cached, and fetched again when Google changes them.
        this.decoder = NimbusJwtDecoder.withJwkSetUri(properties.keysUrl()).restOperations(new RestTemplate(http)).build();
        OAuth2TokenValidator<Jwt> validator = new DelegatingOAuth2TokenValidator<>(List.of(
                new JwtTimestampValidator(),
                new JwtClaimValidator<Object>("iss", iss -> iss != null && ISSUERS.contains(iss.toString())),
                new JwtClaimValidator<Collection<String>>("aud",
                        aud -> aud != null && aud.contains(properties.clientId()))));
        this.decoder.setJwtValidator(validator);
    }

    public GoogleIdentity verify(String credential) {
        if (!properties.enabled()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Google sign-in is not switched on");
        }
        Jwt token;
        try {
            token = decoder.decode(credential);
        } catch (BadJwtException e) {
            throw new BadCredentialsException("Google sign-in could not be verified or has expired. Please try again.");
        } catch (JwtException e) {
            log.warn("Google's sign-in keys could not be loaded: {}", e.getMessage());
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE,
                    "Google sign-in is not reachable right now. Sign in with your username and password, or try again later.");
        }
        String email = token.getClaimAsString("email");
        if (token.getExpiresAt() == null || !StringUtils.hasText(token.getSubject()) || !StringUtils.hasText(email)
                || !Boolean.TRUE.equals(token.getClaimAsBoolean("email_verified"))) {
            throw new BadCredentialsException("Your Google account needs a verified email address to sign in here.");
        }
        return new GoogleIdentity(token.getSubject(), email.trim().toLowerCase(),
                token.getClaimAsString("given_name"), token.getClaimAsString("family_name"));
    }
}
