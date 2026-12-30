package com.hms.doctor;

import com.hms.admission.AdmissionRepository;
import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentStatus;
import com.hms.emr.MedicalRecordRepository;
import com.hms.lab.LabTestRepository;
import com.hms.security.CurrentUser;
import lombok.RequiredArgsConstructor;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/** Which patients belong to a doctor: an appointment, a record, a lab request or an admission links them. */
@Component
@RequiredArgsConstructor
public class DoctorPatients {

    private static final List<AppointmentStatus> LINKING = List.of(AppointmentStatus.PENDING_DOCTOR_APPROVAL,
            AppointmentStatus.SCHEDULED, AppointmentStatus.CHECKED_IN, AppointmentStatus.COMPLETED);

    private final DoctorAccess access;
    private final AppointmentRepository appointments;
    private final MedicalRecordRepository records;
    private final LabTestRepository labTests;
    private final AdmissionRepository admissions;

    @Transactional(readOnly = true)
    public boolean isMine(Long doctorId, Long patientId) {
        return appointments.existsByDoctorIdAndPatientIdAndStatusIn(doctorId, patientId, LINKING)
                || records.existsByDoctorIdAndPatientId(doctorId, patientId)
                || labTests.existsByDoctorIdAndPatientId(doctorId, patientId)
                || admissions.existsByDoctorIdAndPatientId(doctorId, patientId);
    }

    /** Refuses a signed-in doctor who has nothing to do with the patient; other roles pass. */
    public void requireMineIfDoctor(Long patientId) {
        if (CurrentUser.hasRole("DOCTOR")
                && !access.currentDoctorId().map(id -> isMine(id, patientId)).orElse(false)) {
            throw new AccessDeniedException("Not one of your patients");
        }
    }
}
