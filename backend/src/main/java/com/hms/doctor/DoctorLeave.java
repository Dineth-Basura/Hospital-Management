package com.hms.doctor;

import com.hms.common.entity.BaseEntity;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.time.LocalDate;
import java.time.LocalTime;

/**
 * A period when a doctor does not consult: a whole day, a date range, or part of a day (start/end time set).
 * Slots inside it are shown as "Doctor on leave" and bookings are refused.
 */
@Getter
@Setter
@Entity
@Table(name = "doctor_leaves", indexes = @Index(name = "idx_leave_doctor_dates", columnList = "doctor_id, start_date, end_date"))
public class DoctorLeave extends BaseEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "doctor_id", nullable = false, foreignKey = @ForeignKey(name = "fk_leave_doctor"))
    private Doctor doctor;

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "end_date", nullable = false)
    private LocalDate endDate;

    /** Optional: only this part of each day is blocked. Both null means the whole day. */
    @Column(name = "start_time")
    private LocalTime startTime;

    @Column(name = "end_time")
    private LocalTime endTime;

    @Column(length = 255)
    private String reason;

    public boolean wholeDay() {
        return startTime == null || endTime == null;
    }

    /** Whether this leave blocks the given slot on the given date. */
    public boolean blocks(LocalDate date, LocalTime from, LocalTime to) {
        if (date.isBefore(startDate) || date.isAfter(endDate)) {
            return false;
        }
        return wholeDay() || (startTime.isBefore(to) && endTime.isAfter(from));
    }
}
