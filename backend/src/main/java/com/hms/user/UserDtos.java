package com.hms.user;

import jakarta.validation.constraints.*;

import java.time.Instant;

public final class UserDtos {
    private UserDtos() {
    }

    public static final String PASSWORD_REGEX = "^(?=.*[a-z])(?=.*[A-Z])(?=.*\\d)(?=.*[^A-Za-z0-9]).{8,64}$";
    public static final String PASSWORD_MESSAGE =
            "Password must be 8-64 characters with upper and lower case letters, a number and a symbol";

    public record UserResponse(Long id, String username, String fullName, String email, String phone,
                               RoleName role, boolean enabled, boolean locked, Instant lastLoginAt,
                               boolean mustChangePassword, Instant createdAt) {
        public static UserResponse from(User u) {
            return new UserResponse(u.getId(), u.getUsername(), u.getFullName(), u.getEmail(), u.getPhone(),
                    u.getRole().getName(), u.isEnabled(), u.isLocked(Instant.now()), u.getLastLoginAt(),
                    u.isMustChangePassword(), u.getCreatedAt());
        }
    }

    public record CreateUserRequest(
            @NotBlank @Size(min = 3, max = 50) @Pattern(regexp = "^[a-zA-Z0-9._-]+$",
                    message = "Username may contain letters, numbers, dot, underscore and dash") String username,
            @NotBlank @Pattern(regexp = PASSWORD_REGEX, message = PASSWORD_MESSAGE) String password,
            @NotBlank @Size(max = 120) String fullName,
            @Email @Size(max = 120) String email,
            @Size(max = 30) String phone,
            @NotNull RoleName role) {
    }

    public record UpdateUserRequest(
            @NotBlank @Size(max = 120) String fullName,
            @Email @Size(max = 120) String email,
            @Size(max = 30) String phone,
            @NotNull RoleName role) {
    }

    public record StatusRequest(boolean enabled) {
    }

    public record ResetPasswordRequest(
            @NotBlank @Pattern(regexp = PASSWORD_REGEX, message = PASSWORD_MESSAGE) String newPassword) {
    }

    public record ChangePasswordRequest(
            @NotBlank String currentPassword,
            @NotBlank @Pattern(regexp = PASSWORD_REGEX, message = PASSWORD_MESSAGE) String newPassword) {
    }

    public record RoleResponse(Long id, RoleName name, String description) {
    }
}
