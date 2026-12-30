package com.hms.emr;

import com.hms.common.dto.PageResponse;
import com.hms.doctor.Doctor;
import com.hms.doctor.DoctorAccess;
import com.hms.doctor.DoctorService;
import com.hms.emr.EmrDtos.*;
import com.hms.pharmacy.PharmacyDtos.DispenseRequest;
import com.hms.pharmacy.PharmacyService;
import com.hms.security.CurrentUser;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

@RestController
@RequiredArgsConstructor
public class EmrController {

    private final EmrService service;
    private final DoctorAccess doctorAccess;
    private final DoctorService doctorService;
    private final PharmacyService pharmacyService;

    @GetMapping("/api/medical-records")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE')")
    public PageResponse<RecordResponse> search(@RequestParam(required = false) Long patientId,
                                               @RequestParam(defaultValue = "false") boolean mine,
                                               @RequestParam(defaultValue = "0") int page,
                                               @RequestParam(defaultValue = "20") int size) {
        Long doctorId = mine && CurrentUser.hasRole("DOCTOR") ? doctorAccess.currentDoctorId().orElse(-1L) : null;
        return service.search(patientId, doctorId, page, size);
    }

    @GetMapping("/api/medical-records/{id}")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE')")
    public RecordResponse get(@PathVariable Long id) {
        return service.get(id);
    }

    @PostMapping("/api/medical-records")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('DOCTOR')")
    public RecordResponse create(@Valid @RequestBody RecordRequest req) {
        Doctor doctor = doctorService.find(doctorAccess.currentDoctorId()
                .orElseThrow(() -> new AccessDeniedException("No doctor profile linked to this account")));
        return service.create(req, doctor);
    }

    @PutMapping("/api/medical-records/{id}")
    @PreAuthorize("hasRole('DOCTOR')")
    public RecordResponse update(@PathVariable Long id, @Valid @RequestBody RecordUpdateRequest req) {
        return service.update(id, req, doctorAccess.currentDoctorId().orElse(-1L));
    }

    @GetMapping("/api/prescriptions")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE','PHARMACIST')")
    public PageResponse<PrescriptionResponse> prescriptions(@RequestParam(required = false) String q,
                                                            @RequestParam(required = false) PrescriptionStatus status,
                                                            @RequestParam(required = false) Long patientId,
                                                            @RequestParam(defaultValue = "0") int page,
                                                            @RequestParam(defaultValue = "20") int size) {
        return service.prescriptions(q, status, patientId, page, size);
    }

    @GetMapping("/api/prescriptions/{id}")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE','PHARMACIST')")
    public PrescriptionResponse prescription(@PathVariable Long id) {
        return service.prescription(id);
    }

    @PostMapping("/api/prescriptions/{id}/dispense")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    @Transactional
    public PrescriptionResponse dispense(@PathVariable Long id, @Valid @RequestBody DispenseRequest req) {
        return PrescriptionResponse.from(pharmacyService.dispense(id, req));
    }

    @PatchMapping("/api/prescriptions/{id}/cancel")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','PHARMACIST')")
    public PrescriptionResponse cancel(@PathVariable Long id) {
        return service.cancelPrescription(id);
    }
}
