package com.hms.google;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.hms.patient.Gender;
import com.hms.security.AuthDtos.AuthResponse;
import jakarta.validation.constraints.*;

import java.time.LocalDate;

public final class GoogleDtos {
    private GoogleDtos() {
    }

    private static final int MAX_TOKEN = 4096;

    public record GoogleSignInRequest(@NotBlank @Size(max = MAX_TOKEN) String credential) {
    }

    /** Connects Google to an existing patient account; the account's own password proves it is theirs. */
    public record GoogleLinkRequest(@NotBlank @Size(max = MAX_TOKEN) String credential,
                                    @NotBlank @Size(max = 128) String password) {
    }

    /** First visit with Google: the details a patient record needs that Google does not provide. */
    public record GoogleRegisterRequest(
            @NotBlank @Size(max = MAX_TOKEN) String credential,
            @NotBlank @Size(max = 60) String firstName,
            @NotBlank @Size(max = 60) String lastName,
            @NotNull @Past LocalDate dateOfBirth,
            @NotNull Gender gender,
            @Size(max = 20) @Pattern(regexp = "^[A-Za-z0-9-]*$", message = "Invalid national ID") String nic,
            @NotBlank @Pattern(regexp = "^[+0-9 ()-]{7,30}$", message = "Invalid phone number") String phone,
            @Size(max = 255) String address) {
    }

    public enum GoogleStatus {
        /** {@code auth} holds the session. */
        SIGNED_IN,
        /** A patient account with this email exists: ask for its password once. */
        LINK_REQUIRED,
        /** No account yet: ask for the remaining patient details. */
        REGISTRATION_REQUIRED
    }

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record GoogleSignInResponse(GoogleStatus status, AuthResponse auth, String email, String firstName,
                                       String lastName) {
    }
}
