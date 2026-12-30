package com.hms.patient;

import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.common.storage.SecureFileStore;
import com.hms.patient.PatientDtos.*;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;
import org.springframework.web.multipart.MultipartFile;

import java.util.List;
import java.util.UUID;

@Service
@RequiredArgsConstructor
public class PatientService {

    private final PatientRepository patients;
    private final PatientDocumentRepository documents;
    private final SecureFileStore files;

    @Transactional(readOnly = true)
    public PageResponse<PatientSummary> search(String q, Gender gender, int page, int size) {
        return PageResponse.of(patients.search(StringUtils.hasText(q) ? q.trim() : null, gender,
                Pages.of(page, size, Sort.by(Sort.Direction.DESC, "createdAt"))), PatientSummary::from);
    }

    @Transactional(readOnly = true)
    public PatientResponse get(Long id) {
        return PatientResponse.from(find(id));
    }

    @Transactional
    public PatientResponse register(PatientRequest req) {
        return PatientResponse.from(create(req));
    }

    /** Registers a patient with the normal PT- numbering and returns the saved entity. */
    @Transactional
    public Patient create(PatientRequest req) {
        if (StringUtils.hasText(req.nationalId()) && patients.existsByNationalIdIgnoreCase(req.nationalId().trim())) {
            throw new BusinessException("A patient with this national ID is already registered");
        }
        Patient p = new Patient();
        apply(p, req);
        p.setPatientNo("TMP-" + UUID.randomUUID().toString().substring(0, 12));
        patients.saveAndFlush(p);
        p.setPatientNo(String.format("PT-%06d", p.getId()));
        return p;
    }

    @Transactional
    public PatientResponse update(Long id, PatientRequest req) {
        Patient p = find(id);
        String nid = StringUtils.hasText(req.nationalId()) ? req.nationalId().trim() : null;
        if (nid != null && !nid.equalsIgnoreCase(p.getNationalId()) && patients.existsByNationalIdIgnoreCase(nid)) {
            throw new BusinessException("A patient with this national ID is already registered");
        }
        apply(p, req);
        return PatientResponse.from(p);
    }

    @Transactional(readOnly = true)
    public List<DocumentResponse> documents(Long patientId) {
        find(patientId);
        return documents.findByPatientIdOrderByCreatedAtDesc(patientId).stream().map(DocumentResponse::from).toList();
    }

    @Transactional
    public DocumentResponse upload(Long patientId, MultipartFile file, String category, String description) {
        return upload(patientId, file, category, description, false);
    }

    @Transactional
    public DocumentResponse upload(Long patientId, MultipartFile file, String category, String description,
                                   boolean byPatient) {
        Patient patient = find(patientId);
        SecureFileStore.Checked checked = SecureFileStore.check(file);
        String stored = files.save(folder(patientId), checked.data());
        PatientDocument doc = new PatientDocument();
        doc.setPatient(patient);
        doc.setOriginalName(checked.name());
        doc.setStoredName(stored);
        doc.setContentType(checked.contentType());
        doc.setSizeBytes(file.getSize());
        doc.setCategory(StringUtils.hasText(category) ? category.trim() : "General");
        doc.setDescription(StringUtils.hasText(description) ? description.trim() : null);
        doc.setUploadedByPatient(byPatient);
        return DocumentResponse.from(documents.save(doc));
    }

    /** Deletes the record and its encrypted file. With onlyPatientUploads, staff-added documents are refused. */
    @Transactional
    public void deleteDocument(Long patientId, Long documentId, boolean onlyPatientUploads) {
        PatientDocument doc = documents.findById(documentId)
                .filter(d -> d.getPatient().getId().equals(patientId))
                .orElseThrow(() -> new ResourceNotFoundException("Document", documentId));
        if (onlyPatientUploads && !doc.isUploadedByPatient()) {
            throw new org.springframework.security.access.AccessDeniedException(
                    "Documents added by hospital staff cannot be deleted from the portal");
        }
        documents.delete(doc);
        files.delete(folder(patientId), doc.getStoredName());
    }

    public record DocumentContent(String name, String contentType, byte[] data) {
    }

    @Transactional(readOnly = true)
    public DocumentContent download(Long patientId, Long documentId) {
        PatientDocument doc = documents.findById(documentId)
                .filter(d -> d.getPatient().getId().equals(patientId))
                .orElseThrow(() -> new ResourceNotFoundException("Document", documentId));
        return new DocumentContent(doc.getOriginalName(), doc.getContentType(),
                files.read(folder(patientId), doc.getStoredName(), "Document file", documentId));
    }

    /** A doctor opened the document, so it is no longer new. */
    @Transactional
    public void markSeen(Long documentId) {
        documents.findById(documentId).filter(d -> d.isUploadedByPatient() && d.getSeenAt() == null)
                .ifPresent(d -> d.setSeenAt(java.time.Instant.now()));
    }

    @Transactional(readOnly = true)
    public List<PatientUpload> newUploadsFor(Long doctorId) {
        return documents.findNewForDoctor(doctorId, java.time.Instant.now().minus(java.time.Duration.ofDays(60)),
                java.time.LocalDate.now()).stream().map(PatientUpload::from).toList();
    }

    public Patient find(Long id) {
        return patients.findById(id).orElseThrow(() -> new ResourceNotFoundException("Patient", id));
    }

    private static String folder(Long patientId) {
        return "patient-documents/" + patientId;
    }

    private void apply(Patient p, PatientRequest req) {
        p.setFirstName(req.firstName().trim());
        p.setLastName(req.lastName().trim());
        p.setDateOfBirth(req.dateOfBirth());
        p.setGender(req.gender());
        p.setNationalId(StringUtils.hasText(req.nationalId()) ? req.nationalId().trim().toUpperCase() : null);
        p.setPhone(req.phone().trim());
        p.setEmail(StringUtils.hasText(req.email()) ? req.email().trim() : null);
        p.setAddress(req.address());
        p.setBloodGroup(StringUtils.hasText(req.bloodGroup()) ? req.bloodGroup() : null);
        p.setEmergencyContactName(req.emergencyContactName());
        p.setEmergencyContactPhone(req.emergencyContactPhone());
        p.setAllergies(req.allergies());
        p.setChronicConditions(req.chronicConditions());
    }
}
