package com.hms.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.util.List;

@ConfigurationProperties(prefix = "hms")
public record HmsProperties(Security security, Storage storage, Seed seed, Lab lab) {

    public record Security(String jwtSecret, String dataEncryptionKey, long accessTokenMinutes,
                           long refreshTokenHours, long sessionIdleMinutes, int maxFailedAttempts, long lockoutMinutes,
                           List<String> allowedOrigins) {
    }

    public record Storage(String uploadDir) {
    }

    public record Seed(boolean enabled, boolean demoData, String demoPassword) {
    }

    /** Where and when patients give samples; shown in the patient portal. */
    public record Lab(String location, String hours, String instructions) {
    }
}
