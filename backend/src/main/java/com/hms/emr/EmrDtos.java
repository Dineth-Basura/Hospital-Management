package com.hms.emr;

import com.hms.lab.LabTest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

public final class EmrDtos {
    private EmrDtos() {
    }

    public record PrescriptionItemRequest(@NotNull Long medicineId, @NotBlank @Size(max = 60) String dosage,
                                          @NotBlank @Size(max = 60) String frequency,
                                          @Min(1) @Max(365) int durationDays, @Min(1) @Max(10000) int quantity,
                                          @Size(max = 255) String instructions) {
    }

    public record RecordRequest(@NotNull Long patientId, Long appointmentId, LocalDate visitDate,
                                @Size(max = 1000) String chiefComplaint, @Size(max = 2000) String symptoms,
                                @NotBlank @Size(max = 2000) String diagnosis, @Size(max = 4000) String treatment,
                                @Size(max = 4000) String notes,
                                @Pattern(regexp = "^$|^\\d{2,3}/\\d{2,3}$", message = "Blood pressure must look like 120/80") String bloodPressure,
                                @Min(20) @Max(250) Integer pulseRate,
                                @DecimalMin("30.0") @DecimalMax("45.0") BigDecimal temperature,
                                @DecimalMin("0.5") @DecimalMax("400.0") BigDecimal weightKg,
                                LocalDate followUpDate,
                                @Valid List<PrescriptionItemRequest> prescription,
                                @Size(max = 500) String prescriptionNotes,
                                List<Long> labTestTypeIds, LabTest.Priority labPriority) {
    }

    public record RecordUpdateRequest(@Size(max = 1000) String chiefComplaint, @Size(max = 2000) String symptoms,
                                      @NotBlank @Size(max = 2000) String diagnosis, @Size(max = 4000) String treatment,
                                      @Size(max = 4000) String notes,
                                      @Pattern(regexp = "^$|^\\d{2,3}/\\d{2,3}$") String bloodPressure,
                                      @Min(20) @Max(250) Integer pulseRate,
                                      @DecimalMin("30.0") @DecimalMax("45.0") BigDecimal temperature,
                                      @DecimalMin("0.5") @DecimalMax("400.0") BigDecimal weightKg,
                                      LocalDate followUpDate) {
    }

    public record PrescriptionItemResponse(Long id, Long medicineId, String medicineName, String strength,
                                           String dosage, String frequency, int durationDays, int quantity,
                                           int dispensedQuantity, String instructions, BigDecimal unitPrice,
                                           int stockQuantity) {
        static PrescriptionItemResponse from(PrescriptionItem i) {
            var m = i.getMedicine();
            return new PrescriptionItemResponse(i.getId(), m.getId(), m.getName(), m.getStrength(), i.getDosage(),
                    i.getFrequency(), i.getDurationDays(), i.getQuantity(), i.getDispensedQuantity(),
                    i.getInstructions(), m.getUnitPrice(), m.getStockQuantity());
        }
    }

    public record PrescriptionResponse(Long id, String prescriptionNo, Long recordId, Long patientId, String patientNo,
                                       String patientName, Long doctorId, String doctorName, PrescriptionStatus status,
                                       String notes, Instant createdAt, List<PrescriptionItemResponse> items) {
        public static PrescriptionResponse from(Prescription p) {
            return new PrescriptionResponse(p.getId(), p.getPrescriptionNo(), p.getMedicalRecord().getId(),
                    p.getPatient().getId(), p.getPatient().getPatientNo(), p.getPatient().getFullName(),
                    p.getDoctor().getId(), p.getDoctor().getFullName(), p.getStatus(), p.getNotes(), p.getCreatedAt(),
                    p.getItems().stream().map(PrescriptionItemResponse::from).toList());
        }
    }

    public record RecordResponse(Long id, Long patientId, String patientNo, String patientName, Long doctorId,
                                 String doctorName, Long appointmentId, LocalDate visitDate, String chiefComplaint,
                                 String symptoms, String diagnosis, String treatment, String notes,
                                 String bloodPressure, Integer pulseRate, BigDecimal temperature, BigDecimal weightKg,
                                 LocalDate followUpDate, Instant createdAt, Instant editedAt,
                                 List<PrescriptionResponse> prescriptions) {
        public static RecordResponse from(MedicalRecord r, List<Prescription> rx) {
            return new RecordResponse(r.getId(), r.getPatient().getId(), r.getPatient().getPatientNo(),
                    r.getPatient().getFullName(), r.getDoctor().getId(), r.getDoctor().getFullName(),
                    r.getAppointment() == null ? null : r.getAppointment().getId(), r.getVisitDate(),
                    r.getChiefComplaint(), r.getSymptoms(), r.getDiagnosis(), r.getTreatment(), r.getNotes(),
                    r.getBloodPressure(), r.getPulseRate(), r.getTemperature(), r.getWeightKg(), r.getFollowUpDate(),
                    r.getCreatedAt(), r.getEditedAt(), rx.stream().map(PrescriptionResponse::from).toList());
        }
    }
}
