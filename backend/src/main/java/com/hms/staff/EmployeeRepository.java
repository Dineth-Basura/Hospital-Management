package com.hms.staff;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface EmployeeRepository extends JpaRepository<Employee, Long> {

    @EntityGraph(attributePaths = {"department", "user"})
    @Query("""
            select e from Employee e where (:departmentId is null or e.department.id = :departmentId)
            and (:staffType is null or e.staffType = :staffType)
            and (:q is null or lower(concat(e.firstName, ' ', e.lastName)) like lower(concat('%', :q, '%'))
                 or lower(e.employeeNo) like lower(concat('%', :q, '%'))
                 or lower(e.designation) like lower(concat('%', :q, '%')))
            """)
    Page<Employee> search(@Param("q") String q, @Param("departmentId") Long departmentId,
                          @Param("staffType") StaffType staffType, Pageable pageable);

    @EntityGraph(attributePaths = {"department"})
    List<Employee> findByActiveTrueOrderByFirstName();

    Optional<Employee> findByUserId(Long userId);

    boolean existsByNationalIdIgnoreCase(String nationalId);

    long countByActiveTrue();

    @Query("select e.staffType, count(e) from Employee e where e.active = true group by e.staffType")
    List<Object[]> countByType();

    @Query("select coalesce(e.department.name, 'Unassigned'), count(e) from Employee e left join e.department where e.active = true group by e.department.name")
    List<Object[]> countByDepartment();
}
