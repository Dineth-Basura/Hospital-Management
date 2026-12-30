package com.hms.config;

import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * Small, idempotent schema fixes that Hibernate's ddl-auto=update cannot do by itself. Runs before
 * {@link DataSeeder}.
 * <p>
 * Older databases store roles.name as a MySQL ENUM of the original seven roles; adding the PATIENT role
 * needs it to be a VARCHAR.
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE)
@RequiredArgsConstructor
public class SchemaMigrations implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(SchemaMigrations.class);

    private final JdbcTemplate jdbc;

    @Override
    public void run(ApplicationArguments args) {
        toVarchar("roles", "name", 30);
    }

    private void toVarchar(String table, String column, int length) {
        try {
            String type = jdbc.query("""
                            select data_type from information_schema.columns
                            where table_schema = database() and table_name = ? and column_name = ?""",
                    rs -> rs.next() ? rs.getString(1) : null, table, column);
            if ("enum".equalsIgnoreCase(type)) {
                jdbc.execute("alter table " + table + " modify " + column + " varchar(" + length + ") not null");
                log.info("Migrated {}.{} from ENUM to VARCHAR({})", table, column, length);
            }
        } catch (DataAccessException e) {
            log.warn("Schema check for {}.{} skipped: {}", table, column, e.getMostSpecificCause().getMessage());
        }
    }
}
