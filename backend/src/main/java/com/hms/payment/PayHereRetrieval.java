package com.hms.payment;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.math.BigDecimal;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.Optional;

/**
 * Asks PayHere whether an order was paid (Payment Retrieval API,
 * https://support.payhere.lk/api-&-mobile-sdk/retrieval-api). This confirms payments even when PayHere's
 * notification could not reach this server, e.g. because the ngrok tunnel was not running. Optional: needs the App ID
 * and App Secret of a PayHere API key (payhere.app-id / payhere.app-secret). Neither is ever logged.
 */
@Component
public class PayHereRetrieval {

    private static final Logger log = LoggerFactory.getLogger(PayHereRetrieval.class);

    /** A payment PayHere has received for an order. */
    public record Received(String paymentId, BigDecimal amount, String currency, String method) {
    }

    private final PayHereProperties props;
    private final ObjectMapper json = new ObjectMapper();
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
    private String token;
    private Instant tokenUntil = Instant.EPOCH;

    public PayHereRetrieval(PayHereProperties props) {
        this.props = props;
    }

    public boolean configured() {
        return props.retrievalConfigured();
    }

    /** Signs in to PayHere with the API key. Null when it works, otherwise the reason (never contains the key). */
    public String problem() {
        try {
            accessToken();
            return null;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return "interrupted";
        } catch (IllegalStateException e) {
            return e.getMessage();
        } catch (Exception e) {
            return "PayHere could not be reached (" + e.getClass().getSimpleName() + ")";
        }
    }

    /** The received payment for this order, or empty when PayHere has none (or could not be asked). */
    public Optional<Received> find(String orderId) {
        if (!configured()) {
            return Optional.empty();
        }
        try {
            HttpResponse<String> r = http.send(HttpRequest.newBuilder(URI.create(base() + "/payment/search?order_id="
                            + URLEncoder.encode(orderId, StandardCharsets.UTF_8)))
                    .timeout(Duration.ofSeconds(10)).header("Authorization", "Bearer " + accessToken())
                    .header("Content-Type", "application/json").GET().build(), HttpResponse.BodyHandlers.ofString());
            if (r.statusCode() != 200) {
                if (r.statusCode() == 401) {
                    tokenUntil = Instant.EPOCH;
                }
                log.warn("PayHere retrieval answered {} for order {}", r.statusCode(), orderId);
                return Optional.empty();
            }
            return parse(json.readTree(r.body()), orderId);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return Optional.empty();
        } catch (Exception e) {
            log.warn("PayHere retrieval failed for order {}: {}", orderId, e.getClass().getSimpleName());
            return Optional.empty();
        }
    }

    static Optional<Received> parse(JsonNode body, String orderId) {
        for (JsonNode p : body.path("data")) {
            if ("RECEIVED".equals(p.path("status").asString("")) && orderId.equals(p.path("order_id").asString(""))) {
                return Optional.of(new Received(p.path("payment_id").asString(""),
                        new BigDecimal(p.path("amount").asString("0")), p.path("currency").asString(""),
                        p.path("payment_method").path("method").asString("")));
            }
        }
        return Optional.empty();
    }

    private synchronized String accessToken() throws Exception {
        if (token != null && Instant.now().isBefore(tokenUntil)) {
            return token;
        }
        String basic = Base64.getEncoder().encodeToString(
                (props.appId() + ":" + props.appSecret()).getBytes(StandardCharsets.UTF_8));
        HttpResponse<String> r = http.send(HttpRequest.newBuilder(URI.create(base() + "/oauth/token"))
                .timeout(Duration.ofSeconds(10)).header("Authorization", "Basic " + basic)
                .header("Content-Type", "application/x-www-form-urlencoded")
                .POST(HttpRequest.BodyPublishers.ofString("grant_type=client_credentials")).build(),
                HttpResponse.BodyHandlers.ofString());
        JsonNode n = json.readTree(r.body());
        String t = n.path("access_token").asString("");
        if (r.statusCode() != 200 || t.isEmpty()) {
            throw new IllegalStateException("token request refused with " + r.statusCode());
        }
        token = t;
        tokenUntil = Instant.now().plusSeconds(Math.max(30, n.path("expires_in").asInt(300) - 30));
        return token;
    }

    private String base() {
        return (props.sandbox() ? "https://sandbox.payhere.lk" : "https://www.payhere.lk") + "/merchant/v1";
    }
}
