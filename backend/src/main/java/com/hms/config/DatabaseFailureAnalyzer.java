package com.hms.config;

import org.springframework.boot.diagnostics.FailureAnalysis;
import org.springframework.boot.diagnostics.FailureAnalyzer;
import org.springframework.core.env.Environment;

import java.net.ConnectException;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;

/**
 * Turns "MySQL is not running" and "wrong MySQL password" start-up failures into one short, actionable message
 * instead of a long stack trace. Registered in META-INF/spring.factories.
 *
 * <p>Hibernate often reports these as "Unable to determine Dialect" without the original cause, so when the
 * failure looks database-related, one direct connection attempt with the configured settings finds the reason.
 */
public class DatabaseFailureAnalyzer implements FailureAnalyzer {

    private final Environment env;

    public DatabaseFailureAnalyzer(Environment env) {
        this.env = env;
    }

    @Override
    public FailureAnalysis analyze(Throwable failure) {
        Throwable reason = findDatabaseCause(failure);
        if (reason == null && mentionsDatabase(failure)) {
            reason = probe();
        }
        if (reason == null) {
            return null;
        }
        if (isAccessDenied(reason)) {
            return new FailureAnalysis(
                    "MySQL refused the login: " + reason.getMessage(),
                    """
                    Set the MySQL user and password the server should use (default: root / password):
                      environment variables HMS_DB_USERNAME and HMS_DB_PASSWORD
                      (in IntelliJ: Run -> Edit Configurations -> HMS Server -> Environment variables).""",
                    failure);
        }
        return new FailureAnalysis(
                "MySQL is not running, so the HMS server cannot start (no database at " + target() + ").",
                """
                Start MySQL, then press Run again:
                  - Windows: press Win+R, type services.msc, find "MySQL80" (or "MySQL", "MySQL_80"), right-click -> Start
                  - or in an administrator terminal:  net start MySQL80
                A different host or port can be set with the HMS_DB_URL environment variable.""",
                failure);
    }

    private static Throwable findDatabaseCause(Throwable failure) {
        for (Throwable t = failure; t != null; t = t.getCause() == t ? null : t.getCause()) {
            if (t instanceof ConnectException || isAccessDenied(t)
                    || String.valueOf(t.getMessage()).contains("Communications link failure")) {
                return t;
            }
        }
        return null;
    }

    private static boolean mentionsDatabase(Throwable failure) {
        for (Throwable t = failure; t != null; t = t.getCause() == t ? null : t.getCause()) {
            String msg = String.valueOf(t.getMessage());
            if (msg.contains("JDBC") || msg.contains("Dialect") || msg.contains("entityManagerFactory")
                    || msg.contains("dataSource")) {
                return true;
            }
        }
        return false;
    }

    /** One connection attempt with the configured URL; returns the failure, or null when the database is fine. */
    private Throwable probe() {
        String url = env.getProperty("spring.datasource.url");
        if (url == null || !url.startsWith("jdbc:mysql:")) {
            return null;
        }
        DriverManager.setLoginTimeout(5);
        try (Connection ignored = DriverManager.getConnection(url,
                env.getProperty("spring.datasource.username"), env.getProperty("spring.datasource.password"))) {
            return null;
        } catch (SQLException e) {
            Throwable cause = findDatabaseCause(e);
            return cause != null ? cause : e;
        }
    }

    private static boolean isAccessDenied(Throwable t) {
        return String.valueOf(t.getMessage()).contains("Access denied for user");
    }

    private String target() {
        String url = String.valueOf(env.getProperty("spring.datasource.url", "localhost:3306"));
        int start = url.indexOf("//");
        if (start < 0) {
            return url;
        }
        int end = url.indexOf('/', start + 2);
        return url.substring(start + 2, end < 0 ? url.length() : end);
    }
}
