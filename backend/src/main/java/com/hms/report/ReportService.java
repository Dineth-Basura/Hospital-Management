package com.hms.report;

import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentStatus;
import com.hms.billing.InvoiceItemRepository;
import com.hms.billing.InvoiceRepository;
import com.hms.billing.Payment;
import com.hms.billing.PaymentRepository;
import com.hms.lab.LabTestRepository;
import com.hms.lab.LabTestStatus;
import com.hms.patient.Gender;
import com.hms.patient.Patient;
import com.hms.patient.PatientRepository;
import com.hms.pharmacy.*;
import com.hms.report.ReportResponse.Metric;
import com.hms.staff.Attendance;
import com.hms.staff.AttendanceRepository;
import com.hms.staff.EmployeeRepository;
import com.hms.staff.LeaveRecordRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.*;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class ReportService {

    private final PatientRepository patients;
    private final AppointmentRepository appointments;
    private final InvoiceRepository invoices;
    private final InvoiceItemRepository invoiceItems;
    private final PaymentRepository payments;
    private final MedicineRepository medicines;
    private final MedicineBatchRepository batches;
    private final DispensationRepository dispensations;
    private final StockTransactionRepository stockTransactions;
    private final LabTestRepository labTests;
    private final EmployeeRepository employees;
    private final AttendanceRepository attendance;
    private final LeaveRecordRepository leaves;
    private final com.hms.donation.DonationRepository donations;

    private final ZoneId zone = ZoneId.systemDefault();

    public ReportResponse patients(LocalDate from, LocalDate to) {
        List<Patient> newPatients = patients.findByCreatedAtGreaterThanEqualAndCreatedAtLessThanOrderByCreatedAtDesc(
                start(from), end(to));
        Map<Gender, Long> byGender = newPatients.stream().collect(Collectors.groupingBy(Patient::getGender, Collectors.counting()));
        Map<String, Long> ageGroups = new LinkedHashMap<>();
        for (String g : List.of("0-17", "18-35", "36-50", "51-65", "65+")) {
            ageGroups.put(g, 0L);
        }
        newPatients.forEach(p -> ageGroups.merge(ageGroup(p.getAge()), 1L, Long::sum));
        return new ReportResponse("Patient Report", from, to,
                List.of(Metric.of("Total registered patients", patients.count()),
                        Metric.of("New patients in period", newPatients.size()),
                        Metric.of("Male", byGender.getOrDefault(Gender.MALE, 0L)),
                        Metric.of("Female", byGender.getOrDefault(Gender.FEMALE, 0L))),
                "New patients by age group",
                ageGroups.entrySet().stream().map(e -> Metric.of(e.getKey(), e.getValue())).toList(),
                List.of("Patient No", "Name", "Gender", "Age", "Phone", "Registered"),
                newPatients.stream().limit(500).map(p -> List.of(p.getPatientNo(), p.getFullName(), p.getGender().name(),
                        String.valueOf(p.getAge()), p.getPhone(), localDate(p.getCreatedAt()).toString())).toList());
    }

    public ReportResponse appointments(LocalDate from, LocalDate to) {
        Map<String, Long> byStatus = new LinkedHashMap<>();
        for (AppointmentStatus s : AppointmentStatus.values()) {
            byStatus.put(s.name(), 0L);
        }
        appointments.countByStatus(from, to).forEach(r -> byStatus.put(((AppointmentStatus) r[0]).name(), (Long) r[1]));
        long total = byStatus.values().stream().mapToLong(Long::longValue).sum();
        List<Metric> metrics = new ArrayList<>();
        metrics.add(Metric.of("Total appointments", total));
        byStatus.forEach((k, v) -> metrics.add(Metric.of(pretty(k), v)));
        return new ReportResponse("Appointment Report", from, to, metrics, "Appointments per day",
                appointments.countByDate(from, to).stream().map(r -> Metric.of(r[0].toString(), (Long) r[1])).toList(),
                List.of("Doctor", "Appointments"),
                appointments.countByDoctor(from, to).stream().map(r -> List.of((String) r[0], r[1].toString())).toList());
    }

    public ReportResponse revenue(LocalDate from, LocalDate to) {
        Instant f = start(from);
        Instant t = end(to);
        BigDecimal billed = invoices.totalBilled(f, t);
        BigDecimal collected = payments.totalReceived(f, t);
        List<Metric> chart = new ArrayList<>();
        Map<String, BigDecimal> byCategory = new LinkedHashMap<>();
        invoiceItems.totalsByCategory(f, t).forEach(r -> byCategory.put(pretty(r[0].toString()), (BigDecimal) r[1]));
        byCategory.forEach((k, v) -> chart.add(Metric.of(k, v)));
        Map<LocalDate, BigDecimal> daily = new TreeMap<>();
        for (Payment p : payments.findBetween(f, t)) {
            daily.merge(localDate(p.getPaidAt()), p.getAmount(), BigDecimal::add);
        }
        List<Metric> metrics = new ArrayList<>(List.of(Metric.of("Total billed", billed),
                Metric.of("Total collected", collected), Metric.of("Outstanding (all time)", invoices.totalOutstanding())));
        metrics.add(Metric.of("Donations (not part of billing)", donations.received(f, t)));
        payments.byMethod(f, t).forEach(r -> metrics.add(Metric.of("Collected by " + pretty(r[0].toString()), (BigDecimal) r[1])));
        return new ReportResponse("Revenue Report", from, to, metrics, "Billed amount by charge category", chart,
                List.of("Date", "Collected"),
                daily.entrySet().stream().map(e -> List.of(e.getKey().toString(), e.getValue().toPlainString())).toList());
    }

    public ReportResponse pharmacy(LocalDate from, LocalDate to) {
        Instant f = start(from);
        Instant t = end(to);
        LocalDate today = LocalDate.now();
        List<Object[]> top = dispensations.topMedicines(f, t);
        Map<String, Long> movements = new LinkedHashMap<>();
        stockTransactions.totalsByType(f, t).forEach(r -> movements.put(pretty(r[0].toString()), ((Number) r[1]).longValue()));
        List<Metric> metrics = new ArrayList<>(List.of(
                Metric.of("Stock value (selling price)", medicines.stockValue()),
                Metric.of("Dispensed value in period", dispensations.totalAmount(f, t)),
                Metric.of("Low stock items", medicines.countLowStock()),
                Metric.of("Batches expiring in " + PharmacyService.EXPIRY_WARNING_DAYS + " days",
                        batches.countExpiringBy(today.plusDays(PharmacyService.EXPIRY_WARNING_DAYS)))));
        movements.forEach((k, v) -> metrics.add(Metric.of("Units " + k.toLowerCase(), v)));
        List<List<String>> rows = new ArrayList<>();
        for (Medicine m : medicines.findLowStock()) {
            rows.add(List.of(m.getCode(), m.getName(), "Low stock", String.valueOf(m.getStockQuantity()),
                    "Reorder at " + m.getReorderLevel()));
        }
        for (MedicineBatch b : batches.findExpiringBy(today.plusDays(PharmacyService.EXPIRY_WARNING_DAYS))) {
            rows.add(List.of(b.getMedicine().getCode(), b.getMedicine().getName(),
                    b.getExpiryDate().isAfter(today) ? "Expiring" : "Expired", String.valueOf(b.getQuantity()),
                    "Batch " + b.getBatchNo() + " exp " + b.getExpiryDate()));
        }
        return new ReportResponse("Pharmacy Report", from, to, metrics, "Top medicines by dispensed value",
                top.stream().limit(10).map(r -> Metric.of((String) r[0], (BigDecimal) r[2])).toList(),
                List.of("Code", "Medicine", "Alert", "Quantity", "Details"), rows);
    }

    public ReportResponse laboratory(LocalDate from, LocalDate to) {
        Instant f = start(from);
        Instant t = end(to);
        Map<String, Long> byStatus = new LinkedHashMap<>();
        for (LabTestStatus s : LabTestStatus.values()) {
            byStatus.put(s.name(), 0L);
        }
        labTests.countByStatus(f, t).forEach(r -> byStatus.put(((LabTestStatus) r[0]).name(), (Long) r[1]));
        List<Metric> metrics = new ArrayList<>();
        metrics.add(Metric.of("Total requests", byStatus.values().stream().mapToLong(Long::longValue).sum()));
        byStatus.forEach((k, v) -> metrics.add(Metric.of(pretty(k), v)));
        List<Object[]> byType = labTests.countByType(f, t);
        return new ReportResponse("Laboratory Report", from, to, metrics, "Requests by test",
                byType.stream().limit(10).map(r -> Metric.of((String) r[0], (Long) r[1])).toList(),
                List.of("Test", "Requests", "Abnormal results"),
                byType.stream().map(r -> List.of((String) r[0], r[1].toString(), String.valueOf(r[2]))).toList());
    }

    public ReportResponse staff(LocalDate from, LocalDate to) {
        Map<String, Long> att = new LinkedHashMap<>();
        for (Attendance.Status s : Attendance.Status.values()) {
            att.put(s.name(), 0L);
        }
        attendance.countByStatus(from, to).forEach(r -> att.put(((Attendance.Status) r[0]).name(), (Long) r[1]));
        List<Metric> metrics = new ArrayList<>();
        metrics.add(Metric.of("Active employees", employees.countByActiveTrue()));
        att.forEach((k, v) -> metrics.add(Metric.of("Attendance - " + pretty(k), v)));
        leaves.countByType(from, to).forEach(r -> metrics.add(Metric.of("Leave - " + pretty(r[0].toString()), (Long) r[1])));
        return new ReportResponse("Staff Report", from, to, metrics, "Employees by staff type",
                employees.countByType().stream().map(r -> Metric.of(pretty(r[0].toString()), (Long) r[1])).toList(),
                List.of("Department", "Active employees"),
                employees.countByDepartment().stream().map(r -> List.of(String.valueOf(r[0]), r[1].toString())).toList());
    }

    private LocalDate localDate(Instant i) {
        return i.atZone(zone).toLocalDate();
    }

    private Instant start(LocalDate d) {
        return d.atStartOfDay(zone).toInstant();
    }

    private Instant end(LocalDate d) {
        return d.plusDays(1).atStartOfDay(zone).toInstant();
    }

    private static String ageGroup(int age) {
        if (age < 18) return "0-17";
        if (age <= 35) return "18-35";
        if (age <= 50) return "36-50";
        if (age <= 65) return "51-65";
        return "65+";
    }

    private static String pretty(String enumName) {
        String s = enumName.replace('_', ' ').toLowerCase();
        return Character.toUpperCase(s.charAt(0)) + s.substring(1);
    }
}
