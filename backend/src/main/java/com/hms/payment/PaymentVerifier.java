package com.hms.payment;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Checks unconfirmed payments with PayHere itself, so a payment counts even when PayHere's notification never
 * arrived. Does nothing unless a PayHere API key is set. PayHere is called outside any database transaction.
 */
@Service
public class PaymentVerifier {

    private static final Duration MIN_INTERVAL = Duration.ofSeconds(10);
    private static final int PER_RUN = 10;

    private final OnlinePaymentService payments;
    private final PayHereRetrieval retrieval;
    private final Map<Long, Instant> lastCheck = new ConcurrentHashMap<>();

    public PaymentVerifier(OnlinePaymentService payments, PayHereRetrieval retrieval) {
        this.payments = payments;
        this.retrieval = retrieval;
    }

    public boolean available() {
        return retrieval.configured();
    }

    /** Asks PayHere about one payment (at most once every 10 seconds); true when it is now confirmed. */
    public boolean check(Long paymentId) {
        if (!retrieval.configured()) {
            return false;
        }
        Instant now = Instant.now();
        Instant last = lastCheck.get(paymentId);
        if (last != null && last.plus(MIN_INTERVAL).isAfter(now)) {
            return false;
        }
        lastCheck.put(paymentId, now);
        String orderId = payments.orderToVerify(paymentId);
        return orderId != null && retrieval.find(orderId).map(r -> payments.confirmFromPayHere(orderId, r)).orElse(false);
    }

    @Scheduled(fixedDelayString = "PT1M", initialDelayString = "PT20S")
    void checkRecent() {
        if (!retrieval.configured()) {
            return;
        }
        lastCheck.values().removeIf(t -> t.isBefore(Instant.now().minus(Duration.ofHours(1))));
        payments.idsToVerify(Duration.ofHours(24)).stream().limit(PER_RUN).forEach(this::check);
    }
}
