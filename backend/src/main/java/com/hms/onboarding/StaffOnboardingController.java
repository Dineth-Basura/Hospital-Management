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

@RestController
@RequiredArgsConstructor
@PreAuthorize("hasRole('ADMIN')")
public class StaffOnboardingController {
    private final StaffOnboardingService onboarding;
    private final DoctorService doctors;

    @PostMapping("/api/users/staff")
    @ResponseStatus(HttpStatus.CREATED)
    public StaffCreatedResponse create(@Valid @RequestBody CreateStaffRequest req) {
        return onboarding.create(req);
    }

    /** Doctor logins without a doctor profile (not bookable until completed). */
    @GetMapping("/api/doctors/missing-profiles")
    public List<MissingProfile> missingProfiles() {
        return doctors.missingProfiles();
    }

    @PostMapping("/api/doctors/missing-profiles/{userId}")
    @ResponseStatus(HttpStatus.CREATED)
    public DoctorResponse completeProfile(@PathVariable Long userId, @Valid @RequestBody DoctorProfile profile) {
        return doctors.completeProfile(userId, profile);
    }
}
