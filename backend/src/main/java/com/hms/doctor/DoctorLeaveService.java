package com.hms.doctor;

import com.hms.appointment.Appointment;
import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentStatus;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.doctor.DoctorDtos.*;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.LocalDate;
import java.util.List;

/**
 * Doctor leave and blocked periods. A new leave never cancels appointments by itself: the caller sees the booked
 * appointments it overlaps and chooses to keep them or flag them for reception to reschedule.
 */
@Service
@RequiredArgsConstructor
public class DoctorLeaveService {

    private final DoctorLeaveRepository leaves;
    private final DoctorService doctors;
    private final AppointmentRepository appointments;

    @Transactional(readOnly = true)
    public List<LeaveResponse> upcoming(Long doctorId) {
        doctors.find(doctorId);
        return leaves.findByDoctorIdAndEndDateGreaterThanEqualOrderByStartDateAscStartTimeAsc(doctorId, LocalDate.now())
                .stream().map(LeaveResponse::from).toList();
    }

    /** Booked appointments the leave would cover, without saving anything. */
    @Transactional(readOnly = true)
    public List<LeaveConflict> preview(Long doctorId, LeaveRequest req) {
        DoctorLeave draft = build(doctors.find(doctorId), req);
        return conflicts(draft).stream().map(DoctorLeaveService::toConflict).toList();
    }

    @Transactional
    public LeaveResult create(Long doctorId, LeaveRequest req) {
        DoctorLeave leave = leaves.save(build(doctors.find(doctorId), req));
        List<Appointment> affected = conflicts(leave);
        if (req.reschedule()) {
            affected.forEach(a -> a.setNeedsReschedule(true));
        }
        return new LeaveResult(LeaveResponse.from(leave), affected.stream().map(DoctorLeaveService::toConflict).toList(),
                req.reschedule() && !affected.isEmpty());
    }

    @Transactional
    public void delete(Long doctorId, Long leaveId) {
        DoctorLeave l = leaves.findById(leaveId).filter(x -> x.getDoctor().getId().equals(doctorId))
                .orElseThrow(() -> new ResourceNotFoundException("Leave", leaveId));
        leaves.delete(l);
    }

    private DoctorLeave build(Doctor doctor, LeaveRequest req) {
        LocalDate end = req.endDate() == null ? req.startDate() : req.endDate();
        if (end.isBefore(req.startDate())) {
            throw new BusinessException("The end date must be on or after the start date");
        }
        if (end.isBefore(LocalDate.now())) {
            throw new BusinessException("Leave cannot be added for a period that has already passed");
        }
        if (end.isAfter(req.startDate().plusDays(366))) {
            throw new BusinessException("A single leave period can be at most one year");
        }
        if ((req.startTime() == null) != (req.endTime() == null)) {
            throw new BusinessException("Give both a start and an end time, or neither for whole days");
        }
        if (req.startTime() != null && !req.endTime().isAfter(req.startTime())) {
            throw new BusinessException("The end time must be after the start time");
        }
        DoctorLeave l = new DoctorLeave();
        l.setDoctor(doctor);
        l.setStartDate(req.startDate());
        l.setEndDate(end);
        l.setStartTime(req.startTime());
        l.setEndTime(req.endTime());
        l.setReason(StringUtils.hasText(req.reason()) ? req.reason().trim() : null);
        return l;
    }

    private List<Appointment> conflicts(DoctorLeave l) {
        return appointments.findByDoctorIdAndStatusAndAppointmentDateBetweenOrderByAppointmentDateAscStartTimeAsc(
                        l.getDoctor().getId(), AppointmentStatus.SCHEDULED, l.getStartDate(), l.getEndDate())
                .stream().filter(a -> l.blocks(a.getAppointmentDate(), a.getStartTime(), a.getEndTime())).toList();
    }

    private static LeaveConflict toConflict(Appointment a) {
        return new LeaveConflict(a.getId(), a.getAppointmentNo(), a.getPatient().getFullName(),
                a.getPatient().getPatientNo(), a.getAppointmentDate(), a.getStartTime());
    }
}
