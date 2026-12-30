package com.hms.ai;

import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.temporal.TemporalAdjusters;
import java.util.List;

/** Named periods worked out by the server, so "last month" never depends on the model's idea of today. */
record Period(LocalDate from, LocalDate to) {

    static final List<String> NAMES = List.of("today", "yesterday", "this_week", "last_week", "this_month", "last_month",
            "last_7_days", "last_30_days", "this_year", "last_year");

    static Period of(String name, LocalDate today) {
        LocalDate monday = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
        LocalDate first = today.withDayOfMonth(1);
        LocalDate january = today.withDayOfYear(1);
        return switch (name == null ? "this_month" : name) {
            case "today" -> new Period(today, today);
            case "yesterday" -> new Period(today.minusDays(1), today.minusDays(1));
            case "this_week" -> new Period(monday, today);
            case "last_week" -> new Period(monday.minusWeeks(1), monday.minusDays(1));
            case "this_month" -> new Period(first, today);
            case "last_month" -> new Period(first.minusMonths(1), first.minusDays(1));
            case "last_7_days" -> new Period(today.minusDays(6), today);
            case "last_30_days" -> new Period(today.minusDays(29), today);
            case "this_year" -> new Period(january, today);
            case "last_year" -> new Period(january.minusYears(1), january.minusDays(1));
            default -> throw new IllegalArgumentException("Unknown period. Use one of " + String.join(", ", NAMES));
        };
    }

    Instant start(ZoneId zone) {
        return from.atStartOfDay(zone).toInstant();
    }

    /** Exclusive. */
    Instant end(ZoneId zone) {
        return to.plusDays(1).atStartOfDay(zone).toInstant();
    }
}
