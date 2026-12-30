package com.hms.appointment;

import java.util.List;

public enum AppointmentStatus {
    SCHEDULED, CHECKED_IN, COMPLETED, CANCELLED, NO_SHOW,
    /** Booked online and waiting for the patient's payment; the slot is held but staff do not see it yet. */
    PENDING_PAYMENT,
    /** Paid (or free) and waiting for the doctor to accept or reject; the slot is held. */
    PENDING_DOCTOR_APPROVAL,
    /** Rejected by the doctor; the slot is free again. */
    REJECTED;

    /** Statuses that no longer occupy the doctor's time. */
    public static final List<AppointmentStatus> FREES_SLOT = List.of(CANCELLED, NO_SHOW, REJECTED);
}
