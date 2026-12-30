package com.hms.appointment;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDate;
import java.util.Collection;
import java.util.List;

public interface AppointmentRepository extends JpaRepository<Appointment, Long> {

    List<Appointment> findByDoctorIdAndAppointmentDateAndStatusNotIn(Long doctorId, LocalDate date,
                                                                     Collection<AppointmentStatus> statuses);

    List<Appointment> findByPatientIdAndAppointmentDateAndStatusNotIn(Long patientId, LocalDate date,
                                                                      Collection<AppointmentStatus> statuses);

    @EntityGraph(attributePaths = {"patient", "doctor", "doctor.department"})
    @Query("""
            select a from Appointment a where (:doctorId is null or a.doctor.id = :doctorId)
            and (:patientId is null or a.patient.id = :patientId)
            and (:status is null or a.status = :status)
            and (:includePending = true or :status is not null or a.status <> com.hms.appointment.AppointmentStatus.PENDING_PAYMENT)
            and (:from is null or a.appointmentDate >= :from) and (:to is null or a.appointmentDate <= :to)
            and (:q is null or lower(concat(a.patient.firstName, ' ', a.patient.lastName)) like lower(concat('%', :q, '%'))
                 or lower(a.patient.patientNo) like lower(concat('%', :q, '%'))
                 or lower(a.appointmentNo) like lower(concat('%', :q, '%')))
            """)
    Page<Appointment> search(@Param("q") String q, @Param("doctorId") Long doctorId, @Param("patientId") Long patientId,
                             @Param("status") AppointmentStatus status, @Param("from") LocalDate from,
                             @Param("to") LocalDate to, @Param("includePending") boolean includePending,
                             Pageable pageable);

    @EntityGraph(attributePaths = {"patient", "doctor"})
    List<Appointment> findByPatientIdOrderByAppointmentDateDescStartTimeDesc(Long patientId);

    @EntityGraph(attributePaths = {"doctor"})
    List<Appointment> findByPatientIdAndStatusAndBilledFalse(Long patientId, AppointmentStatus status);



    long countByAppointmentDateAndStatusIn(LocalDate date, Collection<AppointmentStatus> statuses);

    long countByAppointmentDateAndDoctorIdAndStatusIn(LocalDate date, Long doctorId, Collection<AppointmentStatus> statuses);


    long countByAppointmentDateAndDoctorIdAndStatus(LocalDate date, Long doctorId, AppointmentStatus status);

    long countByAppointmentDateAndStatus(LocalDate date, AppointmentStatus status);

    @Query("select a.status, count(a) from Appointment a where a.appointmentDate between :from and :to group by a.status")
    List<Object[]> countByStatus(@Param("from") LocalDate from, @Param("to") LocalDate to);

    @Query("""
            select concat('Dr. ', a.doctor.firstName, ' ', a.doctor.lastName), count(a) from Appointment a
            where a.appointmentDate between :from and :to group by a.doctor.id, a.doctor.firstName, a.doctor.lastName
            order by count(a) desc
            """)
    List<Object[]> countByDoctor(@Param("from") LocalDate from, @Param("to") LocalDate to);

    @Query("select a.appointmentDate, count(a) from Appointment a where a.appointmentDate between :from and :to group by a.appointmentDate order by a.appointmentDate")
    List<Object[]> countByDate(@Param("from") LocalDate from, @Param("to") LocalDate to);

    /** Patients with a completed consultation that has not been invoiced yet. */
    @Query("select distinct a.patient.id from Appointment a where a.status = com.hms.appointment.AppointmentStatus.COMPLETED and a.billed = false")
    List<Long> findUnbilledPatientIds();

    List<Appointment> findByDoctorIdAndStatusAndAppointmentDateBetweenOrderByAppointmentDateAscStartTimeAsc(
            Long doctorId, AppointmentStatus status, LocalDate from, LocalDate to);

    List<Appointment> findByStatusAndNeedsRescheduleTrueOrderByAppointmentDateAscStartTimeAsc(AppointmentStatus status);

    long countByStatusAndNeedsRescheduleTrue(AppointmentStatus status);

    List<Appointment> findByStatus(AppointmentStatus status);

    long countByStatusAndDoctorId(AppointmentStatus status, Long doctorId);

    /** Booking requests the doctor has not answered in time, or whose time has already come. */
    @EntityGraph(attributePaths = {"patient", "doctor", "doctor.department"})
    @Query("""
            select a from Appointment a where a.status = com.hms.appointment.AppointmentStatus.PENDING_DOCTOR_APPROVAL
            and (a.approvalRequestedAt < :before or a.appointmentDate < :today
                 or (a.appointmentDate = :today and a.startTime <= :now))
            order by a.appointmentDate, a.startTime
            """)
    List<Appointment> findOverdueRequests(@Param("before") java.time.Instant before, @Param("today") LocalDate today,
                                          @Param("now") java.time.LocalTime now);

    /** Whether the doctor has (or had) an appointment with the patient. */
    boolean existsByDoctorIdAndPatientIdAndStatusIn(Long doctorId, Long patientId, Collection<AppointmentStatus> statuses);

    @Query("""
            select dep.name, count(a) from Appointment a join a.doctor d left join d.department dep
            where a.appointmentDate between :from and :to
            and a.status <> com.hms.appointment.AppointmentStatus.PENDING_PAYMENT
            group by dep.name order by count(a) desc
            """)
    List<Object[]> countByDepartment(@Param("from") LocalDate from, @Param("to") LocalDate to);
}
