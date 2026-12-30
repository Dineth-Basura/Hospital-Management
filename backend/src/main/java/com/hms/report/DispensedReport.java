package com.hms.report;

import com.hms.report.ReportResponse.Metric;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

/** Which illnesses patients had and which medicines they were given. Administrators only; every view is audited. */
public record DispensedReport(LocalDate from, LocalDate to, long items, long quantity, long patients,
                              List<Metric> topDiagnoses, List<Metric> topMedicines, List<Row> rows, boolean truncated) {

    public record Row(Long patientId, String patientNo, String patientName, String diagnosis, String medicine,
                      int quantity, String dosage, String doctorName, String departmentName, Instant dispensedAt,
                      String pharmacist) {
    }
}
