package com.hms.lab;

import jakarta.validation.constraints.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;

public final class LabDtos {
    private LabDtos() {
    }

    public record TestTypeRequest(@NotBlank @Size(max = 20) String code, @NotBlank @Size(max = 120) String name,
                                  @Size(max = 60) String category, @Size(max = 40) String sampleType,
                                  @Size(max = 120) String normalRange, @Size(max = 30) String unit,
                                  @NotNull @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal price,
                                  @Min(1) @Max(720) Integer turnaroundHours, Boolean active) {
    }

    public record TestTypeResponse(Long id, String code, String name, String category, String sampleType,
                                   String normalRange, String unit, BigDecimal price, Integer turnaroundHours,
                                   boolean active) {
        public static TestTypeResponse from(LabTestType t) {
            return new TestTypeResponse(t.getId(), t.getCode(), t.getName(), t.getCategory(), t.getSampleType(),
                    t.getNormalRange(), t.getUnit(), t.getPrice(), t.getTurnaroundHours(), t.isActive());
        }
    }

    public record LabRequest(@NotNull Long patientId, @NotEmpty List<Long> testTypeIds, LabTest.Priority priority,
                             @Size(max = 1000) String clinicalNotes, Long medicalRecordId) {
    }

    public record ReviewRequest(@Size(max = 2000) String comment) {
    }

    public record SampleRequest(@Size(max = 30) String sampleId) {
    }

    public record ResultRequest(@NotBlank @Size(max = 2000) String resultValue,
                                @Size(max = 2000) String resultNotes, boolean abnormal) {
    }

    public record LabTestResponse(Long id, String requestNo, Long patientId, String patientNo, String patientName,
                                  Integer patientAge, String patientGender, Long doctorId, String doctorName,
                                  Long testTypeId, String testName, String category, String sampleType,
                                  String normalRange, String unit, LabTest.Priority priority, LabTestStatus status,
                                  String clinicalNotes, String sampleId, Instant sampleCollectedAt,
                                  String sampleCollectedBy, String resultValue, String resultNotes, boolean abnormal,
                                  Instant completedAt, String performedBy, BigDecimal price, boolean billed,
                                  Instant requestedAt, String doctorSpecialization, Long recordId, Long appointmentId,
                                  java.time.LocalDate visitDate, Instant reviewedAt, String reviewedBy,
                                  String doctorComment, boolean paidOnline, boolean reportLocked) {

        /**
         * The patient portal's view while the report is not paid for: progress and price stay visible, the result,
         * comments and anything that reveals the outcome are removed.
         */
        public LabTestResponse locked() {
            return new LabTestResponse(id, requestNo, patientId, patientNo, patientName, patientAge, patientGender,
                    doctorId, doctorName, testTypeId, testName, category, sampleType, normalRange, unit, priority, status,
                    clinicalNotes, sampleId, sampleCollectedAt, sampleCollectedBy, null, null, false, completedAt,
                    null, price, billed, requestedAt, doctorSpecialization, recordId, appointmentId, visitDate,
                    null, null, null, paidOnline, true);
        }

        public static LabTestResponse from(LabTest t) {
            var p = t.getPatient();
            var type = t.getTestType();
            return new LabTestResponse(t.getId(), t.getRequestNo(), p.getId(), p.getPatientNo(), p.getFullName(),
                    p.getAge(), p.getGender().name(), t.getDoctor().getId(), t.getDoctor().getFullName(), type.getId(),
                    type.getName(), type.getCategory(), type.getSampleType(), type.getNormalRange(), type.getUnit(),
                    t.getPriority(), t.getStatus(), t.getClinicalNotes(), t.getSampleId(), t.getSampleCollectedAt(),
                    t.getSampleCollectedBy(), t.getResultValue(), t.getResultNotes(), t.isAbnormal(),
                    t.getCompletedAt(), t.getPerformedBy(), t.getPrice(), t.isBilled(), t.getCreatedAt(),
                    t.getDoctor().getSpecialization(),
                    t.getMedicalRecord() == null ? null : t.getMedicalRecord().getId(),
                    t.getMedicalRecord() == null || t.getMedicalRecord().getAppointment() == null ? null
                            : t.getMedicalRecord().getAppointment().getId(),
                    t.getMedicalRecord() == null ? null : t.getMedicalRecord().getVisitDate(),
                    t.getReviewedAt(), t.getReviewedBy(), t.getDoctorComment(), t.isPaidOnline(), false);
        }
    }
}
