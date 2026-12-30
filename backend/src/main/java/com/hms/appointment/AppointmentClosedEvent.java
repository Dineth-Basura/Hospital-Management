package com.hms.appointment;

/** An appointment was cancelled or rejected; a payment already made for it may have to be refunded. */
public record AppointmentClosedEvent(Long appointmentId, String reason) {
}
