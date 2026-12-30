package com.hms.user;

public enum RoleName {
    ADMIN, DOCTOR, NURSE, RECEPTIONIST, LAB_STAFF, PHARMACIST, ACCOUNTANT,
    /** Self-registered patient using the patient portal. Never a staff role. */
    PATIENT;

    public boolean isStaff() {
        return this != PATIENT;
    }
}
