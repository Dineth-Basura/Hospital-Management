package com.hms.registration;

import com.hms.audit.AuditService;
import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.doctor.Doctor;
import com.hms.doctor.DoctorRepository;
import com.hms.google.GoogleDtos.GoogleRegisterRequest;
import com.hms.google.GoogleTokenVerifier.GoogleIdentity;
import com.hms.patient.Gender;
import com.hms.patient.Patient;
import com.hms.patient.PatientDtos.PatientRequest;
import com.hms.patient.PatientRepository;
import com.hms.patient.PatientService;
import com.hms.registration.RegistrationDtos.*;
import com.hms.user.*;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.Instant;
import java.time.LocalDate;

/**
 * Staff self-registration (admin approval required) and patient-portal self-registration.
 * Kept in its own package so the feature can be switched off or removed without touching user management.
 */
@Service
@RequiredArgsConstructor
public class RegistrationService {

    private final UserRepository users;
    private final UserService userService;
    private final PatientRepository patients;
    private final PatientService patientService;
    private final DoctorRepository doctors;
    private final PasswordEncoder passwordEncoder;
    private final AuditService audit;

    @Transactional
    public RegisterResponse registerStaff(StaffRegisterRequest req, String ip) {
        String username = req.username().trim().toLowerCase();
        String email = req.email().trim().toLowerCase();
        ensureUnique(username, email);
        User u = new User();
        u.setUsername(username);
        u.setPasswordHash(passwordEncoder.encode(req.password()));
        u.setFullName(req.fullName().trim());
        u.setEmail(email);
        u.setPhone(req.phone().trim());
        u.setRole(userService.role(req.requestedRole()));
        u.setEnabled(false);
        u.setAccountStatus(AccountStatus.PENDING_APPROVAL);
        u.setPasswordChangedAt(Instant.now());
        users.save(u);
        audit.record(username, "REGISTER", "User", u.getId(), "Staff sign-up, requested role " + req.requestedRole(), ip);
        return new RegisterResponse(username, AccountStatus.PENDING_APPROVAL.name(),
                "Your account has been created and is awaiting administrator approval.");
    }

    @Transactional
    public RegisterResponse registerPatient(PatientRegisterRequest req, String ip) {
        String username = req.username().trim().toLowerCase();
        createPatientAccount(username, passwordEncoder.encode(req.password()), null, req.email().trim().toLowerCase(),
                req.firstName(), req.lastName(), req.dateOfBirth(), req.gender(), req.nic(), req.phone(), req.address(), ip);
        return new RegisterResponse(username, AccountStatus.ACTIVE.name(),
                "Your patient account is ready. You can sign in now.");
    }

    /** First visit with Google: same rules as the sign-up form, but without a password. */
    @Transactional
    public User registerGooglePatient(GoogleRegisterRequest req, GoogleIdentity google, String ip) {
        return createPatientAccount(freeUsername(google.email()), User.NO_PASSWORD, google.subject(), google.email(),
                req.firstName(), req.lastName(), req.dateOfBirth(), req.gender(), req.nic(), req.phone(), req.address(), ip);
    }

    private User createPatientAccount(String username, String passwordHash, String googleSubject, String email,
                                      String firstName, String lastName, LocalDate dateOfBirth, Gender gender,
                                      String nationalId, String phone, String address, String ip) {
        String nic = StringUtils.hasText(nationalId) ? nationalId.trim() : null;
        // An existing hospital record is never linked automatically, to prevent account takeover.
        if ((nic != null && patients.existsByNationalIdIgnoreCase(nic)) || patients.existsByPhone(phone.trim())) {
            throw new BusinessException("We already have a patient record with these details. "
                    + "Please contact reception to activate online access.");
        }
        ensureUnique(username, email);
        Patient patient = patientService.create(new PatientRequest(firstName, lastName, dateOfBirth,
                gender, nic, phone, email, address, null, null, null, null, null));

        User u = new User();
        u.setUsername(username);
        u.setPasswordHash(passwordHash);
        u.setGoogleSubject(googleSubject);
        u.setFullName(patient.getFullName());
        u.setEmail(email);
        u.setPhone(patient.getPhone());
        u.setRole(userService.role(RoleName.PATIENT));
        u.setPasswordChangedAt(Instant.now());
        users.save(u);
        patient.setUser(u);
        audit.record(username, "REGISTER", "Patient", patient.getId(), "Patient portal sign-up "
                + (googleSubject == null ? "" : "with Google ") + patient.getPatientNo(), ip);
        return u;
    }

    /** A username from the part of the email address before the @, with a number added when it is taken. */
    private String freeUsername(String email) {
        String base = email.substring(0, email.indexOf('@')).replaceAll("[^a-z0-9._-]", "");
        base = base.length() < 3 ? "patient" : base.substring(0, Math.min(base.length(), 40));
        String candidate = base;
        for (int n = 2; users.existsByUsernameIgnoreCase(candidate); n++) {
            candidate = base + n;
        }
        return candidate;
    }

    @Transactional(readOnly = true)
    public PageResponse<PendingUserResponse> pending(int page, int size) {
        return PageResponse.of(users.findByAccountStatus(AccountStatus.PENDING_APPROVAL,
                Pages.of(page, size, Sort.by("createdAt"))), PendingUserResponse::from);
    }

    @Transactional(readOnly = true)
    public long pendingCount() {
        return users.countByAccountStatus(AccountStatus.PENDING_APPROVAL);
    }

    @Transactional
    public PendingUserResponse approve(Long id, ApproveRequest req, String admin, String ip) {
        User u = pendingUser(id);
        UserService.requireStaffRole(req.role());
        if (req.doctorId() != null) {
            if (req.role() != RoleName.DOCTOR) {
                throw new BusinessException("Only doctor accounts can be linked to a doctor profile");
            }
            Doctor d = doctors.findById(req.doctorId())
                    .orElseThrow(() -> new ResourceNotFoundException("Doctor", req.doctorId()));
            if (d.getUser() != null) {
                throw new BusinessException("This doctor profile already has a login account");
            }
            d.setUser(u);
        }
        u.setRole(userService.role(req.role()));
        u.setAccountStatus(AccountStatus.ACTIVE);
        u.setEnabled(true);
        u.setRejectionReason(null);
        u.setReviewedBy(admin);
        u.setReviewedAt(Instant.now());
        audit.record(admin, "USER_APPROVED", "User", u.getId(), "Approved " + u.getUsername() + " as " + req.role()
                + (req.doctorId() != null ? ", linked to doctor " + req.doctorId() : ""), ip);
        return PendingUserResponse.from(u);
    }

    @Transactional
    public void reject(Long id, String reason, String admin, String ip) {
        User u = pendingUser(id);
        u.setAccountStatus(AccountStatus.REJECTED);
        u.setEnabled(false);
        u.setRejectionReason(reason.trim());
        u.setReviewedBy(admin);
        u.setReviewedAt(Instant.now());
        audit.record(admin, "USER_REJECTED", "User", u.getId(), "Rejected " + u.getUsername(), ip);
    }

    private User pendingUser(Long id) {
        User u = users.findById(id).orElseThrow(() -> new ResourceNotFoundException("User", id));
        if (u.getAccountStatus() != AccountStatus.PENDING_APPROVAL) {
            throw new BusinessException("This registration request has already been handled");
        }
        return u;
    }

    private void ensureUnique(String username, String email) {
        if (users.existsByUsernameIgnoreCase(username)) {
            throw new BusinessException("This username is already taken. Choose another one.");
        }
        if (users.existsByEmailIgnoreCase(email)) {
            throw new BusinessException("An account with this email address already exists.");
        }
    }
}
