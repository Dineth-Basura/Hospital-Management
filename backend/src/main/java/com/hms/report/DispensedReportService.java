package com.hms.report;

import com.hms.audit.AuditService;
import com.hms.pharmacy.Dispensation;
import com.hms.pharmacy.DispensationRepository;
import com.hms.report.DispensedReport.Row;
import com.hms.report.ReportResponse.Metric;
import com.hms.security.CurrentUser;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.*;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class DispensedReportService {

    private static final int MAX_ROWS = 1000;

    private final DispensationRepository dispensations;
    private final AuditService audit;

    @Transactional(readOnly = true)
    public DispensedReport report(LocalDate from, LocalDate to, String medicine, String diagnosis, Long doctorId,
                                  Long departmentId, boolean export, String ip) {
        ZoneId zone = ZoneId.systemDefault();
        String wanted = StringUtils.hasText(diagnosis) ? diagnosis.trim().toLowerCase() : null;
        // Diagnoses are encrypted in the database, so they can only be filtered after loading.
        List<Dispensation> found = dispensations.findForReport(from.atStartOfDay(zone).toInstant(),
                        to.plusDays(1).atStartOfDay(zone).toInstant(),
                        StringUtils.hasText(medicine) ? medicine.trim() : null, doctorId, departmentId).stream()
                .filter(d -> wanted == null || diagnosis(d).toLowerCase().contains(wanted)).toList();

        // Patients per illness (one patient counted once), units per medicine.
        Map<String, Set<Long>> byDiagnosis = new HashMap<>();
        Map<String, Long> byMedicine = new HashMap<>();
        for (Dispensation d : found) {
            byDiagnosis.computeIfAbsent(diagnosis(d), k -> new HashSet<>()).add(d.getPatient().getId());
            byMedicine.merge(d.getMedicine().getName(), (long) d.getQuantity(), Long::sum);
        }
        audit.record(CurrentUser.username().orElse("system"), export ? "DISPENSED_EXPORT" : "DISPENSED_VIEW",
                "DispensedReport", null, from + " to " + to
                        + (StringUtils.hasText(medicine) ? ", medicine \"" + medicine.trim() + "\"" : "")
                        + (wanted == null ? "" : ", diagnosis filter used")
                        + (doctorId == null ? "" : ", doctor #" + doctorId)
                        + (departmentId == null ? "" : ", department #" + departmentId)
                        + ", " + found.size() + " rows", ip);
        return new DispensedReport(from, to, found.size(),
                found.stream().mapToLong(Dispensation::getQuantity).sum(),
                found.stream().map(d -> d.getPatient().getId()).distinct().count(),
                top(byDiagnosis.entrySet().stream().collect(Collectors.toMap(Map.Entry::getKey, e -> (long) e.getValue().size()))),
                top(byMedicine), found.stream().limit(MAX_ROWS).map(DispensedReportService::row).toList(),
                found.size() > MAX_ROWS);
    }

    private static String diagnosis(Dispensation d) {
        String v = d.getPrescription().getMedicalRecord().getDiagnosis();
        return v == null || v.isBlank() ? "Not recorded" : v.trim();
    }

    private static List<Metric> top(Map<String, Long> counts) {
        return counts.entrySet().stream()
                .sorted(Map.Entry.<String, Long>comparingByValue().reversed().thenComparing(Map.Entry.comparingByKey()))
                .limit(8).map(e -> Metric.of(e.getKey(), e.getValue())).toList();
    }

    private static Row row(Dispensation d) {
        var rx = d.getPrescription();
        String dosage = rx.getItems().stream().filter(i -> i.getMedicine().getId().equals(d.getMedicine().getId()))
                .findFirst().map(i -> i.getDosage() + ", " + i.getFrequency()).orElse(null);
        var dept = rx.getDoctor().getDepartment();
        return new Row(d.getPatient().getId(), d.getPatient().getPatientNo(), d.getPatient().getFullName(), diagnosis(d),
                d.getMedicine().getName(), d.getQuantity(), dosage, rx.getDoctor().getFullName(),
                dept == null ? null : dept.getName(), d.getCreatedAt(), d.getCreatedBy());
    }
}
