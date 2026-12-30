package com.hms.admission;

import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.department.DepartmentRepository;
import com.hms.doctor.Doctor;
import com.hms.doctor.DoctorAccess;
import com.hms.doctor.DoctorService;
import com.hms.patient.PatientService;
import com.hms.security.CurrentUser;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

@RestController
@RequestMapping("/api/admissions")
@RequiredArgsConstructor
@PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE','RECEPTIONIST')")
public class AdmissionController {

    private final AdmissionRepository admissions;
    private final PatientService patientService;
    private final DoctorService doctorService;
    private final DepartmentRepository departments;
    private final DoctorAccess doctorAccess;

    public record AdmitRequest(@NotNull Long patientId, @NotNull Long doctorId, Long departmentId,
                               @NotBlank @Size(max = 60) String ward, @NotBlank @Size(max = 20) String bedNo,
                               @NotBlank @Size(max = 2000) String reason,
                               @NotNull @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal dailyRate) {
    }

    public record TransferRequest(@NotBlank @Size(max = 60) String ward, @NotBlank @Size(max = 20) String bedNo) {
    }

    public record DischargeRequest(@NotBlank @Size(max = 4000) String summary) {
    }

    public record AdmissionResponse(Long id, String admissionNo, Long patientId, String patientNo, String patientName,
                                    Long doctorId, String doctorName, Long departmentId, String departmentName,
                                    String ward, String bedNo, Instant admittedAt, Instant dischargedAt,
                                    String reason, String dischargeSummary, AdmissionStatus status,
                                    BigDecimal dailyRate, long days, boolean billed) {
        public static AdmissionResponse from(Admission a) {
            return new AdmissionResponse(a.getId(), a.getAdmissionNo(), a.getPatient().getId(),
                    a.getPatient().getPatientNo(), a.getPatient().getFullName(), a.getDoctor().getId(),
                    a.getDoctor().getFullName(), a.getDepartment() == null ? null : a.getDepartment().getId(),
                    a.getDepartment() == null ? null : a.getDepartment().getName(), a.getWard(), a.getBedNo(),
                    a.getAdmittedAt(), a.getDischargedAt(), a.getReason(), a.getDischargeSummary(), a.getStatus(),
                    a.getDailyRate(), a.chargeableDays(), a.isBilled());
        }
    }

    @GetMapping
    @Transactional(readOnly = true)
    public PageResponse<AdmissionResponse> search(@RequestParam(required = false) String q,
                                                  @RequestParam(required = false) AdmissionStatus status,
                                                  @RequestParam(defaultValue = "false") boolean mine,
                                                  @RequestParam(defaultValue = "0") int page,
                                                  @RequestParam(defaultValue = "20") int size) {
        Long doctorId = mine && CurrentUser.hasRole("DOCTOR") ? doctorAccess.currentDoctorId().orElse(-1L) : null;
        return PageResponse.of(admissions.search(StringUtils.hasText(q) ? q.trim() : null, status, doctorId,
                Pages.of(page, size, Sort.by(Sort.Direction.DESC, "admittedAt"))), AdmissionResponse::from);
    }

    @GetMapping("/{id}")
    @Transactional(readOnly = true)
    public AdmissionResponse get(@PathVariable Long id) {
        return AdmissionResponse.from(find(id));
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public AdmissionResponse admit(@Valid @RequestBody AdmitRequest req) {
        var patient = patientService.find(req.patientId());
        if (admissions.existsByPatientIdAndStatus(patient.getId(), AdmissionStatus.ADMITTED)) {
            throw new BusinessException("Patient is already admitted");
        }
        ensureBedFree(req.ward(), req.bedNo());
        Doctor doctor = doctorService.find(req.doctorId());
        Admission a = new Admission();
        a.setAdmissionNo("AD-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase());
        a.setPatient(patient);
        a.setDoctor(doctor);
        a.setDepartment(req.departmentId() != null
                ? departments.findById(req.departmentId()).orElseThrow(() -> new ResourceNotFoundException("Department", req.departmentId()))
                : doctor.getDepartment());
        a.setWard(req.ward().trim());
        a.setBedNo(req.bedNo().trim().toUpperCase());
        a.setReason(req.reason());
        a.setDailyRate(req.dailyRate());
        a.setAdmittedAt(Instant.now());
        return AdmissionResponse.from(admissions.save(a));
    }

    @PatchMapping("/{id}/transfer")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE')")
    @Transactional
    public AdmissionResponse transfer(@PathVariable Long id, @Valid @RequestBody TransferRequest req) {
        Admission a = active(id);
        ensureBedFree(req.ward(), req.bedNo());
        a.setWard(req.ward().trim());
        a.setBedNo(req.bedNo().trim().toUpperCase());
        return AdmissionResponse.from(a);
    }

    @PatchMapping("/{id}/discharge")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE')")
    @Transactional
    public AdmissionResponse discharge(@PathVariable Long id, @Valid @RequestBody DischargeRequest req) {
        Admission a = active(id);
        a.setStatus(AdmissionStatus.DISCHARGED);
        a.setDischargedAt(Instant.now());
        a.setDischargeSummary(req.summary());
        return AdmissionResponse.from(a);
    }

    private Admission active(Long id) {
        Admission a = find(id);
        if (a.getStatus() != AdmissionStatus.ADMITTED) {
            throw new BusinessException("Patient has already been discharged");
        }
        return a;
    }

    private void ensureBedFree(String ward, String bed) {
        if (admissions.existsByWardIgnoreCaseAndBedNoIgnoreCaseAndStatus(ward.trim(), bed.trim(), AdmissionStatus.ADMITTED)) {
            throw new BusinessException("Bed " + bed + " in " + ward + " is occupied");
        }
    }

    private Admission find(Long id) {
        return admissions.findById(id).orElseThrow(() -> new ResourceNotFoundException("Admission", id));
    }
}
