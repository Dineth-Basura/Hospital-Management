package com.hms.patient;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface PatientDocumentRepository extends JpaRepository<PatientDocument, Long> {
    List<PatientDocument> findByPatientIdOrderByCreatedAtDesc(Long patientId);

    /** Documents uploaded by patients this doctor is about to see (or is seeing) that no doctor has opened yet. */
    @org.springframework.data.jpa.repository.EntityGraph(attributePaths = "patient")
    @org.springframework.data.jpa.repository.Query("""
            select d from PatientDocument d where d.uploadedByPatient = true and d.seenAt is null and d.createdAt >= :since
            and exists (select a.id from Appointment a where a.patient = d.patient and a.doctor.id = :doctorId
                and a.status in (com.hms.appointment.AppointmentStatus.PENDING_DOCTOR_APPROVAL,
                                 com.hms.appointment.AppointmentStatus.SCHEDULED,
                                 com.hms.appointment.AppointmentStatus.CHECKED_IN)
                and a.appointmentDate >= :today)
            order by d.createdAt desc
            """)
    List<PatientDocument> findNewForDoctor(@org.springframework.data.repository.query.Param("doctorId") Long doctorId,
                                           @org.springframework.data.repository.query.Param("since") java.time.Instant since,
                                           @org.springframework.data.repository.query.Param("today") java.time.LocalDate today);
}
