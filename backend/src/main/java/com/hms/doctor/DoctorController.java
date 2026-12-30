package com.hms.doctor;

import com.hms.common.dto.PageResponse;
import com.hms.doctor.DoctorDtos.*;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;

@RestController
@RequiredArgsConstructor
public class DoctorController {

    private final DoctorService service;

    @GetMapping("/api/public/doctors")
    public List<PublicDoctor> publicList() {
        return service.publicList();
    }

    @GetMapping("/api/doctors")
    public PageResponse<DoctorResponse> search(@RequestParam(required = false) String q,
                                               @RequestParam(required = false) Long departmentId,
                                               @RequestParam(defaultValue = "false") boolean activeOnly,
                                               @RequestParam(defaultValue = "0") int page,
                                               @RequestParam(defaultValue = "20") int size) {
        return service.search(q, departmentId, activeOnly, page, size);
    }

    @GetMapping("/api/doctors/{id}")
    public DoctorResponse get(@PathVariable Long id) {
        return service.get(id);
    }

    @PostMapping("/api/doctors")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('ADMIN')")
    public DoctorResponse create(@Valid @RequestBody DoctorRequest req) {
        return service.create(req);
    }

    @PutMapping("/api/doctors/{id}")
    @PreAuthorize("hasRole('ADMIN')")
    public DoctorResponse update(@PathVariable Long id, @Valid @RequestBody DoctorRequest req) {
        return service.update(id, req);
    }

    @PatchMapping("/api/doctors/{id}/department")
    @PreAuthorize("hasRole('ADMIN')")
    public DoctorResponse assignDepartment(@PathVariable Long id, @RequestBody DepartmentAssignment req) {
        return service.assignDepartment(id, req.departmentId());
    }

    @PatchMapping("/api/doctors/{id}/approval-setting")
    @PreAuthorize("hasRole('ADMIN') or (hasRole('DOCTOR') and @doctorAccess.isSelf(#id))")
    public DoctorResponse approvalSetting(@PathVariable Long id, @Valid @RequestBody ApprovalSetting req) {
        return service.setRequireApproval(id, req.requireApproval());
    }

    @GetMapping("/api/doctors/{id}/schedule")
    public List<ScheduleSlot> schedule(@PathVariable Long id) {
        return service.schedule(id);
    }

    @PutMapping("/api/doctors/{id}/schedule")
    @PreAuthorize("hasRole('ADMIN') or (hasRole('DOCTOR') and @doctorAccess.isSelf(#id))")
    public List<ScheduleSlot> replaceSchedule(@PathVariable Long id, @Valid @RequestBody ScheduleRequest req) {
        return service.replaceSchedule(id, req);
    }

    @GetMapping("/api/doctors/{id}/slots")
    public List<AvailableSlot> slots(@PathVariable Long id,
                                     @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        return service.availableSlots(id, date);
    }
}
