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

public final class OnboardingDtos {
    private OnboardingDtos() {
    }

    public record CreateStaffRequest(
            @NotBlank @Size(min = 3, max = 50) @Pattern(regexp = "^[a-zA-Z0-9._-]+$",
                    message = "Username may contain letters, numbers, dot, underscore and dash") String username,
            @NotBlank @Pattern(regexp = UserDtos.PASSWORD_REGEX, message = UserDtos.PASSWORD_MESSAGE) String password,
            @NotBlank @Size(max = 55) String firstName,
            @NotBlank @Size(max = 55) String lastName,
            @Email @Size(max = 120) String email,
            @Size(max = 30) String phone,
            @NotNull RoleName role,
            @Size(max = 80) String designation,
            Long departmentId,
            /* Required when role is DOCTOR. */
            @Valid DoctorProfile doctor) {
    }

    public record StaffCreatedResponse(UserResponse user, Long employeeId, String employeeNo, Long doctorId) {
    }
}
