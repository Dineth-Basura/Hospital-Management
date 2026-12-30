package com.hms.doctor;

import com.hms.doctor.DoctorDtos.*;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;

/**
 * Leave and blocked days. Admin and reception manage any doctor; a doctor manages only their own.
 * Every change is written to the audit log by the audit interceptor.
 */
@RestController
@RequestMapping("/api/doctors/{doctorId}")
@RequiredArgsConstructor
public class DoctorLeaveController {

    private static final String MANAGE =
            "hasAnyRole('ADMIN','RECEPTIONIST') or (hasRole('DOCTOR') and @doctorAccess.isSelf(#doctorId))";

    private final DoctorLeaveService service;
    private final DoctorService doctors;

    @GetMapping("/leaves")
    public List<LeaveResponse> leaves(@PathVariable Long doctorId) {
        return service.upcoming(doctorId);
    }

    @PostMapping("/leaves/preview")
    @PreAuthorize(MANAGE)
    public List<LeaveConflict> preview(@PathVariable Long doctorId, @Valid @RequestBody LeaveRequest req) {
        return service.preview(doctorId, req);
    }

    @PostMapping("/leaves")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize(MANAGE)
    public LeaveResult create(@PathVariable Long doctorId, @Valid @RequestBody LeaveRequest req) {
        return service.create(doctorId, req);
    }

    @DeleteMapping("/leaves/{leaveId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @PreAuthorize(MANAGE)
    public void delete(@PathVariable Long doctorId, @PathVariable Long leaveId) {
        service.delete(doctorId, leaveId);
    }

    @GetMapping("/calendar")
    public List<DayStatus> calendar(@PathVariable Long doctorId,
                                    @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                    @RequestParam(defaultValue = "14") int days) {
        return doctors.calendar(doctorId, from, days);
    }

    /** Slots with reasons, a message when nothing is bookable, and the next free date. */
    @GetMapping("/availability")
    public DayAvailability availability(@PathVariable Long doctorId,
                                        @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        return doctors.availability(doctorId, date);
    }
}
