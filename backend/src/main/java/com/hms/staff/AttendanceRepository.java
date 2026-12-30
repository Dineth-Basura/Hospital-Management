package com.hms.staff;

import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

public interface AttendanceRepository extends JpaRepository<Attendance, Long> {

    Optional<Attendance> findByEmployeeIdAndWorkDate(Long employeeId, LocalDate date);

    @EntityGraph(attributePaths = "employee")
    List<Attendance> findByWorkDate(LocalDate date);

    @EntityGraph(attributePaths = "employee")
    List<Attendance> findByEmployeeIdAndWorkDateBetweenOrderByWorkDateDesc(Long employeeId, LocalDate from, LocalDate to);

    @Query("select a.status, count(a) from Attendance a where a.workDate between :from and :to group by a.status")
    List<Object[]> countByStatus(@Param("from") LocalDate from, @Param("to") LocalDate to);

    long countByWorkDateAndStatusIn(LocalDate date, List<Attendance.Status> statuses);
}
