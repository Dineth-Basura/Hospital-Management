package com.hms.appointment;

import com.hms.appointment.AppointmentDtos.*;
import com.hms.common.dto.PageResponse;
import com.hms.doctor.DoctorAccess;
import com.hms.security.CurrentUser;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;

@RestController
@RequestMapping("/api/appointments")
@RequiredArgsConstructor
public class AppointmentController {

    private final AppointmentService service;
    private final DoctorAccess doctorAccess;

    /** Booked appointments that fall inside a doctor's leave and still have to be moved or cancelled. */
    @GetMapping("/to-reschedule")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE')")
    public java.util.List<AppointmentResponse> toReschedule() {
        return service.toReschedule();
    }

    /** Doctors only ever see their own appointments. */
    @GetMapping
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE','DOCTOR','ACCOUNTANT')")
    public PageResponse<AppointmentResponse> search(@RequestParam(required = false) String q,
                                                    @RequestParam(required = false) Long doctorId,
                                                    @RequestParam(required = false) Long patientId,
                                                    @RequestParam(required = false) AppointmentStatus status,
                                                    @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                                    @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                                                    @RequestParam(defaultValue = "0") int page,
                                                    @RequestParam(defaultValue = "20") int size) {
        if (CurrentUser.hasRole("DOCTOR")) {
            doctorId = doctorAccess.currentDoctorId().orElseThrow(() ->
                    new AccessDeniedException("No doctor profile linked to this account"));
        }
        return service.search(q, doctorId, patientId, status, from, to, page, size);
    }

    @GetMapping("/{id}")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE','DOCTOR','ACCOUNTANT')")
    public AppointmentResponse get(@PathVariable Long id) {
        AppointmentResponse a = service.get(id);
        if (CurrentUser.hasRole("DOCTOR") && !doctorAccess.isSelf(a.doctorId())) {
            throw new AccessDeniedException("Not your appointment");
        }
        return a;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE')")
    public AppointmentResponse book(@Valid @RequestBody BookRequest req) {
        return service.book(req);
    }

    @PatchMapping("/{id}/reschedule")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE')")
    public AppointmentResponse reschedule(@PathVariable Long id, @Valid @RequestBody RescheduleRequest req) {
        return service.reschedule(id, req);
    }

    @PatchMapping("/{id}/cancel")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE')")
    public AppointmentResponse cancel(@PathVariable Long id, @Valid @RequestBody CancelRequest req) {
        return service.cancel(id, req.reason());
    }

    /** Booking requests the doctor has not answered in time; reception moves or cancels them. */
    @GetMapping("/overdue-requests")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST')")
    public java.util.List<AppointmentResponse> overdueRequests() {
        return service.overdueRequests();
    }

    @PatchMapping("/{id}/accept")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR')")
    public AppointmentResponse accept(@PathVariable Long id) {
        requireOwn(id);
        return service.accept(id, CurrentUser.username().orElse(null));
    }

    @PatchMapping("/{id}/reject")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR')")
    public AppointmentResponse reject(@PathVariable Long id, @Valid @RequestBody RejectRequest req) {
        requireOwn(id);
        return service.reject(id, req.reason(), CurrentUser.username().orElse(null));
    }

    private void requireOwn(Long id) {
        if (CurrentUser.hasRole("DOCTOR") && !doctorAccess.isSelf(service.get(id).doctorId())) {
            throw new AccessDeniedException("Not your appointment");
        }
    }

    @PatchMapping("/{id}/status")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE','DOCTOR')")
    public AppointmentResponse status(@PathVariable Long id, @Valid @RequestBody StatusRequest req) {
        if (CurrentUser.hasRole("DOCTOR") && !doctorAccess.isSelf(service.get(id).doctorId())) {
            throw new AccessDeniedException("Not your appointment");
        }
        return service.updateStatus(id, req.status());
    }
}
