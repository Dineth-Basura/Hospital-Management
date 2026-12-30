package com.hms.report;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

/** Uniform report shape rendered by the client: KPI metrics, one chart series and a detail table. */
public record ReportResponse(String title, LocalDate from, LocalDate to, List<Metric> metrics, String chartTitle,
                             List<Metric> chart, List<String> columns, List<List<String>> rows) {

    public record Metric(String label, BigDecimal value) {
        public static Metric of(String label, Number value) {
            return new Metric(label, value instanceof BigDecimal b ? b : new BigDecimal(String.valueOf(value)));
        }
    }
}
