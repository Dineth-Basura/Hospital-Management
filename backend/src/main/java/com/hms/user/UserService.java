package com.hms.user;

import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.security.RefreshTokenRepository;
import com.hms.user.UserDtos.*;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.Instant;
import java.util.List;

@Service
@RequiredArgsConstructor
public class UserService {

    private final UserRepository users;
    private final RoleRepository roles;
    private final PasswordEncoder passwordEncoder;
    private final RefreshTokenRepository refreshTokens;

    @Transactional(readOnly = true)
    public PageResponse<UserResponse> search(String q, RoleName role, int page, int size) {
        return PageResponse.of(users.search(StringUtils.hasText(q) ? q.trim() : null, role,
                Pages.of(page, size, Sort.by("fullName"))), UserResponse::from);
    }

    @Transactional(readOnly = true)
    public UserResponse get(Long id) {
        return UserResponse.from(find(id));
    }

    @Transactional
    public User createUser(CreateUserRequest req) {
        requireStaffRole(req.role());
        if (users.existsByUsernameIgnoreCase(req.username())) {
            throw new BusinessException("Username already exists");
        }
        if (StringUtils.hasText(req.email()) && users.existsByEmailIgnoreCase(req.email())) {
            throw new BusinessException("Email already in use");
        }
        User u = new User();
        u.setUsername(req.username().trim().toLowerCase());
        u.setPasswordHash(passwordEncoder.encode(req.password()));
        u.setFullName(req.fullName().trim());
        u.setEmail(StringUtils.hasText(req.email()) ? req.email().trim().toLowerCase() : null);
        u.setPhone(req.phone());
        u.setRole(role(req.role()));
        u.setPasswordChangedAt(Instant.now());
        u.setMustChangePassword(true);
        return users.save(u);
    }

    @Transactional
    public UserResponse create(CreateUserRequest req) {
        if (req.role() == RoleName.DOCTOR) {
            // A doctor login without a doctor profile would be missing from the Doctors list and booking.
            throw new BusinessException("Doctor accounts need the doctor's professional details. "
                    + "Use Users > Create user (or Doctors > Add doctor).");
        }
        return UserResponse.from(createUser(req));
    }

    @Transactional
    public UserResponse update(Long id, UpdateUserRequest req) {
        User u = find(id);
        String email = StringUtils.hasText(req.email()) ? req.email().trim().toLowerCase() : null;
        if (email != null && !email.equalsIgnoreCase(u.getEmail()) && users.existsByEmailIgnoreCase(email)) {
            throw new BusinessException("Email already in use");
        }
        if (u.getRole().getName().isStaff() != req.role().isStaff()) {
            throw new BusinessException("Patient portal accounts and staff accounts cannot be converted");
        }
        if (u.getRole().getName() == RoleName.ADMIN && req.role() != RoleName.ADMIN) {
            ensureAnotherAdmin();
        }
        u.setFullName(req.fullName().trim());
        u.setEmail(email);
        u.setPhone(req.phone());
        u.setRole(role(req.role()));
        return UserResponse.from(u);
    }

    @Transactional
    public UserResponse setEnabled(Long id, boolean enabled, String currentUsername) {
        User u = find(id);
        if (u.getAccountStatus() != AccountStatus.ACTIVE) {
            throw new BusinessException("Use approve or reject for registration requests");
        }
        if (!enabled && u.getUsername().equalsIgnoreCase(currentUsername)) {
            throw new BusinessException("You cannot disable your own account");
        }
        if (!enabled && u.getRole().getName() == RoleName.ADMIN) {
            ensureAnotherAdmin();
        }
        u.setEnabled(enabled);
        if (!enabled) {
            refreshTokens.revokeAllForUser(u.getId());
        }
        return UserResponse.from(u);
    }

    @Transactional
    public void resetPassword(Long id, String newPassword) {
        User u = find(id);
        u.setPasswordHash(passwordEncoder.encode(newPassword));
        u.setPasswordChangedAt(Instant.now());
        u.setMustChangePassword(true);
        u.setFailedAttempts(0);
        u.setLockedUntil(null);
        refreshTokens.revokeAllForUser(u.getId());
    }

    @Transactional
    public UserResponse unlock(Long id) {
        User u = find(id);
        u.setFailedAttempts(0);
        u.setLockedUntil(null);
        return UserResponse.from(u);
    }

    @Transactional(readOnly = true)
    public List<RoleResponse> roles() {
        return roles.findAll(Sort.by("id")).stream()
                .filter(r -> r.getName().isStaff())
                .map(r -> new RoleResponse(r.getId(), r.getName(), r.getDescription())).toList();
    }

    public User find(Long id) {
        return users.findById(id).orElseThrow(() -> new ResourceNotFoundException("User", id));
    }

    /** Patient accounts are created only through patient self-registration. */
    public static void requireStaffRole(RoleName role) {
        if (role == null || !role.isStaff()) {
            throw new BusinessException("Choose a staff role. Patient accounts are created through the patient portal.");
        }
    }

    public Role role(RoleName name) {
        return roles.findByName(name).orElseThrow(() -> new ResourceNotFoundException("Role", name));
    }

    private void ensureAnotherAdmin() {
        if (users.countByRoleNameAndEnabledTrue(RoleName.ADMIN) <= 1) {
            throw new BusinessException("At least one active administrator is required");
        }
    }
}
