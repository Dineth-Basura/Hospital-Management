package com.hms.patient;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;

public interface PatientRepository extends JpaRepository<Patient, Long> {

    @Query("""
            select p from Patient p where (:q is null
                or lower(concat(p.firstName, ' ', p.lastName)) like lower(concat('%', :q, '%'))
                or lower(p.patientNo) like lower(concat('%', :q, '%'))
                or p.phone like concat('%', :q, '%')
                or lower(p.nationalId) like lower(concat('%', :q, '%')))
            and (:gender is null or p.gender = :gender)
            """)
    Page<Patient> search(@Param("q") String q, @Param("gender") Gender gender, Pageable pageable);

    boolean existsByNationalIdIgnoreCase(String nationalId);

    boolean existsByPhone(String phone);

    java.util.Optional<Patient> findByUserId(Long userId);

    @Query("select coalesce(max(p.id), 0) from Patient p")
    long maxId();

    long countByCreatedAtGreaterThanEqual(Instant from);

    java.util.List<Patient> findByCreatedAtGreaterThanEqualAndCreatedAtLessThanOrderByCreatedAtDesc(Instant from, Instant to);
}
