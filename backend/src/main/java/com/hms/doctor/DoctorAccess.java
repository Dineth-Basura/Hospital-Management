package com.hms.doctor;

import com.hms.security.CurrentUser;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.util.Optional;

/** Resolves the doctor profile linked to the signed-in user. */
@Component("doctorAccess")
@RequiredArgsConstructor
public class DoctorAccess {

    private final DoctorRepository doctors;

    @Transactional(readOnly = true)
    public Optional<Long> currentDoctorId() {
        try {
            return doctors.findByUserId(CurrentUser.userId()).map(Doctor::getId);
        } catch (IllegalStateException e) {
            return Optional.empty();
        }
    }

    public boolean isSelf(Long doctorId) {
        return currentDoctorId().map(id -> id.equals(doctorId)).orElse(false);
    }
}
