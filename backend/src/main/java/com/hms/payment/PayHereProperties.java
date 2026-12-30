package com.hms.payment;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.util.StringUtils;

/**
 * PayHere merchant settings ({@code hms.payhere.*}). The merchant secret comes from the HMS_PAYHERE_SECRET
 * environment variable or the untracked file backend/config/payhere.local.properties; it is never logged or sent
 * to the app.
 */
@ConfigurationProperties(prefix = "hms.payhere")
public record PayHereProperties(String merchantId, String merchantSecret, boolean sandbox, String appId,
                                String appSecret) {

    static final String PLACEHOLDER = "PASTE_SANDBOX_SECRET_HERE";

    /** Tolerates the usual copy-paste slips: surrounding spaces or quotes. */
    public PayHereProperties {
        merchantId = clean(merchantId);
        merchantSecret = clean(merchantSecret);
        appId = clean(appId);
        appSecret = clean(appSecret);
    }

    /** True when a PayHere API key is set, so payments can be checked with PayHere directly. */
    public boolean retrievalConfigured() {
        return StringUtils.hasText(appId) && StringUtils.hasText(appSecret) && !appId.contains("PASTE_")
                && !appSecret.contains("PASTE_");
    }

    static String clean(String v) {
        if (v == null) {
            return null;
        }
        String s = v.strip();
        while (s.length() >= 2 && (s.startsWith("\"") && s.endsWith("\"") || s.startsWith("'") && s.endsWith("'"))) {
            s = s.substring(1, s.length() - 1).strip();
        }
        return s;
    }

    /** Why online payments cannot start, for the server log and staff; never contains the secret. Null when ready. */
    public String problem() {
        if (!StringUtils.hasText(merchantId)) {
            return "merchant id is empty (hms.payhere.merchant-id)";
        }
        if (!StringUtils.hasText(merchantSecret)) {
            return "merchant secret is not set (payhere.merchant-secret in backend/config/payhere.local.properties"
                    + " or HMS_PAYHERE_SECRET)";
        }
        if (merchantSecret.contains(PLACEHOLDER)) {
            return "merchant secret still holds the placeholder " + PLACEHOLDER;
        }
        if (merchantSecret.chars().anyMatch(Character::isWhitespace)) {
            return "merchant secret contains a space or line break";
        }
        return null;
    }

    /** True when a real merchant id and secret are set. */
    public boolean configured() {
        return problem() == null;
    }

    public String checkoutUrl() {
        return sandbox ? "https://sandbox.payhere.lk/pay/checkout" : "https://www.payhere.lk/pay/checkout";
    }

    /** Keeps the secret out of logs and error messages. */
    @Override
    public String toString() {
        return "PayHereProperties[merchantId=" + merchantId + ", sandbox=" + sandbox + ", secret="
                + (configured() ? "set" : "missing") + "]";
    }
}
