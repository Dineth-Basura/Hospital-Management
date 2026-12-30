package com.hms.patient;

import jakarta.validation.constraints.*;

import java.time.Instant;
import java.time.LocalDate;

public final class PatientDtos {
    private PatientDtos() {
    }

    public record PatientRequest(
            @NotBlank @Size(max = 60) String firstName,
            @NotBlank @Size(max = 60) String lastName,
            @NotNull @Past LocalDate dateOfBirth,
            @NotNull Gender gender,
            @Size(max = 20) @Pattern(regexp = "^[A-Za-z0-9-]*$", message = "Invalid national ID") String nationalId,
            @NotBlank @Size(max = 30) @Pattern(regexp = "^[+0-9 ()-]{7,30}$", message = "Invalid phone number") String phone,
            @Email @Size(max = 120) String email,
            @Size(max = 255) String address,
            @Pattern(regexp = "^(A|B|AB|O)[+-]$|^$", message = "Blood group must be like A+, O-, AB+") String bloodGroup,
            @Size(max = 120) String emergencyContactName,
            @Size(max = 30) String emergencyContactPhone,
            @Size(max = 2000) String allergies,
            @Size(max = 2000) String chronicConditions) {
    }

    public record PatientSummary(Long id, String patientNo, String fullName, String firstName, String lastName,
                                 LocalDate dateOfBirth, int age, Gender gender, String phone, String email,
                                 String bloodGroup, boolean active, Instant createdAt) {
        public static PatientSummary from(Patient p) {
            return new PatientSummary(p.getId(), p.getPatientNo(), p.getFullName(), p.getFirstName(), p.getLastName(),
                    p.getDateOfBirth(), p.getAge(), p.getGender(), p.getPhone(), p.getEmail(), p.getBloodGroup(),
                    p.isActive(), p.getCreatedAt());
        }
    }

    public record PatientResponse(Long id, String patientNo, String firstName, String lastName, String fullName,
                                  LocalDate dateOfBirth, int age, Gender gender, String nationalId, String phone,
                                  String email, String address, String bloodGroup, String emergencyContactName,
                                  String emergencyContactPhone, String allergies, String chronicConditions,
                                  boolean active, Instant createdAt) {
        public static PatientResponse from(Patient p) {
            return new PatientResponse(p.getId(), p.getPatientNo(), p.getFirstName(), p.getLastName(), p.getFullName(),
                    p.getDateOfBirth(), p.getAge(), p.getGender(), p.getNationalId(), p.getPhone(), p.getEmail(),
                    p.getAddress(), p.getBloodGroup(), p.getEmergencyContactName(), p.getEmergencyContactPhone(),
                    p.getAllergies(), p.getChronicConditions(), p.isActive(), p.getCreatedAt());
        }
    }

    public record DocumentResponse(Long id, String originalName, String contentType, long sizeBytes, String category,
                                   String description, String uploadedBy, Instant uploadedAt,
                                   boolean uploadedByPatient, boolean isNew) {
        public static DocumentResponse from(PatientDocument d) {
            return new DocumentResponse(d.getId(), d.getOriginalName(), d.getContentType(), d.getSizeBytes(),
                    d.getCategory(), d.getDescription(), d.getCreatedBy(), d.getCreatedAt(), d.isUploadedByPatient(),
                    d.isUploadedByPatient() && d.getSeenAt() == null);
        }
    }

    /** A document a patient uploaded that no doctor has opened yet. */
    public record PatientUpload(Long documentId, Long patientId, String patientNo, String patientName,
                                String name, String category, String description, Instant uploadedAt) {
        public static PatientUpload from(PatientDocument d) {
            return new PatientUpload(d.getId(), d.getPatient().getId(), d.getPatient().getPatientNo(),
                    d.getPatient().getFullName(), d.getOriginalName(), d.getCategory(), d.getDescription(),
                    d.getCreatedAt());
        }
    }
}
