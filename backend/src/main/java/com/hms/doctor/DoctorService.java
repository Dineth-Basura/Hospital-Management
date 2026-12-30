package com.hms.doctor;

import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentStatus;
import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.department.Department;
import com.hms.department.DepartmentRepository;
import com.hms.doctor.DoctorDtos.*;
import com.hms.staff.StaffService;
import com.hms.staff.StaffType;
import com.hms.user.RoleName;
import com.hms.user.User;
import com.hms.user.UserDtos.CreateUserRequest;
import com.hms.user.UserService;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.*;

@Service
@RequiredArgsConstructor
public class DoctorService {

    private final DoctorRepository doctors;
    private final DoctorScheduleRepository schedules;
    private final DepartmentRepository departments;
    private final UserService userService;
    private final AppointmentRepository appointments;
    private final StaffService staffService;
    private final DoctorLeaveRepository leaves;

    @Transactional(readOnly = true)
    public PageResponse<DoctorResponse> search(String q, Long departmentId, boolean activeOnly, int page, int size) {
        return PageResponse.of(doctors.search(StringUtils.hasText(q) ? q.trim() : null, departmentId, activeOnly,
                Pages.of(page, size, Sort.by("firstName", "lastName"))), DoctorResponse::from);
    }

    @Transactional(readOnly = true)
    public List<PublicDoctor> publicList() {
        return doctors.findByActiveTrueOrderByFirstName().stream()
                .map(d -> new PublicDoctor(d.getId(), d.getFullName(), d.getSpecialization(),
                        d.getDepartment() == null ? null : d.getDepartment().getName(), d.getExperienceYears(),
                        d.getConsultationFee()))
                .toList();
    }

    @Transactional(readOnly = true)
    public DoctorResponse get(Long id) {
        return DoctorResponse.from(find(id));
    }

    @Transactional
    public DoctorResponse create(DoctorRequest req) {
        requireNewLicense(req.licenseNo());
        Doctor d = new Doctor();
        apply(d, req);
        if (req.account() != null) {
            User user = userService.createUser(new CreateUserRequest(req.account().username(), req.account().password(),
                    "Dr. " + req.firstName().trim() + " " + req.lastName().trim(), req.email(), req.phone(),
                    RoleName.DOCTOR));
            d.setUser(user);
            staffService.createForUser(user, d.getFirstName(), d.getLastName(), "Consultant " + d.getSpecialization(),
                    StaffType.DOCTOR, req.departmentId(), req.phone(), req.email());
        }
        doctors.save(d);
        createDefaultSchedule(d);
        return DoctorResponse.from(d);
    }

    /**
     * Creates the doctor profile (with the default weekly schedule) for a doctor login account, so the doctor
     * appears in lists and can be booked straight away.
     */
    @Transactional
    public Doctor createProfileForUser(User user, String firstName, String lastName, DoctorProfile p) {
        if (doctors.findByUserId(user.getId()).isPresent()) {
            throw new BusinessException("This account already has a doctor profile");
        }
        requireNewLicense(p.licenseNo());
        Doctor d = new Doctor();
        d.setFirstName(firstName.trim());
        d.setLastName(lastName.trim());
        d.setSpecialization(p.specialization().trim());
        d.setQualifications(StringUtils.hasText(p.qualifications()) ? p.qualifications().trim() : null);
        d.setLicenseNo(p.licenseNo().trim().toUpperCase());
        d.setPhone(user.getPhone());
        d.setEmail(user.getEmail());
        d.setConsultationFee(p.consultationFee());
        d.setExperienceYears(p.experienceYears());
        d.setDepartment(p.departmentId() == null ? null : department(p.departmentId()));
        d.setUser(user);
        d.setActive(true);
        doctors.save(d);
        createDefaultSchedule(d);
        return d;
    }

    @Transactional(readOnly = true)
    public List<MissingProfile> missingProfiles() {
        return doctors.findDoctorUsersWithoutProfile().stream()
                .map(u -> new MissingProfile(u.getId(), u.getUsername(), u.getFullName(), u.getEmail(), u.getPhone()))
                .toList();
    }

    /** Repairs a doctor login that was created without a profile (for example by a role change). */
    @Transactional
    public DoctorResponse completeProfile(Long userId, DoctorProfile p) {
        User user = userService.find(userId);
        if (user.getRole().getName() != RoleName.DOCTOR) {
            throw new BusinessException("Only doctor accounts can have a doctor profile");
        }
        String[] names = splitName(user.getFullName());
        Doctor d = createProfileForUser(user, names[0], names[1], p);
        staffService.createForUser(user, names[0], names[1], "Consultant " + d.getSpecialization(), StaffType.DOCTOR,
                p.departmentId(), user.getPhone(), user.getEmail());
        return DoctorResponse.from(d);
    }

    /** "Dr. Jane Smith" -> {"Jane", "Smith"}; a single name is used for both parts. */
    public static String[] splitName(String fullName) {
        String n = fullName == null ? "" : fullName.trim().replaceFirst("(?i)^dr\\.?\\s+", "");
        int i = n.lastIndexOf(' ');
        if (i <= 0) {
            return new String[]{n.isEmpty() ? "Doctor" : n, n.isEmpty() ? "Doctor" : n};
        }
        return new String[]{n.substring(0, i).trim(), n.substring(i + 1).trim()};
    }

    /** Mon-Fri 08:00-20:00 and Saturday 09:00-13:00 in 20 minute slots (same as the demo doctors); editable later. */
    private void createDefaultSchedule(Doctor d) {
        for (DayOfWeek day : DayOfWeek.values()) {
            if (day == DayOfWeek.SUNDAY) {
                continue;
            }
            DoctorSchedule sc = new DoctorSchedule();
            sc.setDoctor(d);
            sc.setDayOfWeek(day);
            sc.setStartTime(day == DayOfWeek.SATURDAY ? LocalTime.of(9, 0) : LocalTime.of(8, 0));
            sc.setEndTime(day == DayOfWeek.SATURDAY ? LocalTime.of(13, 0) : LocalTime.of(20, 0));
            sc.setSlotMinutes(20);
            schedules.save(sc);
        }
    }

    private void requireNewLicense(String licenseNo) {
        if (doctors.existsByLicenseNoIgnoreCase(licenseNo.trim())) {
            throw new BusinessException("A doctor with this license number already exists");
        }
    }

    @Transactional
    public DoctorResponse update(Long id, DoctorRequest req) {
        Doctor d = find(id);
        if (!d.getLicenseNo().equalsIgnoreCase(req.licenseNo().trim())
                && doctors.existsByLicenseNoIgnoreCase(req.licenseNo().trim())) {
            throw new BusinessException("A doctor with this license number already exists");
        }
        apply(d, req);
        return DoctorResponse.from(d);
    }

    @Transactional
    public DoctorResponse setRequireApproval(Long id, boolean required) {
        Doctor d = find(id);
        d.setRequireApproval(required);
        return DoctorResponse.from(d);
    }

    @Transactional
    public DoctorResponse assignDepartment(Long id, Long departmentId) {
        Doctor d = find(id);
        d.setDepartment(departmentId == null ? null : department(departmentId));
        return DoctorResponse.from(d);
    }

    @Transactional(readOnly = true)
    public List<ScheduleSlot> schedule(Long doctorId) {
        find(doctorId);
        return schedules.findByDoctorIdOrderByDayOfWeek(doctorId).stream()
                .map(s -> new ScheduleSlot(s.getDayOfWeek(), s.getStartTime(), s.getEndTime(), s.getSlotMinutes(),
                        s.getMaxPatients()))
                .toList();
    }

    @Transactional
    public List<ScheduleSlot> replaceSchedule(Long doctorId, ScheduleRequest req) {
        Doctor doctor = find(doctorId);
        Set<java.time.DayOfWeek> seen = new HashSet<>();
        for (ScheduleSlot s : req.slots()) {
            if (!s.endTime().isAfter(s.startTime())) {
                throw new IllegalArgumentException("End time must be after start time for " + s.dayOfWeek());
            }
            if (!seen.add(s.dayOfWeek())) {
                throw new IllegalArgumentException("Only one session per day is allowed: " + s.dayOfWeek());
            }
        }
        schedules.deleteByDoctorId(doctorId);
        schedules.flush();
        for (ScheduleSlot s : req.slots()) {
            DoctorSchedule e = new DoctorSchedule();
            e.setDoctor(doctor);
            e.setDayOfWeek(s.dayOfWeek());
            e.setStartTime(s.startTime());
            e.setEndTime(s.endTime());
            e.setSlotMinutes(s.slotMinutes() == 0 ? 15 : s.slotMinutes());
            e.setMaxPatients(s.maxPatients());
            schedules.save(e);
        }
        return schedule(doctorId);
    }

    /** Slots for a date based on the weekly schedule; slots overlapping an active appointment are unavailable. */
    @Transactional(readOnly = true)
    public List<AvailableSlot> availableSlots(Long doctorId, LocalDate date) {
        find(doctorId);
        Optional<DoctorSchedule> schedule = schedules.findByDoctorIdAndDayOfWeek(doctorId, date.getDayOfWeek());
        if (schedule.isEmpty()) {
            return List.of();
        }
        DoctorSchedule s = schedule.get();
        var booked = appointments.findByDoctorIdAndAppointmentDateAndStatusNotIn(doctorId, date,
                AppointmentStatus.FREES_SLOT);
        List<DoctorLeave> dayLeaves = leaves.findOverlapping(doctorId, date, date);
        List<AvailableSlot> result = new ArrayList<>();
        LocalTime now = LocalTime.now();
        boolean today = date.equals(LocalDate.now());
        for (LocalTime t = s.getStartTime(); !t.plusMinutes(s.getSlotMinutes()).isAfter(s.getEndTime());
             t = t.plusMinutes(s.getSlotMinutes())) {
            LocalTime start = t;
            LocalTime end = t.plusMinutes(s.getSlotMinutes());
            boolean taken = booked.stream().anyMatch(a -> a.getStartTime().isBefore(end) && a.getEndTime().isAfter(start));
            boolean past = date.isBefore(LocalDate.now()) || (today && !start.isAfter(now));
            boolean leave = dayLeaves.stream().anyMatch(l -> l.blocks(date, start, end));
            // Leave first: a booked slot inside a later leave still shows why the doctor is away.
            String reason = leave ? "ON_LEAVE" : taken ? "BOOKED" : past ? "PASSED" : null;
            result.add(new AvailableSlot(start, end, reason == null, reason));
            if (end.equals(LocalTime.MIDNIGHT)) {
                break;
            }
        }
        return result;
    }

    /**
     * Slots for the date plus a plain explanation when nothing can be booked (day off, on leave, all booked or
     * already passed), and the next date with a free slot so the screen can offer it.
     */
    @Transactional(readOnly = true)
    public DayAvailability availability(Long doctorId, LocalDate date) {
        Doctor d = find(doctorId);
        List<AvailableSlot> slots = availableSlots(doctorId, date);
        boolean working = !slots.isEmpty();
        DoctorLeave wholeDay = leaves.findOverlapping(doctorId, date, date).stream()
                .filter(DoctorLeave::wholeDay).findFirst().orElse(null);
        boolean onLeave = wholeDay != null || (!slots.isEmpty() && slots.stream().allMatch(x -> "ON_LEAVE".equals(x.reason())));
        String leaveReason = wholeDay != null ? wholeDay.getReason() : null;
        String message = null;
        if (!d.isActive()) {
            message = "This doctor is not accepting appointments.";
        } else if (onLeave) {
            message = "Doctor on leave" + (leaveReason == null || leaveReason.isBlank() ? "" : " (" + leaveReason + ")") + ".";
        } else if (!working) {
            message = "Doctor not available on this day.";
        } else if (slots.stream().noneMatch(AvailableSlot::available)) {
            message = slots.stream().allMatch(x -> "PASSED".equals(x.reason()) || "ON_LEAVE".equals(x.reason()))
                    ? "Consulting hours for this day are over."
                    : "All slots on this day are booked.";
        }
        LocalDate next = message == null || !d.isActive() ? null : nextAvailable(doctorId, date.plusDays(1));
        return new DayAvailability(date, working, onLeave, leaveReason, message, slots, next);
    }

    /** Status of each day from [from] for [days] days, so a booking screen can show which days are open. */
    @Transactional(readOnly = true)
    public List<DayStatus> calendar(Long doctorId, LocalDate from, int days) {
        find(doctorId);
        LocalDate start = from == null || from.isBefore(LocalDate.now()) ? LocalDate.now() : from;
        int n = Math.max(1, Math.min(days, 62));
        List<DoctorLeave> range = leaves.findOverlapping(doctorId, start, start.plusDays(n - 1));
        List<DayStatus> out = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            LocalDate day = start.plusDays(i);
            List<AvailableSlot> slots = availableSlots(doctorId, day);
            int free = (int) slots.stream().filter(AvailableSlot::available).count();
            DoctorLeave whole = range.stream().filter(l -> l.wholeDay() && l.blocks(day, LocalTime.MIN, LocalTime.MAX))
                    .findFirst().orElse(null);
            String status;
            String note = null;
            if (whole != null || (!slots.isEmpty() && slots.stream().allMatch(x -> "ON_LEAVE".equals(x.reason())))) {
                status = "LEAVE";
                note = whole == null ? null : whole.getReason();
            } else if (slots.isEmpty()) {
                status = "OFF";
            } else if (free > 0) {
                status = "AVAILABLE";
            } else if (slots.stream().anyMatch(x -> "BOOKED".equals(x.reason()))) {
                status = "FULL";
            } else {
                status = "PASSED";
            }
            out.add(new DayStatus(day, status, free, note));
        }
        return out;
    }

    /** First date from [from] (up to 60 days ahead) with at least one free slot, or null. */
    @Transactional(readOnly = true)
    public LocalDate nextAvailable(Long doctorId, LocalDate from) {
        LocalDate start = from.isBefore(LocalDate.now()) ? LocalDate.now() : from;
        for (int i = 0; i < 60; i++) {
            LocalDate day = start.plusDays(i);
            if (availableSlots(doctorId, day).stream().anyMatch(AvailableSlot::available)) {
                return day;
            }
        }
        return null;
    }

    public Doctor find(Long id) {
        return doctors.findById(id).orElseThrow(() -> new ResourceNotFoundException("Doctor", id));
    }

    private Department department(Long id) {
        return departments.findById(id).orElseThrow(() -> new ResourceNotFoundException("Department", id));
    }

    private void apply(Doctor d, DoctorRequest req) {
        d.setFirstName(req.firstName().trim());
        d.setLastName(req.lastName().trim());
        d.setSpecialization(req.specialization().trim());
        d.setQualifications(req.qualifications());
        d.setLicenseNo(req.licenseNo().trim().toUpperCase());
        d.setPhone(req.phone());
        d.setEmail(req.email());
        d.setConsultationFee(req.consultationFee());
        d.setExperienceYears(req.experienceYears());
        d.setDepartment(req.departmentId() == null ? null : department(req.departmentId()));
        d.setActive(req.active() == null || req.active());
    }
}
