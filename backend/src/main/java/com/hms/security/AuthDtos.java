package com.hms.security;

import com.hms.user.RoleName;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public final class AuthDtos {
    private AuthDtos() {
    }

    public record LoginRequest(@NotBlank @Size(max = 50) String username,
                               @NotBlank @Size(max = 128) String password) {
    }

    public record RefreshRequest(@NotBlank String refreshToken) {
    }

    public record AuthUser(Long id, String username, String fullName, String email, RoleName role,
                           boolean mustChangePassword, Long doctorId, Long patientId,
                           boolean hasPassword) {
    }

    public record AuthResponse(String accessToken, String refreshToken, String tokenType, long expiresIn,
                               long sessionIdleSeconds, AuthUser user) {
    }
}
