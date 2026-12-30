package com.hms.patient;

import com.hms.common.dto.PageResponse;
import com.hms.patient.PatientDtos.*;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.nio.charset.StandardCharsets;
import java.util.List;

@RestController
@RequestMapping("/api/patients")
@RequiredArgsConstructor
public class PatientController {

    private final PatientService service;
    private final com.hms.doctor.DoctorAccess doctorAccess;
    private final com.hms.doctor.DoctorPatients doctorPatients;

    /** Documents patients uploaded before their appointment with the signed-in doctor, not opened yet. */
    @GetMapping("/new-uploads")
    @PreAuthorize("hasRole('DOCTOR')")
    public List<PatientUpload> newUploads() {
        return doctorAccess.currentDoctorId().map(service::newUploadsFor).orElse(List.of());
    }

    @GetMapping
    public PageResponse<PatientSummary> search(@RequestParam(required = false) String q,
                                               @RequestParam(required = false) Gender gender,
                                               @RequestParam(defaultValue = "0") int page,
                                               @RequestParam(defaultValue = "20") int size) {
        return service.search(q, gender, page, size);
    }

    @GetMapping("/{id}")
    public PatientResponse get(@PathVariable Long id) {
        return service.get(id);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE')")
    public PatientResponse register(@Valid @RequestBody PatientRequest req) {
        return service.register(req);
    }

    @PutMapping("/{id}")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE','DOCTOR')")
    public PatientResponse update(@PathVariable Long id, @Valid @RequestBody PatientRequest req) {
        return service.update(id, req);
    }

    @GetMapping("/{id}/documents")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE','DOCTOR','LAB_STAFF')")
    public List<DocumentResponse> documents(@PathVariable Long id) {
        doctorPatients.requireMineIfDoctor(id);
        return service.documents(id);
    }

    @PostMapping(path = "/{id}/documents", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE','DOCTOR','LAB_STAFF')")
    public DocumentResponse upload(@PathVariable Long id, @RequestPart("file") MultipartFile file,
                                   @RequestParam(required = false) String category,
                                   @RequestParam(required = false) String description) {
        doctorPatients.requireMineIfDoctor(id);
        return service.upload(id, file, category, description);
    }

    @GetMapping("/{id}/documents/{documentId}")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','NURSE','DOCTOR','LAB_STAFF')")
    public ResponseEntity<byte[]> download(@PathVariable Long id, @PathVariable Long documentId) {
        doctorPatients.requireMineIfDoctor(id);
        PatientService.DocumentContent c = service.download(id, documentId);
        if (com.hms.security.CurrentUser.hasRole("DOCTOR")) {
            service.markSeen(documentId);
        }
        return ResponseEntity.ok()
                .contentType(MediaType.parseMediaType(c.contentType()))
                .header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment()
                        .filename(c.name(), StandardCharsets.UTF_8).build().toString())
                .header("X-Content-Type-Options", "nosniff")
                .body(c.data());
    }
}
