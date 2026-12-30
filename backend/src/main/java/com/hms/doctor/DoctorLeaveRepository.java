package com.hms.doctor;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDate;
import java.util.List;

public interface DoctorLeaveRepository extends JpaRepository<DoctorLeave, Long> {

    /** Leaves of the doctor that overlap the date range [from, to]. */
    @Query("""
            select l from DoctorLeave l where l.doctor.id = :doctorId and l.startDate <= :to and l.endDate >= :from
            order by l.startDate, l.startTime
            """)
    List<DoctorLeave> findOverlapping(@Param("doctorId") Long doctorId, @Param("from") LocalDate from,
                                      @Param("to") LocalDate to);

    /** Current and future leaves, for the doctor's list. */
    List<DoctorLeave> findByDoctorIdAndEndDateGreaterThanEqualOrderByStartDateAscStartTimeAsc(Long doctorId, LocalDate from);
}
