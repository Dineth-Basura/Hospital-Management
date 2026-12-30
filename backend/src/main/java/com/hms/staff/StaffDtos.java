package com.hms.staff;

import com.hms.doctor.DoctorDtos.AccountRequest;
import com.hms.patient.Gender;
import com.hms.user.RoleName;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;

public final class StaffDtos {
    private StaffDtos() {
    }

    public record EmployeeRequest(@NotBlank @Size(max = 60) String firstName, @NotBlank @Size(max = 60) String lastName,
                                  @NotBlank @Size(max = 80) String designation, @NotNull StaffType staffType,
                                  Gender gender, @Size(max = 20) String nationalId,
                                  @Size(max = 30) String phone, @Email @Size(max = 120) String email,
                                  @Size(max = 255) String address, @NotNull @PastOrPresent LocalDate hireDate,
                                  Long departmentId, Boolean active,
                                  /* Optional login account; role defaults from staff type. */
                                  @Valid AccountRequest account, RoleName accountRole) {
    }

    public record EmployeeResponse(Long id, String employeeNo, String firstName, String lastName, String fullName,
                                   String designation, StaffType staffType, Gender gender, String nationalId,
                                   String phone, String email, String address, LocalDate hireDate, Long departmentId,
                                   String departmentName, boolean active, Long userId, String username) {
        public static EmployeeResponse from(Employee e) {
            return new EmployeeResponse(e.getId(), e.getEmployeeNo(), e.getFirstName(), e.getLastName(),
                    e.getFullName(), e.getDesignation(), e.getStaffType(), e.getGender(), e.getNationalId(),
                    e.getPhone(), e.getEmail(), e.getAddress(), e.getHireDate(),
                    e.getDepartment() == null ? null : e.getDepartment().getId(),
                    e.getDepartment() == null ? null : e.getDepartment().getName(), e.isActive(),
                    e.getUser() == null ? null : e.getUser().getId(),
                    e.getUser() == null ? null : e.getUser().getUsername());
        }
    }

    public record AttendanceEntry(@NotNull Long employeeId, @NotNull Attendance.Status status, LocalTime checkIn,
                                  LocalTime checkOut, @Size(max = 255) String notes) {
    }

    public record AttendanceBulkRequest(@NotNull @PastOrPresent LocalDate date,
                                        @NotEmpty @Valid List<AttendanceEntry> entries) {
    }

    public record AttendanceResponse(Long id, Long employeeId, String employeeNo, String employeeName,
                                     LocalDate date, LocalTime checkIn, LocalTime checkOut, Attendance.Status status,
                                     String notes) {
        public static AttendanceResponse from(Attendance a) {
            return new AttendanceResponse(a.getId(), a.getEmployee().getId(), a.getEmployee().getEmployeeNo(),
                    a.getEmployee().getFullName(), a.getWorkDate(), a.getCheckIn(), a.getCheckOut(), a.getStatus(),
                    a.getNotes());
        }
    }

    /** One row per active employee for a day sheet (attendance may be null if not yet marked). */
    public record AttendanceSheetRow(Long employeeId, String employeeNo, String employeeName, String designation,
                                     String departmentName, AttendanceResponse attendance, boolean onApprovedLeave) {
    }

    public record LeaveRequest(Long employeeId, @NotNull LeaveRecord.Type leaveType, @NotNull LocalDate startDate,
                               @NotNull LocalDate endDate, @Size(max = 500) String reason) {
    }

    public record LeaveDecision(@NotNull LeaveRecord.Status status, @Size(max = 255) String note) {
    }

    public record LeaveResponse(Long id, Long employeeId, String employeeNo, String employeeName,
                                LeaveRecord.Type leaveType, LocalDate startDate, LocalDate endDate, long days,
                                String reason, LeaveRecord.Status status, String reviewedBy, Instant reviewedAt,
                                String reviewNote, Instant createdAt) {
        public static LeaveResponse from(LeaveRecord l) {
            return new LeaveResponse(l.getId(), l.getEmployee().getId(), l.getEmployee().getEmployeeNo(),
                    l.getEmployee().getFullName(), l.getLeaveType(), l.getStartDate(), l.getEndDate(), l.getDays(),
                    l.getReason(), l.getStatus(), l.getReviewedBy(), l.getReviewedAt(), l.getReviewNote(),
                    l.getCreatedAt());
        }
    }
}
