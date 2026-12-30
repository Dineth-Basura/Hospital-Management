package com.hms.patient;

import com.hms.common.crypto.EncryptedStringConverter;
import com.hms.common.entity.BaseEntity;
import jakarta.persistence.*;
import lombok.Getter;
import com.hms.user.User;
import lombok.Setter;

import java.time.LocalDate;
import java.time.Period;

@Getter
@Setter
@Entity
@Table(name = "patients", indexes = {
        @Index(name = "idx_patients_name", columnList = "last_name, first_name"),
        @Index(name = "idx_patients_phone", columnList = "phone")})
public class Patient extends BaseEntity {

    @Column(name = "patient_no", nullable = false, unique = true, length = 20)
    private String patientNo;

    @Column(name = "first_name", nullable = false, length = 60)
    private String firstName;

    @Column(name = "last_name", nullable = false, length = 60)
    private String lastName;

    @Column(name = "date_of_birth", nullable = false)
    private LocalDate dateOfBirth;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private Gender gender;

    @Column(name = "national_id", unique = true, length = 20)
    private String nationalId;

    @Column(nullable = false, length = 30)
    private String phone;

    @Column(length = 120)
    private String email;

    @Column(length = 255)
    private String address;

    @Column(name = "blood_group", length = 5)
    private String bloodGroup;

    @Column(name = "emergency_contact_name", length = 120)
    private String emergencyContactName;

    @Column(name = "emergency_contact_phone", length = 30)
    private String emergencyContactPhone;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(columnDefinition = "TEXT")
    private String allergies;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(name = "chronic_conditions", columnDefinition = "TEXT")
    private String chronicConditions;

    @Column(nullable = false)
    private boolean active = true;

    /** Patient-portal login, set when the patient registers online. */
    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", unique = true, foreignKey = @ForeignKey(name = "fk_patients_user"))
    private User user;

    public String getFullName() {
        return firstName + " " + lastName;
    }

    public int getAge() {
        return Period.between(dateOfBirth, LocalDate.now()).getYears();
    }
}
