package com.hms.payment;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.util.StringUtils;

/**
 * Online payment settings ({@code hms.payments.*}).
 *
 * @param enabled      patients must pay online before booking and before seeing lab reports
 * @param holdMinutes  how long a booked slot is held while the patient pays
 * @param devSimulate  sandbox only: lets a patient confirm a payment without PayHere reaching this server
 * @param appUrl       address patients use to open the app (PayHere sends them back here)
 * @param cashHoldHours how long a booking is kept while the patient comes to reception to pay in cash
 * @param bankDetails  account details shown to people who pay by bank transfer and upload the slip
 * @param publicUrl    address PayHere's servers can reach for the payment notification (defaults to appUrl)
 */
@ConfigurationProperties(prefix = "hms.payments")
public record PaymentProperties(boolean enabled, int holdMinutes, boolean devSimulate, String appUrl, String publicUrl,
                                int cashHoldHours, String bankDetails) {

    public PaymentProperties {
        holdMinutes = holdMinutes <= 0 ? 15 : holdMinutes;
        cashHoldHours = cashHoldHours <= 0 ? 24 : cashHoldHours;
        appUrl = trimSlash(StringUtils.hasText(appUrl) ? appUrl : "http://localhost:8080");
        publicUrl = StringUtils.hasText(publicUrl) ? siteAddress(publicUrl) : appUrl;
    }

    /**
     * Reduces what was pasted to "scheme://host[:port]": tolerates quotes, spaces and the rest of ngrok's
     * "Forwarding https://x.ngrok-free.app -> http://localhost:8080" line.
     */
    static String siteAddress(String pasted) {
        String s = PayHereProperties.clean(pasted);
        java.util.regex.Matcher m = java.util.regex.Pattern.compile("https?://[^\\s/\"'>]+").matcher(s);
        return m.find() ? m.group() : trimSlash(s);
    }

    private static String trimSlash(String url) {
        String u = url.trim();
        return u.endsWith("/") ? u.substring(0, u.length() - 1) : u;
    }
}
