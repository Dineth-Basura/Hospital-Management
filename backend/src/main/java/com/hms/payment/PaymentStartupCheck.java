package com.hms.payment;

import java.nio.file.Files;
import java.nio.file.Path;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;

/** Logs once at startup whether online payments are ready, and if not, exactly why (the secret is never logged). */
@Component
class PaymentStartupCheck {

    private static final Logger log = LoggerFactory.getLogger(PaymentStartupCheck.class);

    private final PaymentProperties payments;
    private final PayHereProperties payhere;
    private final PayHereRetrieval retrieval;

    PaymentStartupCheck(PaymentProperties payments, PayHereProperties payhere, PayHereRetrieval retrieval) {
        this.payments = payments;
        this.payhere = payhere;
        this.retrieval = retrieval;
    }

    @EventListener(ApplicationReadyEvent.class)
    void report() {
        if (!payments.enabled()) {
            log.info("PayHere: online payments are switched off (hms.payments.enabled=false)");
            return;
        }
        String file = settingsFile();
        String problem = payhere.problem();
        if (problem != null) {
            log.warn("PayHere: NOT CONFIGURED - {}. Settings file: {}. Patients cannot book online or open lab "
                    + "reports until this is fixed and the server is restarted.", problem, file);
            return;
        }
        log.info("PayHere: ready. merchant={} sandbox={} secret=present({} chars) notifyUrl={}/api/payments/payhere/notify"
                        + " settingsFile={}", payhere.merchantId(), payhere.sandbox(), payhere.merchantSecret().length(),
                payments.publicUrl(), file);
        if (payhere.retrievalConfigured()) {
            Thread.startVirtualThread(this::checkApiKey);
        } else {
            log.info("PayHere: no API key set (payhere.app-id / payhere.app-secret). Payments are confirmed only by "
                    + "PayHere's notification, so the public address (ngrok) must be running while patients pay.");
        }
        if (payments.publicUrl().startsWith("http://localhost") || payments.publicUrl().startsWith("http://127.")) {
            log.warn("PayHere: payhere.public-url is not set, so PayHere cannot reach this computer to confirm "
                    + "payments. Start a tunnel (ngrok http 8080) and put its https address in payhere.public-url.");
        }
    }

    private void checkApiKey() {
        String problem = retrieval.problem();
        if (problem == null) {
            log.info("PayHere: API key works. Payments are confirmed even when the notification cannot reach this "
                    + "computer.");
        } else {
            log.warn("PayHere: the API key does not work: {}. Check payhere.app-id and payhere.app-secret "
                    + "(sandbox={}).", problem, payhere.sandbox());
        }
    }

    private static String settingsFile() {
        for (String p : new String[] {"config/payhere.local.properties", "backend/config/payhere.local.properties"}) {
            Path path = Path.of(p).toAbsolutePath().normalize();
            if (Files.isRegularFile(path)) {
                return path.toString();
            }
        }
        return "not found (looked in " + Path.of("config").toAbsolutePath().normalize() + ")";
    }
}
