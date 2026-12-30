package com.hms.lab;

import com.hms.common.dto.PageResponse;
import com.hms.doctor.Doctor;
import com.hms.doctor.DoctorAccess;
import com.hms.doctor.DoctorService;
import com.hms.lab.LabDtos.*;
import com.hms.security.CurrentUser;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/lab")
@RequiredArgsConstructor
public class LabController {

    private final LabService service;
    private final DoctorAccess doctorAccess;
    private final DoctorService doctorService;

    @GetMapping("/test-types")
    public List<TestTypeResponse> types() {
        return service.listTypes();
    }

    @PostMapping("/test-types")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMIN','LAB_STAFF')")
    public TestTypeResponse createType(@Valid @RequestBody TestTypeRequest req) {
        return service.createType(req);
    }

    @PutMapping("/test-types/{id}")
    @PreAuthorize("hasAnyRole('ADMIN','LAB_STAFF')")
    public TestTypeResponse updateType(@PathVariable Long id, @Valid @RequestBody TestTypeRequest req) {
        return service.updateType(id, req);
    }

    @GetMapping("/tests")
    @PreAuthorize("hasAnyRole('ADMIN','LAB_STAFF','DOCTOR','NURSE')")
    public PageResponse<LabTestResponse> search(@RequestParam(required = false) String q,
                                                @RequestParam(required = false) LabTestStatus status,
                                                @RequestParam(required = false) Long patientId,
                                                @RequestParam(defaultValue = "false") boolean mine,
                                                @RequestParam(defaultValue = "false") boolean unreviewed,
                                                @RequestParam(defaultValue = "0") int page,
                                                @RequestParam(defaultValue = "20") int size) {
        Long doctorId = mine && CurrentUser.hasRole("DOCTOR") ? doctorAccess.currentDoctorId().orElse(-1L) : null;
        return service.search(q, status, patientId, doctorId, unreviewed, page, size);
    }

    @GetMapping("/tests/{id}")
    @PreAuthorize("hasAnyRole('ADMIN','LAB_STAFF','DOCTOR','NURSE')")
    public LabTestResponse get(@PathVariable Long id) {
        return service.get(id);
    }

    /** Doctors request tests for themselves; admins must name the requesting doctor via doctorId. */
    @PostMapping("/tests")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR')")
    public List<LabTestResponse> request(@Valid @RequestBody LabRequest req,
                                         @RequestParam(required = false) Long doctorId) {
        Doctor doctor;
        if (CurrentUser.hasRole("DOCTOR")) {
            doctor = doctorService.find(doctorAccess.currentDoctorId()
                    .orElseThrow(() -> new AccessDeniedException("No doctor profile linked to this account")));
        } else {
            if (doctorId == null) {
                throw new IllegalArgumentException("doctorId is required");
            }
            doctor = doctorService.find(doctorId);
        }
        return service.request(req, doctor);
    }

    @PatchMapping("/tests/{id}/collect")
    @PreAuthorize("hasAnyRole('ADMIN','LAB_STAFF','NURSE')")
    public LabTestResponse collect(@PathVariable Long id, @Valid @RequestBody(required = false) SampleRequest req) {
        return service.collectSample(id, req == null ? null : req.sampleId());
    }

    @PatchMapping("/tests/{id}/result")
    @PreAuthorize("hasAnyRole('ADMIN','LAB_STAFF')")
    public LabTestResponse result(@PathVariable Long id, @Valid @RequestBody ResultRequest req) {
        return service.enterResult(id, req);
    }

    /** The ordering doctor marks a completed result as reviewed, with an optional comment. */
    @PatchMapping("/tests/{id}/review")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR')")
    public LabTestResponse review(@PathVariable Long id, @Valid @RequestBody ReviewRequest req) {
        Long doctorId = CurrentUser.hasRole("DOCTOR")
                ? doctorAccess.currentDoctorId().orElseThrow(() -> new AccessDeniedException("No doctor profile linked"))
                : null;
        return service.review(id, req.comment(), doctorId);
    }

    @PatchMapping("/tests/{id}/cancel")
    @PreAuthorize("hasAnyRole('ADMIN','LAB_STAFF','DOCTOR')")
    public LabTestResponse cancel(@PathVariable Long id) {
        return service.cancel(id);
    }
}
