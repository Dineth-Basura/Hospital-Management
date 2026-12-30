package com.hms.config;

import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;

import java.awt.Desktop;
import java.net.URI;
import java.util.Locale;

/**
 * When the server is ready: prints where the system is running and, when {@code hms.open-browser=true}
 * (set by the IntelliJ run configuration), opens it in the default browser. Never fails the startup.
 */
@Slf4j
@Component
public class StartupNotice {

    private final Environment env;
    private final boolean openBrowser;
    private final boolean demoData;

    public StartupNotice(Environment env, @Value("${hms.open-browser:false}") boolean openBrowser,
                         @Value("${hms.seed.demo-data:false}") boolean demoData) {
        this.env = env;
        this.openBrowser = openBrowser;
        this.demoData = demoData;
    }

    @EventListener(ApplicationReadyEvent.class)
    public void ready() {
        String url = "http://localhost:" + env.getProperty("local.server.port", env.getProperty("server.port", "8080"));
        log.info("""

                ============================================================
                  MediCare HMS is running  ->  {}
                {}  Stop it with the red Stop button (or close this window).
                ============================================================""",
                url, demoData ? "  Demo logins (admin, doctors, staff, patients): README.md, section 3\n" : "");
        if (openBrowser) {
            open(url);
        }
    }

    private static void open(String url) {
        try {
            String os = System.getProperty("os.name", "").toLowerCase(Locale.ROOT);
            if (os.contains("win")) {
                new ProcessBuilder("rundll32", "url.dll,FileProtocolHandler", url).start();
            } else if (os.contains("mac")) {
                new ProcessBuilder("open", url).start();
            } else if (Desktop.isDesktopSupported() && Desktop.getDesktop().isSupported(Desktop.Action.BROWSE)) {
                Desktop.getDesktop().browse(URI.create(url));
            } else {
                new ProcessBuilder("xdg-open", url).start();
            }
        } catch (Exception e) {
            log.info("Open {} in your browser.", url);
        }
    }
}
