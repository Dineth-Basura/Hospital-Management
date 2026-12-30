package com.hms.registration;

import com.hms.patient.Gender;
import com.hms.user.RoleName;
import com.hms.user.User;
import jakarta.validation.constraints.*;

import java.time.Instant;
import java.time.LocalDate;

import static com.hms.user.UserDtos.PASSWORD_MESSAGE;
import static com.hms.user.UserDtos.PASSWORD_REGEX;

public final class RegistrationDtos {
    private RegistrationDtos() {
    }

    private static final String USERNAME_REGEX = "^[a-zA-Z0-9._-]+$";
    private static final String USERNAME_MESSAGE = "Username may contain letters, numbers, dot, underscore and dash";
    private static final String PHONE_REGEX = "^[+0-9 ()-]{7,30}$";

    /** Public staff sign-up. The account stays disabled until an administrator approves it. */
    public record StaffRegisterRequest(
            @NotBlank @Size(max = 120) String fullName,
            @NotBlank @Size(min = 3, max = 50) @Pattern(regexp = USERNAME_REGEX, message = USERNAME_MESSAGE) String username,
            @NotBlank @Email @Size(max = 120) String email,
            @NotBlank @Pattern(regexp = PHONE_REGEX, message = "Invalid phone number") String phone,
            @NotNull RoleName requestedRole,
            @NotBlank @Pattern(regexp = PASSWORD_REGEX, message = PASSWORD_MESSAGE) String password,
            @NotBlank String confirmPassword) {

        @AssertTrue(message = "Passwords do not match")
        public boolean isPasswordConfirmed() {
            return password == null || password.equals(confirmPassword);
        }

        @AssertTrue(message = "Choose a staff role other than Administrator")
        public boolean isRoleAllowed() {
            return requestedRole == null || (requestedRole.isStaff() && requestedRole != RoleName.ADMIN);
        }
    }

    /** Public patient-portal sign-up. Active immediately. */
    public record PatientRegisterRequest(
            @NotBlank @Size(max = 60) String firstName,
            @NotBlank @Size(max = 60) String lastName,
            @NotNull @Past LocalDate dateOfBirth,
            @NotNull Gender gender,
            @Size(max = 20) @Pattern(regexp = "^[A-Za-z0-9-]*$", message = "Invalid national ID") String nic,
            @NotBlank @Pattern(regexp = PHONE_REGEX, message = "Invalid phone number") String phone,
            @NotBlank @Email @Size(max = 120) String email,
            @Size(max = 255) String address,
            @NotBlank @Size(min = 3, max = 50) @Pattern(regexp = USERNAME_REGEX, message = USERNAME_MESSAGE) String username,
            @NotBlank @Pattern(regexp = PASSWORD_REGEX, message = PASSWORD_MESSAGE) String password,
            @NotBlank String confirmPassword) {

        @AssertTrue(message = "Passwords do not match")
        public boolean isPasswordConfirmed() {
            return password == null || password.equals(confirmPassword);
        }
    }

    public record RegisterResponse(String username, String status, String message) {
    }

    public record PendingUserResponse(Long id, String username, String fullName, String email, String phone,
                                      RoleName requestedRole, Instant requestedAt) {
        public static PendingUserResponse from(User u) {
            return new PendingUserResponse(u.getId(), u.getUsername(), u.getFullName(), u.getEmail(), u.getPhone(),
                    u.getRole().getName(), u.getCreatedAt());
        }
    }

    public record ApproveRequest(@NotNull RoleName role, Long doctorId) {
    }

    public record RejectRequest(@NotBlank @Size(max = 255) String reason) {
    }
}
