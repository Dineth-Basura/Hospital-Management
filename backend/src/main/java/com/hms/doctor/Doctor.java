package com.hms.doctor;

import com.hms.common.entity.BaseEntity;
import com.hms.department.Department;
import com.hms.user.User;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.math.BigDecimal;

@Getter
@Setter
@Entity
@Table(name = "doctors", indexes = @Index(name = "idx_doctors_department", columnList = "department_id"))
public class Doctor extends BaseEntity {

    @Column(name = "first_name", nullable = false, length = 60)
    private String firstName;

    @Column(name = "last_name", nullable = false, length = 60)
    private String lastName;

    @Column(nullable = false, length = 100)
    private String specialization;

    @Column(length = 150)
    private String qualifications;

    @Column(name = "license_no", nullable = false, unique = true, length = 40)
    private String licenseNo;

    @Column(length = 30)
    private String phone;

    @Column(length = 120)
    private String email;

    @Column(name = "consultation_fee", nullable = false, precision = 12, scale = 2)
    private BigDecimal consultationFee;

    @Column(name = "experience_years")
    private Integer experienceYears;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "department_id", foreignKey = @ForeignKey(name = "fk_doctors_department"))
    private Department department;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", unique = true, foreignKey = @ForeignKey(name = "fk_doctors_user"))
    private User user;

    @Column(nullable = false)
    private boolean active = true;

    /** When true, appointments booked by reception also wait for this doctor to accept them. */
    @Column(name = "require_approval", nullable = false, columnDefinition = "bit(1) not null default 0")
    private boolean requireApproval;

    public String getFullName() {
        return "Dr. " + firstName + " " + lastName;
    }
}
