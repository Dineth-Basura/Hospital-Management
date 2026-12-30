package com.hms.emr;

import com.hms.appointment.Appointment;
import com.hms.appointment.AppointmentService;
import com.hms.appointment.AppointmentStatus;
import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.doctor.Doctor;
import com.hms.emr.EmrDtos.*;
import com.hms.lab.LabService;
import com.hms.patient.Patient;
import com.hms.patient.PatientService;
import com.hms.pharmacy.Medicine;
import com.hms.pharmacy.PharmacyService;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

@Service
@RequiredArgsConstructor
public class EmrService {

    private final MedicalRecordRepository records;
    private final PrescriptionRepository prescriptions;
    private final PatientService patientService;
    private final AppointmentService appointmentService;
    private final PharmacyService pharmacyService;
    private final LabService labService;

    @Transactional(readOnly = true)
    public PageResponse<RecordResponse> search(Long patientId, Long doctorId, int page, int size) {
        return PageResponse.of(records.search(patientId, doctorId,
                        Pages.of(page, size, Sort.by(Sort.Direction.DESC, "visitDate", "id"))),
                r -> RecordResponse.from(r, prescriptions.findByMedicalRecordId(r.getId())));
    }

    @Transactional(readOnly = true)
    public RecordResponse get(Long id) {
        MedicalRecord r = find(id);
        return RecordResponse.from(r, prescriptions.findByMedicalRecordId(id));
    }

    /** Records a consultation, with optional prescription and lab requests, in a single transaction. */
    @Transactional
    public RecordResponse create(RecordRequest req, Doctor doctor) {
        Patient patient = patientService.find(req.patientId());
        MedicalRecord r = new MedicalRecord();
        r.setPatient(patient);
        r.setDoctor(doctor);
        if (req.appointmentId() != null) {
            Appointment a = appointmentService.find(req.appointmentId());
            if (!a.getPatient().getId().equals(patient.getId())) {
                throw new BusinessException("Appointment belongs to a different patient");
            }
            if (records.existsByAppointmentId(a.getId())) {
                throw new BusinessException("A medical record already exists for this appointment");
            }
            if (a.getStatus() != AppointmentStatus.SCHEDULED && a.getStatus() != AppointmentStatus.CHECKED_IN
                    && a.getStatus() != AppointmentStatus.COMPLETED) {
                throw new BusinessException("Cannot record a consultation for an appointment that is cancelled or not accepted yet");
            }
            a.setStatus(AppointmentStatus.COMPLETED);
            r.setAppointment(a);
        }
        r.setVisitDate(req.visitDate() == null ? LocalDate.now() : req.visitDate());
        r.setChiefComplaint(req.chiefComplaint());
        r.setSymptoms(req.symptoms());
        r.setDiagnosis(req.diagnosis());
        r.setTreatment(req.treatment());
        r.setNotes(req.notes());
        r.setBloodPressure(StringUtils.hasText(req.bloodPressure()) ? req.bloodPressure() : null);
        r.setPulseRate(req.pulseRate());
        r.setTemperature(req.temperature());
        r.setWeightKg(req.weightKg());
        r.setFollowUpDate(req.followUpDate());
        records.save(r);

        if (req.prescription() != null && !req.prescription().isEmpty()) {
            Prescription rx = new Prescription();
            rx.setPrescriptionNo("RX-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase());
            rx.setMedicalRecord(r);
            rx.setPatient(patient);
            rx.setDoctor(doctor);
            rx.setNotes(req.prescriptionNotes());
            for (PrescriptionItemRequest i : req.prescription()) {
                Medicine m = pharmacyService.find(i.medicineId());
                if (!m.isActive()) {
                    throw new BusinessException(m.getName() + " is not available");
                }
                PrescriptionItem item = new PrescriptionItem();
                item.setMedicine(m);
                item.setDosage(i.dosage());
                item.setFrequency(i.frequency());
                item.setDurationDays(i.durationDays());
                item.setQuantity(i.quantity());
                item.setInstructions(i.instructions());
                rx.addItem(item);
            }
            prescriptions.save(rx);
        }
        if (req.labTestTypeIds() != null && !req.labTestTypeIds().isEmpty()) {
            labService.request(patient, doctor, req.labTestTypeIds(), req.labPriority(), req.chiefComplaint(), r);
        }
        return RecordResponse.from(r, prescriptions.findByMedicalRecordId(r.getId()));
    }

    @Transactional
    public RecordResponse update(Long id, RecordUpdateRequest req, Long doctorId) {
        MedicalRecord r = find(id);
        if (doctorId != null && !r.getDoctor().getId().equals(doctorId)) {
            throw new org.springframework.security.access.AccessDeniedException("Only the authoring doctor can edit this record");
        }
        r.setChiefComplaint(req.chiefComplaint());
        r.setSymptoms(req.symptoms());
        r.setDiagnosis(req.diagnosis());
        r.setTreatment(req.treatment());
        r.setNotes(req.notes());
        r.setBloodPressure(StringUtils.hasText(req.bloodPressure()) ? req.bloodPressure() : null);
        r.setPulseRate(req.pulseRate());
        r.setTemperature(req.temperature());
        r.setWeightKg(req.weightKg());
        r.setFollowUpDate(req.followUpDate());
        r.setEditedAt(java.time.Instant.now());
        return RecordResponse.from(r, prescriptions.findByMedicalRecordId(id));
    }

    @Transactional(readOnly = true)
    public PageResponse<PrescriptionResponse> prescriptions(String q, PrescriptionStatus status, Long patientId,
                                                            int page, int size) {
        return PageResponse.of(prescriptions.search(StringUtils.hasText(q) ? q.trim() : null, status, patientId,
                Pages.of(page, size, Sort.by(Sort.Direction.DESC, "createdAt"))), PrescriptionResponse::from);
    }

    @Transactional(readOnly = true)
    public PrescriptionResponse prescription(Long id) {
        return PrescriptionResponse.from(findRx(id));
    }

    @Transactional
    public PrescriptionResponse cancelPrescription(Long id) {
        Prescription rx = findRx(id);
        if (rx.getStatus() != PrescriptionStatus.PENDING) {
            throw new BusinessException("Only pending prescriptions can be cancelled");
        }
        rx.setStatus(PrescriptionStatus.CANCELLED);
        return PrescriptionResponse.from(rx);
    }

    private Prescription findRx(Long id) {
        return prescriptions.findById(id).orElseThrow(() -> new ResourceNotFoundException("Prescription", id));
    }

    private MedicalRecord find(Long id) {
        return records.findById(id).orElseThrow(() -> new ResourceNotFoundException("Medical record", id));
    }
}
