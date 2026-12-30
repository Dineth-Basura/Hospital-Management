package com.hms.config;

import com.hms.appointment.AppointmentDtos.BookRequest;
import com.hms.appointment.AppointmentService;
import com.hms.appointment.AppointmentType;
import com.hms.department.Department;
import com.hms.department.DepartmentRepository;
import com.hms.doctor.Doctor;
import com.hms.doctor.DoctorRepository;
import com.hms.doctor.DoctorSchedule;
import com.hms.doctor.DoctorScheduleRepository;
import com.hms.lab.LabTestType;
import com.hms.lab.LabTestTypeRepository;
import com.hms.patient.Gender;
import com.hms.patient.PatientDtos.PatientRequest;
import com.hms.patient.PatientService;
import com.hms.pharmacy.Medicine;
import com.hms.pharmacy.MedicineRepository;
import com.hms.pharmacy.PharmacyDtos.BatchRequest;
import com.hms.pharmacy.PharmacyService;
import com.hms.staff.Employee;
import com.hms.staff.EmployeeRepository;
import com.hms.staff.StaffType;
import com.hms.user.*;
import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

import java.math.BigDecimal;
import java.time.*;
import java.util.ArrayList;
import java.util.List;

/**
 * Creates roles on every start and, on an empty database, a set of demo accounts and reference data so the
 * system can be explored immediately. Disable with HMS_SEED=false / HMS_DEMO_DATA=false.
 */
@Component
@RequiredArgsConstructor
public class DataSeeder implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(DataSeeder.class);

    private final HmsProperties properties;
    private final RoleRepository roles;
    private final UserRepository users;
    private final PasswordEncoder encoder;
    private final DepartmentRepository departments;
    private final DoctorRepository doctors;
    private final DoctorScheduleRepository schedules;
    private final LabTestTypeRepository labTypes;
    private final MedicineRepository medicines;
    private final PharmacyService pharmacyService;
    private final PatientService patientService;
    private final AppointmentService appointmentService;
    private final EmployeeRepository employees;
    private final TransactionTemplate tx;

    @Override
    public void run(ApplicationArguments args) {
        if (!properties.seed().enabled()) {
            return;
        }
        tx.executeWithoutResult(s -> seedRoles());
        if (users.count() > 0) {
            return;
        }
        String password = properties.seed().demoPassword();
        if (password == null || password.length() < 8) {
            throw new IllegalStateException("HMS_DEMO_PASSWORD must have at least 8 characters");
        }
        tx.executeWithoutResult(s -> seedCore());
        if (properties.seed().demoData()) {
            seedDemo();
        }
        log.info("Seeded demo data. Demo accounts use HMS_DEMO_PASSWORD, or the password in README.md if it is not set");
    }

    private void seedRoles() {
        String[][] defs = {
                {"ADMIN", "System administrator with full access"},
                {"DOCTOR", "Consultations, medical records, prescriptions and lab requests"},
                {"NURSE", "Patient care, admissions and vitals"},
                {"RECEPTIONIST", "Patient registration, appointments and front desk billing"},
                {"LAB_STAFF", "Laboratory sample collection, results and reports"},
                {"PHARMACIST", "Medicine inventory and prescription dispensing"},
                {"ACCOUNTANT", "Billing, invoices, payments and revenue reports"},
                {"PATIENT", "Patient portal: own appointments, prescriptions, lab results and invoices"}};
        for (String[] d : defs) {
            RoleName name = RoleName.valueOf(d[0]);
            if (roles.findByName(name).isEmpty()) {
                roles.save(new Role(name, d[1]));
            }
        }
    }

    private User user(String username, String fullName, RoleName role, String email) {
        User u = new User();
        u.setUsername(username);
        u.setPasswordHash(encoder.encode(properties.seed().demoPassword()));
        u.setFullName(fullName);
        u.setEmail(email);
        u.setRole(roles.findByName(role).orElseThrow());
        u.setPasswordChangedAt(Instant.now());
        return users.save(u);
    }

    private void seedCore() {
        user("admin", "System Administrator", RoleName.ADMIN, "admin@medicare.local");
        String[][] depts = {
                {"General Medicine", "GEN", "Primary care and internal medicine", "Block A - Ground"},
                {"Cardiology", "CAR", "Heart and vascular care", "Block B - Level 2"},
                {"Pediatrics", "PED", "Care for infants, children and adolescents", "Block A - Level 1"},
                {"Orthopedics", "ORT", "Bones, joints and musculoskeletal care", "Block C - Level 1"},
                {"Neurology", "NEU", "Brain and nervous system disorders", "Block B - Level 3"},
                {"Gynecology", "GYN", "Women's health and maternity", "Block D - Level 1"}};
        for (String[] d : depts) {
            Department dep = new Department();
            dep.setName(d[0]);
            dep.setCode(d[1]);
            dep.setDescription(d[2]);
            dep.setLocation(d[3]);
            departments.save(dep);
        }
        Object[][] tests = {
                {"CBC", "Complete Blood Count", "Hematology", "Blood", "See panel", "", "1500.00", 6},
                {"FBS", "Fasting Blood Sugar", "Biochemistry", "Blood", "70 - 100", "mg/dL", "600.00", 2},
                {"LIPID", "Lipid Profile", "Biochemistry", "Blood", "Total < 200", "mg/dL", "2500.00", 12},
                {"LFT", "Liver Function Test", "Biochemistry", "Blood", "ALT 7 - 56", "U/L", "2800.00", 12},
                {"SCR", "Serum Creatinine", "Biochemistry", "Blood", "0.7 - 1.3", "mg/dL", "900.00", 6},
                {"UFR", "Urine Full Report", "Microbiology", "Urine", "Normal", "", "700.00", 4},
                {"TSH", "Thyroid Stimulating Hormone", "Endocrinology", "Blood", "0.4 - 4.0", "mIU/L", "2200.00", 24},
                {"ECG", "Electrocardiogram", "Cardiology", "N/A", "Normal sinus rhythm", "", "1200.00", 1},
                {"XRAY", "Chest X-Ray", "Radiology", "N/A", "No abnormality", "", "3000.00", 4}};
        for (Object[] t : tests) {
            LabTestType type = new LabTestType();
            type.setCode((String) t[0]);
            type.setName((String) t[1]);
            type.setCategory((String) t[2]);
            type.setSampleType((String) t[3]);
            type.setNormalRange((String) t[4]);
            type.setUnit((String) t[5]);
            type.setPrice(new BigDecimal((String) t[6]));
            type.setTurnaroundHours((Integer) t[7]);
            labTypes.save(type);
        }
    }

    private void seedDemo() {
        tx.executeWithoutResult(s -> {
            Department gen = dept("GEN");
            Department car = dept("CAR");
            Department ped = dept("PED");
            Department ort = dept("ORT");
            Doctor d1 = doctor("Nimal", "Perera", "General Physician", "MBBS, MD", "SLMC-10234", "2500.00", 14, gen,
                    user("dr.perera", "Dr. Nimal Perera", RoleName.DOCTOR, "nimal.perera@medicare.local"));
            Doctor d2 = doctor("Ashan", "Fernando", "Cardiologist", "MBBS, MD (Cardiology)", "SLMC-11871", "4500.00", 11,
                    car, user("dr.fernando", "Dr. Ashan Fernando", RoleName.DOCTOR, "ashan.fernando@medicare.local"));
            Doctor d3 = doctor("Kasun", "Silva", "Pediatrician", "MBBS, DCH", "SLMC-12550", "3000.00", 8, ped, null);
            Doctor d4 = doctor("Tharindu", "Jayasinghe", "Orthopedic Surgeon", "MBBS, MS (Ortho)", "SLMC-09912", "4000.00",
                    17, ort, null);
            for (Doctor d : List.of(d1, d2, d3, d4)) {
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
            User nurse = user("nurse.dilani", "Dilani Wickramasinghe", RoleName.NURSE, "dilani@medicare.local");
            User rec = user("reception", "Sachini Gunawardena", RoleName.RECEPTIONIST, "reception@medicare.local");
            User lab = user("lab.tech", "Ruwan Bandara", RoleName.LAB_STAFF, "lab@medicare.local");
            User pharm = user("pharmacist", "Ishara Rathnayake", RoleName.PHARMACIST, "pharmacy@medicare.local");
            User acc = user("accountant", "Mahesh Kumara", RoleName.ACCOUNTANT, "accounts@medicare.local");
            employee("Dilani", "Wickramasinghe", "Senior Staff Nurse", StaffType.NURSE, Gender.FEMALE, gen, nurse);
            employee("Sachini", "Gunawardena", "Front Desk Officer", StaffType.RECEPTIONIST, Gender.FEMALE, null, rec);
            employee("Ruwan", "Bandara", "Medical Lab Technologist", StaffType.LAB_STAFF, Gender.MALE, null, lab);
            employee("Ishara", "Rathnayake", "Chief Pharmacist", StaffType.PHARMACIST, Gender.FEMALE, null, pharm);
            employee("Mahesh", "Kumara", "Accountant", StaffType.ACCOUNTANT, Gender.MALE, null, acc);
            employee("Saman", "Herath", "Ward Attendant", StaffType.SUPPORT, Gender.MALE, gen, null);
            employee("Nimal", "Perera", "Consultant General Physician", StaffType.DOCTOR, Gender.MALE, gen,
                    d1.getUser());
            employee("Ashan", "Fernando", "Consultant Cardiologist", StaffType.DOCTOR, Gender.MALE, car,
                    d2.getUser());
            employee("System", "Administrator", "IT & Systems Administrator", StaffType.ADMINISTRATOR, Gender.MALE,
                    null, users.findByUsernameIgnoreCase("admin").orElse(null));

            Object[][] meds = {
                    {"PCM500", "Paracetamol", "Paracetamol", "Analgesic", "Tablet", "500 mg", "12.00", 200},
                    {"AMX500", "Amoxicillin", "Amoxicillin", "Antibiotic", "Capsule", "500 mg", "35.00", 100},
                    {"MET500", "Metformin", "Metformin HCl", "Antidiabetic", "Tablet", "500 mg", "18.00", 150},
                    {"ATV20", "Atorvastatin", "Atorvastatin", "Statin", "Tablet", "20 mg", "42.00", 100},
                    {"AML5", "Amlodipine", "Amlodipine", "Antihypertensive", "Tablet", "5 mg", "20.00", 120},
                    {"OMP20", "Omeprazole", "Omeprazole", "PPI", "Capsule", "20 mg", "25.00", 100},
                    {"CTZ10", "Cetirizine", "Cetirizine", "Antihistamine", "Tablet", "10 mg", "10.00", 80},
                    {"SAL100", "Salbutamol Inhaler", "Salbutamol", "Bronchodilator", "Inhaler", "100 mcg", "850.00", 10}};
            for (Object[] m : meds) {
                Medicine med = new Medicine();
                med.setCode((String) m[0]);
                med.setName((String) m[1]);
                med.setGenericName((String) m[2]);
                med.setCategory((String) m[3]);
                med.setForm((String) m[4]);
                med.setStrength((String) m[5]);
                med.setUnitPrice(new BigDecimal((String) m[6]));
                med.setReorderLevel((Integer) m[7]);
                med.setManufacturer("State Pharmaceuticals");
                medicines.save(med);
            }
        });
        tx.executeWithoutResult(s -> {
            List<Medicine> all = medicines.findAll();
            int i = 0;
            for (Medicine m : all) {
                int qty = m.getCode().equals("SAL100") ? 6 : m.getCode().equals("CTZ10") ? 60 : 500 + 100 * i;
                pharmacyService.receive(m.getId(), new BatchRequest("B" + (2601 + i), LocalDate.now().plusMonths(i == 2 ? 1 : 14),
                        qty, m.getUnitPrice().multiply(new BigDecimal("0.7")), "Lanka Medical Supplies"));
                i++;
            }
        });
        List<Long> patientIds = new ArrayList<>();
        tx.executeWithoutResult(s -> {
            Object[][] pts = {
                    {"Kamal", "Rajapaksha", "1978-04-12", Gender.MALE, "781032456V", "+94 77 123 4567", "O+", "Penicillin"},
                    {"Nadeesha", "Senanayake", "1990-09-23", Gender.FEMALE, "199076543210", "+94 71 234 5678", "A+", null},
                    {"Chamath", "Abeysekara", "2016-02-05", Gender.MALE, null, "+94 76 345 6789", "B+", "Peanuts"},
                    {"Shalini", "de Alwis", "1965-11-30", Gender.FEMALE, "655341234V", "+94 75 456 7890", "AB-", null},
                    {"Ravindu", "Weerasinghe", "1988-07-17", Gender.MALE, "198819912345", "+94 70 567 8901", "O-", null}};
            for (Object[] p : pts) {
                patientIds.add(patientService.register(new PatientRequest((String) p[0], (String) p[1],
                        LocalDate.parse((String) p[2]), (Gender) p[3], (String) p[4], (String) p[5],
                        null, "Colombo, Sri Lanka", (String) p[6], "Family contact", "+94 11 222 3333",
                        (String) p[7], null)).id());
            }
        });
        // Upcoming appointments on the next consulting days
        tx.executeWithoutResult(s -> {
            List<Doctor> docs = doctors.findAll();
            LocalDate day = LocalDate.now().plusDays(1);
            while (day.getDayOfWeek() == DayOfWeek.SUNDAY || day.getDayOfWeek() == DayOfWeek.SATURDAY) {
                day = day.plusDays(1);
            }
            for (int i = 0; i < patientIds.size(); i++) {
                Doctor d = docs.get(i % 2);
                appointmentService.book(new BookRequest(patientIds.get(i), d.getId(), day,
                        LocalTime.of(9, 0).plusMinutes(20L * i), AppointmentType.CONSULTATION, "Routine consultation"));
            }
        });
        // A few appointments later today (when the clinic is still open) so dashboards have live data
        LocalTime next = LocalTime.now().plusMinutes(40).withSecond(0).withNano(0);
        next = next.withMinute(next.getMinute() / 20 * 20);
        for (int i = 0; i < 3 && LocalDate.now().getDayOfWeek() != DayOfWeek.SUNDAY; i++) {
            LocalTime at = next.plusMinutes(20L * i);
            if (at.isBefore(next) || at.isAfter(LocalTime.of(19, 40))) {
                break;
            }
            Long pid = patientIds.get(i);
            try {
                tx.executeWithoutResult(s -> appointmentService.book(new BookRequest(pid,
                        doctors.findAll().get(0).getId(), LocalDate.now(), at, AppointmentType.CONSULTATION,
                        "Follow-up visit")));
            } catch (RuntimeException ex) {
                log.debug("Skipped demo appointment for today: {}", ex.getMessage());
            }
        }
    }

    private Department dept(String code) {
        return departments.findAll().stream().filter(d -> d.getCode().equals(code)).findFirst().orElseThrow();
    }

    private Doctor doctor(String first, String last, String spec, String qual, String license, String fee, int exp,
                          Department dep, User user) {
        Doctor d = new Doctor();
        d.setFirstName(first);
        d.setLastName(last);
        d.setSpecialization(spec);
        d.setQualifications(qual);
        d.setLicenseNo(license);
        d.setConsultationFee(new BigDecimal(fee));
        d.setExperienceYears(exp);
        d.setDepartment(dep);
        d.setUser(user);
        d.setEmail(user != null ? user.getEmail() : null);
        d.setPhone("+94 11 255 " + license.substring(license.length() - 4));
        return doctors.save(d);
    }

    private void employee(String first, String last, String designation, StaffType type, Gender g, Department dep,
                          User user) {
        Employee e = new Employee();
        e.setFirstName(first);
        e.setLastName(last);
        e.setDesignation(designation);
        e.setStaffType(type);
        e.setGender(g);
        e.setHireDate(LocalDate.now().minusYears(2));
        e.setDepartment(dep);
        e.setUser(user);
        e.setEmail(user != null ? user.getEmail() : null);
        e.setEmployeeNo("TMP-" + java.util.UUID.randomUUID().toString().substring(0, 12));
        employees.saveAndFlush(e);
        e.setEmployeeNo(String.format("EMP-%05d", e.getId()));
    }
}
