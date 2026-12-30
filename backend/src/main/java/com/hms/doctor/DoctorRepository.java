package com.hms.doctor;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface DoctorRepository extends JpaRepository<Doctor, Long> {
    Optional<Doctor> findByUserId(Long userId);

    boolean existsByLicenseNoIgnoreCase(String licenseNo);

    @EntityGraph(attributePaths = {"department", "user"})
    @Query("""
            select d from Doctor d where (:departmentId is null or d.department.id = :departmentId)
            and (:activeOnly = false or d.active = true)
            and (:q is null or lower(concat(d.firstName, ' ', d.lastName)) like lower(concat('%', :q, '%'))
                 or lower(d.specialization) like lower(concat('%', :q, '%'))
                 or lower(d.licenseNo) like lower(concat('%', :q, '%')))
            """)
    Page<Doctor> search(@Param("q") String q, @Param("departmentId") Long departmentId,
                        @Param("activeOnly") boolean activeOnly, Pageable pageable);

    @EntityGraph(attributePaths = {"department"})
    List<Doctor> findByActiveTrueOrderByFirstName();

    long countByActiveTrue();

    /** Active doctor logins that have no doctor profile (they would be missing from lists and booking). */
    @Query("""
            select u from User u where u.role.name = com.hms.user.RoleName.DOCTOR
            and u.accountStatus = com.hms.user.AccountStatus.ACTIVE
            and not exists (select d.id from Doctor d where d.user = u)
            order by u.fullName
            """)
    List<com.hms.user.User> findDoctorUsersWithoutProfile();

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select d from Doctor d where d.id = :id")
    Optional<Doctor> findByIdForUpdate(@Param("id") Long id);
}
