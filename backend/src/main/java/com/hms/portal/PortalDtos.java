package com.hms.portal;

import jakarta.validation.constraints.*;

import java.time.LocalDate;
import java.time.LocalTime;

public final class PortalDtos {
    private PortalDtos() {
    }

    /** The only profile fields a patient may change themselves. */
    public record ContactUpdateRequest(
            @NotBlank @Pattern(regexp = "^[+0-9 ()-]{7,30}$", message = "Invalid phone number") String phone,
            @NotBlank @Email @Size(max = 120) String email,
            @Size(max = 255) String address,
            @Size(max = 120) String emergencyContactName,
            @Pattern(regexp = "^$|^[+0-9 ()-]{7,30}$", message = "Invalid phone number") String emergencyContactPhone) {
    }

    public record PortalBookRequest(@NotNull Long doctorId, @NotNull LocalDate date, @NotNull LocalTime startTime,
                                    @Size(max = 500) String reason) {
    }

    /** Something that changed for the patient: a doctor's answer, a payment decision or a ready report. */
    public record PortalNotice(String id, String severity, String title, String message, String route,
                               java.time.Instant at) {
    }

    /** Where and when to give lab samples. */
    public record LabInfo(String location, String hours, String instructions) {
    }
}
