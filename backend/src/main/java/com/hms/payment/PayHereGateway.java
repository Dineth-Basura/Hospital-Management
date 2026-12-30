package com.hms.payment;

import org.springframework.stereotype.Component;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.Map;

/**
 * PayHere checkout signing and notification verification (https://support.payhere.lk/api-&-mobile-sdk/checkout-api).
 * All hashing happens on the server; the merchant secret never leaves it.
 */
@Component
public class PayHereGateway {

    /** PayHere status_code for a successful payment. */
    public static final String STATUS_SUCCESS = "2";

    private final PayHereProperties props;

    public PayHereGateway(PayHereProperties props) {
        this.props = props;
    }

    public boolean configured() {
        return props.configured();
    }

    public String merchantId() {
        return props.merchantId();
    }

    public String checkoutUrl() {
        return props.checkoutUrl();
    }

    public boolean sandbox() {
        return props.sandbox();
    }

    /** "1500.00": two decimals, no grouping, as PayHere expects in both the hash and the form. */
    public static String formatAmount(BigDecimal amount) {
        return amount.setScale(2, RoundingMode.HALF_UP).toPlainString();
    }

    /** hash = UPPER(MD5(merchant_id + order_id + amount + currency + UPPER(MD5(merchant_secret)))). */
    public String checkoutHash(String orderId, BigDecimal amount, String currency) {
        return md5(props.merchantId() + orderId + formatAmount(amount) + currency + secretHash());
    }

    /**
     * md5sig = UPPER(MD5(merchant_id + order_id + payhere_amount + payhere_currency + status_code
     * + UPPER(MD5(merchant_secret)))). Compared in constant time.
     */
    public boolean validNotification(Map<String, String> p) {
        if (!configured()) {
            return false;
        }
        String expected = notificationSignature(p.get("merchant_id"), p.get("order_id"), p.get("payhere_amount"),
                p.get("payhere_currency"), p.get("status_code"));
        String given = p.getOrDefault("md5sig", "");
        return props.merchantId().equals(p.get("merchant_id"))
                && MessageDigest.isEqual(expected.getBytes(StandardCharsets.US_ASCII),
                given.toUpperCase().getBytes(StandardCharsets.US_ASCII));
    }

    /** Signs a notification the way PayHere does; used to verify and by the sandbox-only simulator. */
    String notificationSignature(String merchantId, String orderId, String amount, String currency, String status) {
        return md5(nz(merchantId) + nz(orderId) + nz(amount) + nz(currency) + nz(status) + secretHash());
    }

    private String secretHash() {
        return md5(props.merchantSecret().trim());
    }

    private static String nz(String s) {
        return s == null ? "" : s;
    }

    static String md5(String s) {
        try {
            byte[] d = MessageDigest.getInstance("MD5").digest(s.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().withUpperCase().formatHex(d);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
