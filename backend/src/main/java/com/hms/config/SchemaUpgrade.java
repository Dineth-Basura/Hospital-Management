package com.hms.config;

import com.hms.appointment.AppointmentStatus;
import com.hms.billing.PaymentMethod;
import lombok.extern.slf4j.Slf4j;
import org.springframework.context.annotation.DependsOn;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

import java.util.Arrays;
import java.util.List;
import java.util.stream.Collectors;

/**
 * Small schema changes Hibernate's ddl-auto=update cannot make. MySQL stores Java enums as ENUM(...) columns, and
 * update never adds new values, so a new constant would fail with "Data truncated". This widens those columns to
 * match the code; it runs once per start and does nothing when they already match.
 */
@Slf4j
@Component
@DependsOn("entityManagerFactory")
public class SchemaUpgrade {

    private record EnumColumn(String table, String column, Class<? extends Enum<?>> type) {
    }

    private static final List<EnumColumn> ENUM_COLUMNS = List.of(
            new EnumColumn("appointments", "status", AppointmentStatus.class),
            new EnumColumn("payments", "method", PaymentMethod.class));

    public SchemaUpgrade(JdbcTemplate jdbc) {
        try {
            allowNull(jdbc, "online_payments", "patient_id", "bigint");
        } catch (Exception e) {
            log.warn("Could not update column online_payments.patient_id: {}", e.getMessage());
        }
        for (EnumColumn c : ENUM_COLUMNS) {
            try {
                widen(jdbc, c);
            } catch (Exception e) {
                log.warn("Could not update column {}.{}: {}", c.table(), c.column(), e.getMessage());
            }
        }
    }

    /** Donations have no patient, so the column must accept null. */
    private static void allowNull(JdbcTemplate jdbc, String table, String column, String type) {
        List<String> nullable = jdbc.queryForList("""
                select is_nullable from information_schema.columns
                where table_schema = database() and table_name = ? and column_name = ?""", String.class, table, column);
        if (!nullable.isEmpty() && "NO".equalsIgnoreCase(nullable.getFirst())) {
            jdbc.execute("alter table " + table + " modify column " + column + " " + type + " null");
            log.info("Database upgraded: {}.{} may now be empty", table, column);
        }
    }

    private static void widen(JdbcTemplate jdbc, EnumColumn c) {
        List<java.util.Map<String, Object>> rows = jdbc.queryForList("""
                select column_type, is_nullable from information_schema.columns
                where table_schema = database() and table_name = ? and column_name = ?""", c.table(), c.column());
        if (rows.isEmpty()) {
            return;
        }
        String type = String.valueOf(rows.getFirst().get("column_type")).toLowerCase();
        if (!type.startsWith("enum(")) {
            return;
        }
        List<String> wanted = Arrays.stream(c.type().getEnumConstants()).map(Enum::name).sorted().toList();
        boolean complete = wanted.stream().allMatch(v -> type.contains("'" + v.toLowerCase() + "'"));
        if (complete) {
            return;
        }
        String values = wanted.stream().map(v -> "'" + v + "'").collect(Collectors.joining(","));
        boolean nullable = "YES".equalsIgnoreCase(String.valueOf(rows.getFirst().get("is_nullable")));
        jdbc.execute("alter table " + c.table() + " modify column " + c.column() + " enum(" + values + ")"
                + (nullable ? " null" : " not null"));
        log.info("Database upgraded: {}.{} now accepts {}", c.table(), c.column(), wanted);
    }
}
