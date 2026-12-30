package com.hms.doctor;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;

import java.math.BigDecimal;
import java.time.DayOfWeek;
import java.time.LocalTime;
import java.util.List;

public final class DoctorDtos {
    private DoctorDtos() {
    }

    public record DoctorRequest(
            @NotBlank @Size(max = 60) String firstName,
            @NotBlank @Size(max = 60) String lastName,
            @NotBlank @Size(max = 100) String specialization,
            @Size(max = 150) String qualifications,
            @NotBlank @Size(max = 40) String licenseNo,
            @Size(max = 30) String phone,
            @Email @Size(max = 120) String email,
            @NotNull @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal consultationFee,
            @Min(0) @Max(70) Integer experienceYears,
            Long departmentId,
            Boolean active,
            @Valid AccountRequest account) {
    }

    /** Optional login account created together with the doctor. */
    public record AccountRequest(
            @NotBlank @Size(min = 3, max = 50) @Pattern(regexp = "^[a-zA-Z0-9._-]+$") String username,
            @NotBlank @Pattern(regexp = com.hms.user.UserDtos.PASSWORD_REGEX,
                    message = com.hms.user.UserDtos.PASSWORD_MESSAGE) String password) {
    }

    public record DepartmentAssignment(Long departmentId) {
    }

    /** Whether appointments booked by reception also wait for the doctor to accept them. */
    public record ApprovalSetting(@NotNull Boolean requireApproval) {
    }

    /** Professional details that make a login account a bookable doctor. */
    public record DoctorProfile(
            @NotBlank @Size(max = 100) String specialization,
            @Size(max = 150) String qualifications,
            @NotBlank @Size(max = 40) String licenseNo,
            Long departmentId,
            @NotNull @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal consultationFee,
            @Min(0) @Max(70) Integer experienceYears) {
    }

    /** A doctor login account without a doctor profile. */
    public record MissingProfile(Long userId, String username, String fullName, String email, String phone) {
    }

    public record DoctorResponse(Long id, String firstName, String lastName, String fullName, String specialization,
                                 String qualifications, String licenseNo, String phone, String email,
                                 BigDecimal consultationFee, Integer experienceYears, Long departmentId,
                                 String departmentName, boolean active, Long userId, String username,
                                 boolean requireApproval) {
        public static DoctorResponse from(Doctor d) {
            return new DoctorResponse(d.getId(), d.getFirstName(), d.getLastName(), d.getFullName(),
                    d.getSpecialization(), d.getQualifications(), d.getLicenseNo(), d.getPhone(), d.getEmail(),
                    d.getConsultationFee(), d.getExperienceYears(),
                    d.getDepartment() == null ? null : d.getDepartment().getId(),
                    d.getDepartment() == null ? null : d.getDepartment().getName(), d.isActive(),
                    d.getUser() == null ? null : d.getUser().getId(),
                    d.getUser() == null ? null : d.getUser().getUsername(), d.isRequireApproval());
        }
    }

    public record PublicDoctor(Long id, String fullName, String specialization, String departmentName,
                               Integer experienceYears, java.math.BigDecimal consultationFee) {
    }

    public record ScheduleSlot(@NotNull DayOfWeek dayOfWeek, @NotNull LocalTime startTime, @NotNull LocalTime endTime,
                               @Min(5) @Max(120) int slotMinutes, @Min(1) Integer maxPatients) {
    }

    public record ScheduleRequest(@NotNull @Valid List<ScheduleSlot> slots) {
    }

    /** A bookable time. When not available, reason is BOOKED, PASSED or ON_LEAVE. */
    public record AvailableSlot(LocalTime start, LocalTime end, boolean available, String reason) {
    }

    /** Everything a booking screen needs for one doctor and date. */
    public record DayAvailability(java.time.LocalDate date, boolean working, boolean onLeave, String leaveReason,
                                  String message, List<AvailableSlot> slots, java.time.LocalDate nextAvailable) {
    }

    public record LeaveRequest(@jakarta.validation.constraints.NotNull java.time.LocalDate startDate,
                               java.time.LocalDate endDate, LocalTime startTime, LocalTime endTime,
                               @jakarta.validation.constraints.Size(max = 255) String reason,
                               Boolean markForReschedule) {
        public boolean reschedule() {
            return Boolean.TRUE.equals(markForReschedule);
        }
    }

    public record LeaveResponse(Long id, Long doctorId, String doctorName, java.time.LocalDate startDate,
                                java.time.LocalDate endDate, LocalTime startTime, LocalTime endTime, String reason,
                                String createdBy, java.time.Instant createdAt) {
        public static LeaveResponse from(DoctorLeave l) {
            return new LeaveResponse(l.getId(), l.getDoctor().getId(), l.getDoctor().getFullName(), l.getStartDate(),
                    l.getEndDate(), l.getStartTime(), l.getEndTime(), l.getReason(), l.getCreatedBy(), l.getCreatedAt());
        }
    }

    /** A booked appointment that falls inside a new leave period. */
    public record LeaveConflict(Long appointmentId, String appointmentNo, String patientName, String patientNo,
                                java.time.LocalDate date, LocalTime startTime) {
    }

    public record LeaveResult(LeaveResponse leave, List<LeaveConflict> conflicts, boolean markedForReschedule) {
    }

    /** One day in a booking calendar: AVAILABLE, FULL, PASSED, LEAVE or OFF (no consulting hours). */
    public record DayStatus(java.time.LocalDate date, String status, int free, String note) {
    }
}
