package com.hms.staff;

import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.department.DepartmentRepository;
import com.hms.security.CurrentUser;
import com.hms.staff.StaffDtos.*;
import com.hms.user.RoleName;
import com.hms.user.User;
import com.hms.user.UserDtos.CreateUserRequest;
import com.hms.user.UserService;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.*;
import java.util.function.Function;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class StaffService {

    private static final LocalTime LATE_AFTER = LocalTime.of(8, 30);

    private final EmployeeRepository employees;
    private final AttendanceRepository attendance;
    private final LeaveRecordRepository leaves;
    private final DepartmentRepository departments;
    private final UserService userService;

    // ---------- employees ----------

    @Transactional(readOnly = true)
    public PageResponse<EmployeeResponse> search(String q, Long departmentId, StaffType type, int page, int size) {
        return PageResponse.of(employees.search(StringUtils.hasText(q) ? q.trim() : null, departmentId, type,
                Pages.of(page, size, Sort.by("firstName", "lastName"))), EmployeeResponse::from);
    }

    @Transactional(readOnly = true)
    public EmployeeResponse get(Long id) {
        return EmployeeResponse.from(find(id));
    }

    @Transactional
    public EmployeeResponse register(EmployeeRequest req) {
        if (StringUtils.hasText(req.nationalId()) && employees.existsByNationalIdIgnoreCase(req.nationalId().trim())) {
            throw new BusinessException("An employee with this national ID already exists");
        }
        Employee e = new Employee();
        apply(e, req);
        e.setEmployeeNo("TMP-" + UUID.randomUUID().toString().substring(0, 12));
        if (req.account() != null) {
            RoleName role = req.accountRole() != null ? req.accountRole() : defaultRole(req.staffType());
            User user = userService.createUser(new CreateUserRequest(req.account().username(), req.account().password(),
                    req.firstName().trim() + " " + req.lastName().trim(), req.email(), req.phone(), role));
            e.setUser(user);
        }
        employees.saveAndFlush(e);
        e.setEmployeeNo(String.format("EMP-%05d", e.getId()));
        return EmployeeResponse.from(e);
    }

    /**
     * Creates the employee record for a staff login (so the person appears under Staff and can use attendance),
     * or returns the existing one.
     */
    @Transactional
    public Employee createForUser(User user, String firstName, String lastName, String designation, StaffType type,
                                  Long departmentId, String phone, String email) {
        Optional<Employee> existing = employees.findByUserId(user.getId());
        if (existing.isPresent()) {
            return existing.get();
        }
        Employee e = new Employee();
        e.setFirstName(firstName.trim());
        e.setLastName(lastName.trim());
        e.setDesignation(StringUtils.hasText(designation) ? designation.trim() : defaultDesignation(type));
        e.setStaffType(type);
        e.setPhone(phone);
        e.setEmail(email);
        e.setHireDate(LocalDate.now());
        e.setDepartment(departmentId == null ? null : departments.findById(departmentId)
                .orElseThrow(() -> new ResourceNotFoundException("Department", departmentId)));
        e.setUser(user);
        e.setActive(true);
        e.setEmployeeNo("TMP-" + UUID.randomUUID().toString().substring(0, 12));
        employees.saveAndFlush(e);
        e.setEmployeeNo(String.format("EMP-%05d", e.getId()));
        return e;
    }

    /** Staff type that matches a login role. */
    public static StaffType staffTypeFor(RoleName role) {
        return switch (role) {
            case DOCTOR -> StaffType.DOCTOR;
            case NURSE -> StaffType.NURSE;
            case RECEPTIONIST -> StaffType.RECEPTIONIST;
            case LAB_STAFF -> StaffType.LAB_STAFF;
            case PHARMACIST -> StaffType.PHARMACIST;
            case ACCOUNTANT -> StaffType.ACCOUNTANT;
            case ADMIN -> StaffType.ADMINISTRATOR;
            case PATIENT -> throw new BusinessException("Patients are not staff");
        };
    }

    private static String defaultDesignation(StaffType type) {
        return switch (type) {
            case DOCTOR -> "Doctor";
            case NURSE -> "Staff Nurse";
            case RECEPTIONIST -> "Front Desk Officer";
            case LAB_STAFF -> "Medical Lab Technologist";
            case PHARMACIST -> "Pharmacist";
            case ACCOUNTANT -> "Accountant";
            case ADMINISTRATOR -> "Administrator";
            case SUPPORT -> "Support Staff";
        };
    }

    @Transactional
    public EmployeeResponse update(Long id, EmployeeRequest req) {
        Employee e = find(id);
        String nid = StringUtils.hasText(req.nationalId()) ? req.nationalId().trim() : null;
        if (nid != null && !nid.equalsIgnoreCase(e.getNationalId()) && employees.existsByNationalIdIgnoreCase(nid)) {
            throw new BusinessException("An employee with this national ID already exists");
        }
        apply(e, req);
        return EmployeeResponse.from(e);
    }

    @Transactional
    public EmployeeResponse assignDepartment(Long id, Long departmentId) {
        Employee e = find(id);
        e.setDepartment(departmentId == null ? null : departments.findById(departmentId)
                .orElseThrow(() -> new ResourceNotFoundException("Department", departmentId)));
        return EmployeeResponse.from(e);
    }

    // ---------- attendance ----------

    @Transactional(readOnly = true)
    public List<AttendanceSheetRow> sheet(LocalDate date) {
        Map<Long, Attendance> marked = attendance.findByWorkDate(date).stream()
                .collect(Collectors.toMap(a -> a.getEmployee().getId(), Function.identity()));
        Set<Long> onLeave = leaves.onLeave(date).stream().map(l -> l.getEmployee().getId()).collect(Collectors.toSet());
        return employees.findByActiveTrueOrderByFirstName().stream()
                .map(e -> new AttendanceSheetRow(e.getId(), e.getEmployeeNo(), e.getFullName(), e.getDesignation(),
                        e.getDepartment() == null ? null : e.getDepartment().getName(),
                        marked.containsKey(e.getId()) ? AttendanceResponse.from(marked.get(e.getId())) : null,
                        onLeave.contains(e.getId())))
                .toList();
    }

    @Transactional
    public List<AttendanceResponse> markBulk(AttendanceBulkRequest req) {
        List<AttendanceResponse> result = new ArrayList<>();
        for (AttendanceEntry entry : req.entries()) {
            Employee e = find(entry.employeeId());
            if (entry.checkIn() != null && entry.checkOut() != null && entry.checkOut().isBefore(entry.checkIn())) {
                throw new IllegalArgumentException("Check-out is before check-in for " + e.getFullName());
            }
            Attendance a = attendance.findByEmployeeIdAndWorkDate(e.getId(), req.date()).orElseGet(Attendance::new);
            a.setEmployee(e);
            a.setWorkDate(req.date());
            a.setStatus(entry.status());
            a.setCheckIn(entry.checkIn());
            a.setCheckOut(entry.checkOut());
            a.setNotes(entry.notes());
            result.add(AttendanceResponse.from(attendance.save(a)));
        }
        return result;
    }

    @Transactional(readOnly = true)
    public List<AttendanceResponse> history(Long employeeId, LocalDate from, LocalDate to) {
        find(employeeId);
        return attendance.findByEmployeeIdAndWorkDateBetweenOrderByWorkDateDesc(employeeId, from, to).stream()
                .map(AttendanceResponse::from).toList();
    }

    @Transactional
    public AttendanceResponse checkIn() {
        Employee e = currentEmployee();
        LocalDate today = LocalDate.now();
        if (attendance.findByEmployeeIdAndWorkDate(e.getId(), today).isPresent()) {
            throw new BusinessException("You have already checked in today");
        }
        Attendance a = new Attendance();
        a.setEmployee(e);
        a.setWorkDate(today);
        LocalTime now = LocalTime.now().withNano(0);
        a.setCheckIn(now);
        a.setStatus(now.isAfter(LATE_AFTER) ? Attendance.Status.LATE : Attendance.Status.PRESENT);
        return AttendanceResponse.from(attendance.save(a));
    }

    @Transactional
    public AttendanceResponse checkOut() {
        Employee e = currentEmployee();
        Attendance a = attendance.findByEmployeeIdAndWorkDate(e.getId(), LocalDate.now())
                .orElseThrow(() -> new BusinessException("You have not checked in today"));
        if (a.getCheckOut() != null) {
            throw new BusinessException("You have already checked out today");
        }
        a.setCheckOut(LocalTime.now().withNano(0));
        return AttendanceResponse.from(a);
    }

    @Transactional(readOnly = true)
    public Map<String, Object> myStatus() {
        Optional<Employee> e = employees.findByUserId(CurrentUser.userId());
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("hasEmployeeProfile", e.isPresent());
        e.ifPresent(emp -> {
            m.put("employee", EmployeeResponse.from(emp));
            m.put("today", attendance.findByEmployeeIdAndWorkDate(emp.getId(), LocalDate.now())
                    .map(AttendanceResponse::from).orElse(null));
        });
        return m;
    }

    // ---------- leave ----------

    @Transactional(readOnly = true)
    public PageResponse<LeaveResponse> leaves(LeaveRecord.Status status, Long employeeId, int page, int size) {
        return PageResponse.of(leaves.search(status, employeeId,
                Pages.of(page, size, Sort.by(Sort.Direction.DESC, "createdAt"))), LeaveResponse::from);
    }

    @Transactional(readOnly = true)
    public PageResponse<LeaveResponse> myLeaves(int page, int size) {
        return leaves(null, currentEmployee().getId(), page, size);
    }

    @Transactional
    public LeaveResponse createLeave(LeaveRequest req, boolean self) {
        Employee e = self ? currentEmployee() : find(Objects.requireNonNull(req.employeeId(), "employeeId is required"));
        if (req.endDate().isBefore(req.startDate())) {
            throw new IllegalArgumentException("End date must be on or after start date");
        }
        if (leaves.overlaps(e.getId(), req.startDate(), req.endDate(), null)) {
            throw new BusinessException("Leave overlaps an existing pending or approved leave");
        }
        LeaveRecord l = new LeaveRecord();
        l.setEmployee(e);
        l.setLeaveType(req.leaveType());
        l.setStartDate(req.startDate());
        l.setEndDate(req.endDate());
        l.setReason(req.reason());
        return LeaveResponse.from(leaves.save(l));
    }

    @Transactional
    public LeaveResponse decide(Long id, LeaveDecision decision) {
        LeaveRecord l = leaves.findById(id).orElseThrow(() -> new ResourceNotFoundException("Leave", id));
        if (l.getStatus() != LeaveRecord.Status.PENDING) {
            throw new BusinessException("Leave has already been " + l.getStatus().name().toLowerCase());
        }
        if (decision.status() != LeaveRecord.Status.APPROVED && decision.status() != LeaveRecord.Status.REJECTED) {
            throw new IllegalArgumentException("Decision must be APPROVED or REJECTED");
        }
        l.setStatus(decision.status());
        l.setReviewNote(decision.note());
        l.setReviewedBy(CurrentUser.username().orElse(null));
        l.setReviewedAt(Instant.now());
        return LeaveResponse.from(l);
    }

    private Employee currentEmployee() {
        return employees.findByUserId(CurrentUser.userId())
                .orElseThrow(() -> new BusinessException("No employee profile is linked to your account"));
    }

    public Employee find(Long id) {
        return employees.findById(id).orElseThrow(() -> new ResourceNotFoundException("Employee", id));
    }

    private static RoleName defaultRole(StaffType type) {
        return switch (type) {
            case DOCTOR -> RoleName.DOCTOR;
            case NURSE -> RoleName.NURSE;
            case RECEPTIONIST, SUPPORT -> RoleName.RECEPTIONIST;
            case LAB_STAFF -> RoleName.LAB_STAFF;
            case PHARMACIST -> RoleName.PHARMACIST;
            case ACCOUNTANT -> RoleName.ACCOUNTANT;
            case ADMINISTRATOR -> RoleName.ADMIN;
        };
    }

    private void apply(Employee e, EmployeeRequest req) {
        e.setFirstName(req.firstName().trim());
        e.setLastName(req.lastName().trim());
        e.setDesignation(req.designation().trim());
        e.setStaffType(req.staffType());
        e.setGender(req.gender());
        e.setNationalId(StringUtils.hasText(req.nationalId()) ? req.nationalId().trim().toUpperCase() : null);
        e.setPhone(req.phone());
        e.setEmail(req.email());
        e.setAddress(req.address());
        e.setHireDate(req.hireDate());
        e.setDepartment(req.departmentId() == null ? null : departments.findById(req.departmentId())
                .orElseThrow(() -> new ResourceNotFoundException("Department", req.departmentId())));
        e.setActive(req.active() == null || req.active());
    }
}
