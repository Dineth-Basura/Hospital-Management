package com.hms.staff;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDate;
import java.util.List;

public interface LeaveRecordRepository extends JpaRepository<LeaveRecord, Long> {

    @EntityGraph(attributePaths = "employee")
    @Query("""
            select l from LeaveRecord l where (:status is null or l.status = :status)
            and (:employeeId is null or l.employee.id = :employeeId)
            """)
    Page<LeaveRecord> search(@Param("status") LeaveRecord.Status status, @Param("employeeId") Long employeeId,
                             Pageable pageable);

    @Query("""
            select count(l) > 0 from LeaveRecord l where l.employee.id = :employeeId
            and l.status in (com.hms.staff.LeaveRecord.Status.PENDING, com.hms.staff.LeaveRecord.Status.APPROVED)
            and l.startDate <= :end and l.endDate >= :start and (:excludeId is null or l.id <> :excludeId)
            """)
    boolean overlaps(@Param("employeeId") Long employeeId, @Param("start") LocalDate start,
                     @Param("end") LocalDate end, @Param("excludeId") Long excludeId);

    @EntityGraph(attributePaths = "employee")
    @Query("select l from LeaveRecord l where l.status = com.hms.staff.LeaveRecord.Status.APPROVED and l.startDate <= :date and l.endDate >= :date")
    List<LeaveRecord> onLeave(@Param("date") LocalDate date);

    long countByStatus(LeaveRecord.Status status);

    @Query("select l.leaveType, count(l) from LeaveRecord l where l.startDate <= :to and l.endDate >= :from group by l.leaveType")
    List<Object[]> countByType(@Param("from") LocalDate from, @Param("to") LocalDate to);
}
