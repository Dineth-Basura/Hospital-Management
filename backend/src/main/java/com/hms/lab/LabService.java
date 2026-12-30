package com.hms.lab;

import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.doctor.Doctor;
import com.hms.emr.MedicalRecord;
import com.hms.lab.LabDtos.*;
import com.hms.patient.Patient;
import com.hms.patient.PatientService;
import com.hms.security.CurrentUser;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

@Service
@RequiredArgsConstructor
public class LabService {

    private final LabTestRepository tests;
    private final LabTestTypeRepository types;
    private final PatientService patientService;
    private final com.hms.emr.MedicalRecordRepository records;
    private final com.hms.user.UserRepository users;

    @Transactional(readOnly = true)
    public List<TestTypeResponse> listTypes() {
        return types.findAll(Sort.by("category", "name")).stream().map(TestTypeResponse::from).toList();
    }

    @Transactional
    public TestTypeResponse createType(TestTypeRequest req) {
        if (types.existsByCodeIgnoreCase(req.code().trim())) {
            throw new BusinessException("Test code already exists");
        }
        LabTestType t = new LabTestType();
        applyType(t, req);
        return TestTypeResponse.from(types.save(t));
    }

    @Transactional
    public TestTypeResponse updateType(Long id, TestTypeRequest req) {
        LabTestType t = types.findById(id).orElseThrow(() -> new ResourceNotFoundException("Lab test type", id));
        if (!t.getCode().equalsIgnoreCase(req.code().trim()) && types.existsByCodeIgnoreCase(req.code().trim())) {
            throw new BusinessException("Test code already exists");
        }
        applyType(t, req);
        return TestTypeResponse.from(t);
    }

    @Transactional(readOnly = true)
    public PageResponse<LabTestResponse> search(String q, LabTestStatus status, Long patientId, Long doctorId,
                                                int page, int size) {
        return search(q, status, patientId, doctorId, false, page, size);
    }

    @Transactional(readOnly = true)
    public PageResponse<LabTestResponse> search(String q, LabTestStatus status, Long patientId, Long doctorId,
                                                boolean unreviewed, int page, int size) {
        // Open work (waiting for a sample or a result) is a queue: urgent first, then oldest first. History is newest first.
        boolean queue = status == LabTestStatus.REQUESTED || status == LabTestStatus.SAMPLE_COLLECTED;
        Sort sort = queue
                ? Sort.by(Sort.Order.desc("priority"), Sort.Order.asc("createdAt")) // URGENT sorts after ROUTINE
                : Sort.by(Sort.Direction.DESC, "createdAt");
        if (unreviewed) {
            sort = Sort.by(Sort.Order.desc("abnormal"), Sort.Order.desc("completedAt"));
        }
        return PageResponse.of(tests.search(StringUtils.hasText(q) ? q.trim() : null, status, patientId, doctorId,
                unreviewed, Pages.of(page, size, sort)), LabTestResponse::from);
    }

    @Transactional(readOnly = true)
    public LabTestResponse get(Long id) {
        return LabTestResponse.from(find(id));
    }

    @Transactional
    public List<LabTest> request(Patient patient, Doctor doctor, List<Long> typeIds, LabTest.Priority priority,
                                 String notes, MedicalRecord record) {
        List<LabTest> created = new ArrayList<>();
        for (Long typeId : typeIds.stream().distinct().toList()) {
            LabTestType type = types.findById(typeId).orElseThrow(() -> new ResourceNotFoundException("Lab test type", typeId));
            if (!type.isActive()) {
                throw new BusinessException(type.getName() + " is not currently offered");
            }
            LabTest t = new LabTest();
            t.setRequestNo("LB-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase());
            t.setPatient(patient);
            t.setDoctor(doctor);
            t.setTestType(type);
            t.setMedicalRecord(record);
            t.setPriority(priority == null ? LabTest.Priority.ROUTINE : priority);
            t.setClinicalNotes(notes);
            t.setPrice(type.getPrice());
            created.add(tests.save(t));
        }
        return created;
    }

    @Transactional
    public List<LabTestResponse> request(LabRequest req, Doctor doctor) {
        Patient patient = patientService.find(req.patientId());
        MedicalRecord record = null;
        if (req.medicalRecordId() != null) {
            record = records.findById(req.medicalRecordId())
                    .orElseThrow(() -> new ResourceNotFoundException("Medical record", req.medicalRecordId()));
            if (!record.getPatient().getId().equals(patient.getId())) {
                throw new BusinessException("That visit belongs to a different patient");
            }
        }
        return request(patient, doctor, req.testTypeIds(), req.priority(), req.clinicalNotes(), record).stream()
                .map(LabTestResponse::from).toList();
    }

    @Transactional
    public LabTestResponse collectSample(Long id, String sampleId) {
        LabTest t = find(id);
        if (t.getStatus() != LabTestStatus.REQUESTED) {
            throw new BusinessException("Sample can only be collected for requested tests");
        }
        t.setStatus(LabTestStatus.SAMPLE_COLLECTED);
        t.setSampleId(StringUtils.hasText(sampleId) ? sampleId.trim() : "S-" + t.getRequestNo().substring(3));
        t.setSampleCollectedAt(Instant.now());
        t.setSampleCollectedBy(currentName());
        return LabTestResponse.from(t);
    }

    @Transactional
    public LabTestResponse enterResult(Long id, ResultRequest req) {
        LabTest t = find(id);
        if (t.getStatus() != LabTestStatus.SAMPLE_COLLECTED && t.getStatus() != LabTestStatus.COMPLETED) {
            throw new BusinessException("Collect the sample before entering results");
        }
        t.setResultValue(req.resultValue());
        t.setResultNotes(req.resultNotes());
        t.setAbnormal(req.abnormal());
        t.setStatus(LabTestStatus.COMPLETED);
        t.setCompletedAt(Instant.now());
        t.setPerformedBy(currentName());
        // A corrected result has to be looked at again by the ordering doctor.
        t.setReviewedAt(null);
        t.setReviewedBy(null);
        return LabTestResponse.from(t);
    }

    /** The ordering doctor (or an admin) confirms they have seen the result, optionally with an interpretation. */
    @Transactional
    public LabTestResponse review(Long id, String comment, Long doctorId) {
        LabTest t = find(id);
        if (doctorId != null && !t.getDoctor().getId().equals(doctorId)) {
            throw new org.springframework.security.access.AccessDeniedException("Only the ordering doctor can review this result");
        }
        if (t.getStatus() != LabTestStatus.COMPLETED) {
            throw new BusinessException("Only completed results can be reviewed");
        }
        t.setDoctorComment(StringUtils.hasText(comment) ? comment.trim() : null);
        t.setReviewedAt(Instant.now());
        t.setReviewedBy(currentName());
        return LabTestResponse.from(t);
    }

    /** Display name of the signed-in user for reports (falls back to the username). */
    private String currentName() {
        String username = CurrentUser.username().orElse(null);
        if (username == null) {
            return null;
        }
        return users.findByUsernameIgnoreCase(username).map(com.hms.user.User::getFullName).orElse(username);
    }

    @Transactional
    public LabTestResponse cancel(Long id) {
        LabTest t = find(id);
        if (t.getStatus() == LabTestStatus.COMPLETED || t.isBilled()) {
            throw new BusinessException("Completed or billed tests cannot be cancelled");
        }
        t.setStatus(LabTestStatus.CANCELLED);
        return LabTestResponse.from(t);
    }

    public LabTest find(Long id) {
        return tests.findById(id).orElseThrow(() -> new ResourceNotFoundException("Lab test", id));
    }

    private void applyType(LabTestType t, TestTypeRequest req) {
        t.setCode(req.code().trim().toUpperCase());
        t.setName(req.name().trim());
        t.setCategory(req.category());
        t.setSampleType(req.sampleType());
        t.setNormalRange(req.normalRange());
        t.setUnit(req.unit());
        t.setPrice(req.price());
        t.setTurnaroundHours(req.turnaroundHours());
        t.setActive(req.active() == null || req.active());
    }
}
