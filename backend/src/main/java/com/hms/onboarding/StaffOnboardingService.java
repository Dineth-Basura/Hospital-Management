package com.hms.onboarding;

import com.hms.common.exception.BusinessException;
import com.hms.doctor.Doctor;
import com.hms.doctor.DoctorDtos.DoctorProfile;
import com.hms.doctor.DoctorDtos.DoctorResponse;
import com.hms.doctor.DoctorDtos.MissingProfile;
import com.hms.doctor.DoctorService;
import com.hms.staff.Employee;
import com.hms.staff.StaffService;
import com.hms.user.RoleName;
import com.hms.user.User;
import com.hms.user.UserDtos;
import com.hms.user.UserDtos.CreateUserRequest;
import com.hms.user.UserDtos.UserResponse;
import com.hms.user.UserService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.util.List;

import com.hms.onboarding.OnboardingDtos.*;

/**
 * Administrator creates a staff member: login account plus the records the rest of the system relies on
 * (employee record for every role, and for doctors a bookable doctor profile with a default weekly schedule),
 * all in one transaction.
 */
@Service
@RequiredArgsConstructor
public class StaffOnboardingService {
    private final UserService userService;
    private final DoctorService doctorService;
    private final StaffService staffService;

    @Transactional
    public StaffCreatedResponse create(CreateStaffRequest req) {
        UserService.requireStaffRole(req.role());
        boolean doctor = req.role() == RoleName.DOCTOR;
        if (doctor && req.doctor() == null) {
            throw new BusinessException("Enter the doctor's specialization, license number and consultation fee");
        }
        String first = req.firstName().trim();
        String last = req.lastName().trim();
        User user = userService.createUser(new CreateUserRequest(req.username(), req.password(),
                (doctor ? "Dr. " : "") + first + " " + last, req.email(), req.phone(), req.role()));
        Long departmentId = req.departmentId();
        Long doctorId = null;
        String designation = req.designation();
        if (doctor) {
            if (departmentId == null) {
                departmentId = req.doctor().departmentId();
            }
            DoctorProfile p = req.doctor();
            Doctor d = doctorService.createProfileForUser(user, first, last, new DoctorProfile(p.specialization(),
                    p.qualifications(), p.licenseNo(), departmentId, p.consultationFee(), p.experienceYears()));
            doctorId = d.getId();
            if (designation == null || designation.isBlank()) {
                designation = "Consultant " + d.getSpecialization();
            }
        }
        Employee e = staffService.createForUser(user, first, last, designation,
                StaffService.staffTypeFor(req.role()), departmentId, req.phone(), req.email());
        return new StaffCreatedResponse(UserResponse.from(user), e.getId(), e.getEmployeeNo(), doctorId);
    }
}
