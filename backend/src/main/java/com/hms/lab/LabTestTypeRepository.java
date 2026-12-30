package com.hms.lab;

import org.springframework.data.jpa.repository.JpaRepository;

public interface LabTestTypeRepository extends JpaRepository<LabTestType, Long> {
    boolean existsByCodeIgnoreCase(String code);
}
