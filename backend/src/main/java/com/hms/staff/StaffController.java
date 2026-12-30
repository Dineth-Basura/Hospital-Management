package com.hms.staff;

import com.hms.common.dto.PageResponse;
import com.hms.doctor.DoctorDtos.DepartmentAssignment;
import com.hms.staff.StaffDtos.*;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

@RestController
@RequiredArgsConstructor
public class StaffController {

    private final StaffService service;

    @GetMapping("/api/employees")
    @PreAuthorize("hasRole('ADMIN')")
    public PageResponse<EmployeeResponse> search(@RequestParam(required = false) String q,
                                                 @RequestParam(required = false) Long departmentId,
                                                 @RequestParam(required = false) StaffType staffType,
                                                 @RequestParam(defaultValue = "0") int page,
                                                 @RequestParam(defaultValue = "20") int size) {
        return service.search(q, departmentId, staffType, page, size);
    }

    @GetMapping("/api/employees/{id}")
    @PreAuthorize("hasRole('ADMIN')")
    public EmployeeResponse get(@PathVariable Long id) {
        return service.get(id);
    }

    @PostMapping("/api/employees")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('ADMIN')")
    public EmployeeResponse register(@Valid @RequestBody EmployeeRequest req) {
        return service.register(req);
    }

    @PutMapping("/api/employees/{id}")
    @PreAuthorize("hasRole('ADMIN')")
    public EmployeeResponse update(@PathVariable Long id, @Valid @RequestBody EmployeeRequest req) {
        return service.update(id, req);
    }

    @PatchMapping("/api/employees/{id}/department")
    @PreAuthorize("hasRole('ADMIN')")
    public EmployeeResponse assign(@PathVariable Long id, @RequestBody DepartmentAssignment req) {
        return service.assignDepartment(id, req.departmentId());
    }

    @GetMapping("/api/attendance/sheet")
    @PreAuthorize("hasRole('ADMIN')")
    public List<AttendanceSheetRow> sheet(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        return service.sheet(date);
    }

    @PostMapping("/api/attendance")
    @PreAuthorize("hasRole('ADMIN')")
    public List<AttendanceResponse> mark(@Valid @RequestBody AttendanceBulkRequest req) {
        return service.markBulk(req);
    }

    @GetMapping("/api/employees/{id}/attendance")
    @PreAuthorize("hasRole('ADMIN')")
    public List<AttendanceResponse> history(@PathVariable Long id,
                                            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return service.history(id, from, to);
    }

    @GetMapping("/api/leaves")
    @PreAuthorize("hasRole('ADMIN')")
    public PageResponse<LeaveResponse> leaves(@RequestParam(required = false) LeaveRecord.Status status,
                                              @RequestParam(required = false) Long employeeId,
                                              @RequestParam(defaultValue = "0") int page,
                                              @RequestParam(defaultValue = "20") int size) {
        return service.leaves(status, employeeId, page, size);
    }

    @PostMapping("/api/leaves")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('ADMIN')")
    public LeaveResponse createLeave(@Valid @RequestBody LeaveRequest req) {
        return service.createLeave(req, false);
    }

    @PatchMapping("/api/leaves/{id}/decision")
    @PreAuthorize("hasRole('ADMIN')")
    public LeaveResponse decide(@PathVariable Long id, @Valid @RequestBody LeaveDecision req) {
        return service.decide(id, req);
    }

    // ----- self service for any signed-in staff member with an employee profile -----

    @GetMapping("/api/me/attendance")
    public Map<String, Object> myStatus() {
        return service.myStatus();
    }

    @PostMapping("/api/me/check-in")
    public AttendanceResponse checkIn() {
        return service.checkIn();
    }

    @PostMapping("/api/me/check-out")
    public AttendanceResponse checkOut() {
        return service.checkOut();
    }

    @GetMapping("/api/me/leaves")
    public PageResponse<LeaveResponse> myLeaves(@RequestParam(defaultValue = "0") int page,
                                                @RequestParam(defaultValue = "20") int size) {
        return service.myLeaves(page, size);
    }

    @PostMapping("/api/me/leaves")
    @ResponseStatus(HttpStatus.CREATED)
    public LeaveResponse requestLeave(@Valid @RequestBody LeaveRequest req) {
        return service.createLeave(req, true);
    }
}
