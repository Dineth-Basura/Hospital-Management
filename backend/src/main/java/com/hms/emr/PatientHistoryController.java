package com.hms.emr;

import com.hms.admission.AdmissionController.AdmissionResponse;
import com.hms.admission.AdmissionRepository;
import com.hms.appointment.AppointmentDtos.AppointmentResponse;
import com.hms.appointment.AppointmentRepository;
import com.hms.emr.EmrDtos.RecordResponse;
import com.hms.lab.LabDtos.LabTestResponse;
import com.hms.lab.LabTestRepository;
import com.hms.patient.PatientDtos.PatientResponse;
import com.hms.patient.PatientService;
import lombok.RequiredArgsConstructor;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/** Complete medical history of a patient (clinical roles only). */
@RestController
@RequiredArgsConstructor
public class PatientHistoryController {

    private final PatientService patientService;
    private final MedicalRecordRepository records;
    private final PrescriptionRepository prescriptions;
    private final LabTestRepository labTests;
    private final AdmissionRepository admissions;
    private final AppointmentRepository appointments;

    public record PatientHistory(PatientResponse patient, List<RecordResponse> records, List<LabTestResponse> labTests,
                                 List<AdmissionResponse> admissions, List<AppointmentResponse> appointments) {
    }

    @GetMapping("/api/patients/{id}/history")
    @PreAuthorize("hasAnyRole('ADMIN','DOCTOR','NURSE')")
    @Transactional(readOnly = true)
    public PatientHistory history(@PathVariable Long id) {
        var patient = PatientResponse.from(patientService.find(id));
        return new PatientHistory(patient,
                records.findByPatientIdOrderByVisitDateDescIdDesc(id).stream()
                        .map(r -> RecordResponse.from(r, prescriptions.findByMedicalRecordId(r.getId()))).toList(),
                labTests.findByPatientIdOrderByCreatedAtDesc(id).stream().map(LabTestResponse::from).toList(),
                admissions.findByPatientIdOrderByAdmittedAtDesc(id).stream().map(AdmissionResponse::from).toList(),
                appointments.findByPatientIdOrderByAppointmentDateDescStartTimeDesc(id).stream()
                        .map(AppointmentResponse::from).toList());
    }
}
