package com.hms.ai;

import tools.jackson.databind.JsonNode;

import java.time.LocalDate;
import java.time.format.DateTimeParseException;

/** What the model asked for. Treated like any other untrusted input. */
record ToolArgs(JsonNode args, Long openPatientId, LocalDate today) {

    String text(String name) {
        JsonNode v = args == null ? null : args.get(name);
        if (v == null || v.isNull() || !v.isValueNode()) {
            return null;
        }
        String s = v.asString().strip();
        return s.isEmpty() ? null : s.length() > 100 ? s.substring(0, 100) : s;
    }

    LocalDate date(String name) {
        String s = text(name);
        if (s == null || s.equalsIgnoreCase("today")) {
            return today;
        }
        if (s.equalsIgnoreCase("tomorrow")) {
            return today.plusDays(1);
        }
        if (s.equalsIgnoreCase("yesterday")) {
            return today.minusDays(1);
        }
        try {
            return LocalDate.parse(s);
        } catch (DateTimeParseException e) {
            throw new IllegalArgumentException(name + " must look like 2026-12-31");
        }
    }

    Period period() {
        return Period.of(text("period"), today);
    }
}
