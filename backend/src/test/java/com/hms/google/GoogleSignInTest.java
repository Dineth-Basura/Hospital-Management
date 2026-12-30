package com.hms.google;

import com.hms.user.UserRepository;
import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jose.jwk.JWKSet;
import com.nimbusds.jose.jwk.RSAKey;
import com.nimbusds.jose.jwk.gen.RSAKeyGenerator;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import tools.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Date;
import java.util.HashMap;
import java.util.Map;
import java.util.function.Consumer;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

/** Google sign-in through the real security configuration, with a local key server standing in for Google's. */
@SpringBootTest(properties = {
        "spring.datasource.url=jdbc:h2:mem:google;MODE=MySQL;DB_CLOSE_DELAY=-1",
        "spring.datasource.username=sa", "spring.datasource.password=",
        "hms.seed.demo-data=false", "hms.google.client-id=test-client"})
@AutoConfigureMockMvc
class GoogleSignInTest {

    private static final String PASSWORD = "Patient@123";
    private static final RSAKey KEY = key();
    private static final HttpServer KEYS = keyServer();
    private static int phone = 1000000;

    @DynamicPropertySource
    static void keys(DynamicPropertyRegistry registry) {
        registry.add("hms.google.keys-url", () -> "http://localhost:" + KEYS.getAddress().getPort() + "/certs");
    }

    @AfterAll
    static void stop() {
        KEYS.stop(0);
    }

    @Autowired
    private MockMvc mvc;
    @Autowired
    private UserRepository users;
    private final ObjectMapper json = new ObjectMapper();

    @Test
    void theAppLearnsTheClientIdBeforeSignIn() throws Exception {
        mvc.perform(get("/api/public/config")).andExpect(jsonPath("$.googleClientId").value("test-client"));
    }

    @Test
    void firstVisitAsksForDetailsThenSignsInDirectly() throws Exception {
        String token = token(KEY, "sub-new", "New.Person@gmail.com", c -> {
        });
        signIn(token).andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("REGISTRATION_REQUIRED"))
                .andExpect(jsonPath("$.email").value("new.person@gmail.com"))
                .andExpect(jsonPath("$.firstName").value("Test"))
                .andExpect(jsonPath("$.auth").doesNotExist());

        String body = register(token, nextPhone()).andExpect(status().isCreated())
                .andExpect(jsonPath("$.user.role").value("PATIENT"))
                .andExpect(jsonPath("$.user.username").value("new.person"))
                .andExpect(jsonPath("$.user.hasPassword").value(false))
                .andExpect(jsonPath("$.user.patientId").isNumber())
                .andReturn().getResponse().getContentAsString();
        String access = json.readTree(body).get("accessToken").asString();
        mvc.perform(get("/api/portal/me").header("Authorization", "Bearer " + access)).andExpect(status().isOk());
        mvc.perform(get("/api/patients").header("Authorization", "Bearer " + access)).andExpect(status().isForbidden());

        // Google's id is what counts afterwards, even when the address on the Google account changes.
        signIn(token(KEY, "sub-new", "renamed@gmail.com", c -> {
        })).andExpect(jsonPath("$.status").value("SIGNED_IN")).andExpect(jsonPath("$.auth.user.username").value("new.person"));
        register(token, nextPhone()).andExpect(status().isConflict());
        // There is no password to guess.
        login("new.person", "!google").andExpect(status().isUnauthorized());
    }

    @Test
    void anExistingAccountIsConnectedOnlyWithItsPassword() throws Exception {
        registerWithPassword("kept", "kept@gmail.com");
        String token = token(KEY, "sub-kept", "kept@gmail.com", c -> {
        });
        signIn(token).andExpect(jsonPath("$.status").value("LINK_REQUIRED")).andExpect(jsonPath("$.auth").doesNotExist());
        register(token, nextPhone()).andExpect(status().isConflict());

        link(token, "Wrong@1234").andExpect(status().isUnauthorized());
        assertThat(users.findByUsernameIgnoreCase("kept").orElseThrow().getGoogleSubject()).isNull();
        assertThat(users.findByUsernameIgnoreCase("kept").orElseThrow().getFailedAttempts()).isEqualTo(1);

        link(token, PASSWORD).andExpect(status().isOk()).andExpect(jsonPath("$.user.username").value("kept"));
        signIn(token).andExpect(jsonPath("$.status").value("SIGNED_IN"));
        login("kept", PASSWORD).andExpect(status().isOk());
    }

    @Test
    void repeatedWrongPasswordsWhileConnectingLockTheAccount() throws Exception {
        registerWithPassword("locked", "locked@gmail.com");
        String token = token(KEY, "sub-locked", "locked@gmail.com", c -> {
        });
        for (int i = 0; i < 5; i++) {
            link(token, "Wrong@1234").andExpect(status().isUnauthorized());
        }
        link(token, PASSWORD).andExpect(status().isForbidden());
    }

    @Test
    void disabledAccountsStayOut() throws Exception {
        String token = token(KEY, "sub-off", "off@gmail.com", c -> {
        });
        register(token, nextPhone()).andExpect(status().isCreated());
        var user = users.findByGoogleSubject("sub-off").orElseThrow();
        user.setEnabled(false);
        users.save(user);
        signIn(token).andExpect(status().isForbidden());
    }

    @Test
    void staffCannotUseGoogle() throws Exception {
        var admin = users.findByUsernameIgnoreCase("admin").orElseThrow();
        String token = token(KEY, "sub-admin", admin.getEmail(), c -> {
        });
        signIn(token).andExpect(status().isConflict());
        link(token, "Hospital@123").andExpect(status().isConflict());
    }

    @Test
    void anExistingPatientRecordIsNotTakenOver() throws Exception {
        String used = nextPhone();
        register(token(KEY, "sub-a", "a.person@gmail.com", c -> {
        }), used).andExpect(status().isCreated());
        register(token(KEY, "sub-b", "b.person@gmail.com", c -> {
        }), used).andExpect(status().isConflict());
        assertThat(users.findByGoogleSubject("sub-b")).isEmpty();
    }

    @Test
    void forgedOrForeignTokensAreRefused() throws Exception {
        String email = "x@gmail.com";
        signIn("not-a-token").andExpect(status().isUnauthorized());
        signIn(token(key(), "s", email, c -> {
        })).andExpect(status().isUnauthorized());
        signIn(token(KEY, "s", email, c -> c.audience("another-app"))).andExpect(status().isUnauthorized());
        signIn(token(KEY, "s", email, c -> c.issuer("https://evil.example"))).andExpect(status().isUnauthorized());
        signIn(token(KEY, "s", email, c -> c.expirationTime(Date.from(Instant.now().minusSeconds(600)))))
                .andExpect(status().isUnauthorized());
        signIn(token(KEY, "s", email, c -> c.claim("email_verified", false))).andExpect(status().isUnauthorized());
        signIn("").andExpect(status().isBadRequest());
    }

    // ------------------------------------------------------------------ helpers

    private ResultActions signIn(String credential) throws Exception {
        return send("/api/auth/google", Map.of("credential", credential));
    }

    private ResultActions link(String credential, String password) throws Exception {
        return send("/api/auth/google/link", Map.of("credential", credential, "password", password));
    }

    private ResultActions login(String username, String password) throws Exception {
        return send("/api/auth/login", Map.of("username", username, "password", password));
    }

    private ResultActions register(String credential, String phone) throws Exception {
        Map<String, Object> body = details(phone);
        body.put("credential", credential);
        return send("/api/auth/google/register", body);
    }

    private void registerWithPassword(String username, String email) throws Exception {
        Map<String, Object> body = details(nextPhone());
        body.putAll(Map.of("username", username, "email", email, "password", PASSWORD, "confirmPassword", PASSWORD));
        send("/api/auth/register-patient", body).andExpect(status().isCreated());
    }

    private static Map<String, Object> details(String phone) {
        return new HashMap<>(Map.of("firstName", "Test", "lastName", "Person", "dateOfBirth", "2000-01-01",
                "gender", "OTHER", "phone", phone));
    }

    private static String nextPhone() {
        return "077" + phone++;
    }

    private ResultActions send(String path, Object body) throws Exception {
        return mvc.perform(post(path).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsString(body)));
    }

    private static String token(RSAKey key, String subject, String email, Consumer<JWTClaimsSet.Builder> change)
            throws JOSEException {
        JWTClaimsSet.Builder claims = new JWTClaimsSet.Builder().issuer("https://accounts.google.com")
                .audience("test-client").subject(subject).claim("email", email).claim("email_verified", true)
                .claim("given_name", "Test").claim("family_name", "Person").issueTime(new Date())
                .expirationTime(Date.from(Instant.now().plusSeconds(3600)));
        change.accept(claims);
        SignedJWT jwt = new SignedJWT(new JWSHeader.Builder(JWSAlgorithm.RS256).keyID("k1").build(), claims.build());
        jwt.sign(new RSASSASigner(key));
        return jwt.serialize();
    }

    private static RSAKey key() {
        try {
            return new RSAKeyGenerator(2048).keyID("k1").generate();
        } catch (JOSEException e) {
            throw new IllegalStateException(e);
        }
    }

    private static HttpServer keyServer() {
        try {
            HttpServer server = HttpServer.create(new InetSocketAddress("localhost", 0), 0);
            byte[] body = new JWKSet(KEY.toPublicJWK()).toString().getBytes(StandardCharsets.UTF_8);
            server.createContext("/certs", exchange -> {
                exchange.getResponseHeaders().add("Content-Type", "application/json");
                exchange.sendResponseHeaders(200, body.length);
                try (var out = exchange.getResponseBody()) {
                    out.write(body);
                }
            });
            server.start();
            return server;
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }
}
