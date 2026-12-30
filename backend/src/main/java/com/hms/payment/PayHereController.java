package com.hms.payment;

import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.util.HtmlUtils;

import java.net.URI;
import java.util.Map;

/**
 * PayHere's side of the payment flow: the page that sends the patient to PayHere's checkout, the pages PayHere sends
 * the patient back to, and PayHere's server-to-server notification (the only thing that marks a payment as paid).
 */
@RestController
public class PayHereController {

    private final OnlinePaymentService service;

    public PayHereController(OnlinePaymentService service) {
        this.service = service;
    }

    /** Public: PayHere calls this; the md5sig is checked before anything changes. */
    @PostMapping(path = "/api/payments/payhere/notify", consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE)
    public ResponseEntity<Void> notify(@RequestParam Map<String, String> params) {
        return switch (service.handleNotification(params)) {
            case ACCEPTED, DUPLICATE -> ResponseEntity.ok().build();
            case UNKNOWN_ORDER -> ResponseEntity.notFound().build();
            case INVALID_SIGNATURE, MISMATCH -> ResponseEntity.badRequest().build();
        };
    }

    /** Opened by the app: posts the signed checkout form to PayHere. The link is tied to one pending payment. */
    @GetMapping(path = "/pay/{token}", produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> checkout(@PathVariable String token) {
        Map<String, String> fields = service.checkoutFields(token);
        if (fields == null) {
            return page(HttpStatus.GONE, "This payment link has expired or was already used.",
                    "<p><a href=\"/#/portal/payments\">Back to My payments</a></p>");
        }
        StringBuilder form = new StringBuilder();
        form.append("<form id=\"f\" method=\"post\" action=\"").append(HtmlUtils.htmlEscape(service.checkoutUrl())).append("\">");
        fields.forEach((k, v) -> form.append("<input type=\"hidden\" name=\"").append(HtmlUtils.htmlEscape(k))
                .append("\" value=\"").append(HtmlUtils.htmlEscape(v == null ? "" : v)).append("\">"));
        form.append("<button type=\"submit\">Continue to PayHere</button></form>")
                .append("<script>document.getElementById('f').submit();</script>");
        return page(HttpStatus.OK, "Taking you to PayHere secure checkout…", form.toString());
    }

    @GetMapping("/pay/return")
    public ResponseEntity<Void> returned(@RequestParam(name = "order_id", required = false) String orderId) {
        return redirect(service.appPageFor(orderId, false));
    }

    @GetMapping("/pay/cancel")
    public ResponseEntity<Void> cancelled(@RequestParam(name = "order_id", required = false) String orderId) {
        return redirect(service.appPageFor(orderId, true));
    }

    private static ResponseEntity<Void> redirect(String target) {
        return ResponseEntity.status(HttpStatus.SEE_OTHER).location(URI.create(target)).build();
    }

    private static ResponseEntity<String> page(HttpStatus status, String title, String body) {
        String html = """
                <!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>MediCare HMS · Payment</title>
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <meta name="referrer" content="origin">
                <style>body{font-family:system-ui,Segoe UI,Arial,sans-serif;background:#f3f7fc;color:#0f172a;display:flex;
                align-items:center;justify-content:center;min-height:100vh;margin:0}main{background:#fff;padding:32px;
                border-radius:16px;box-shadow:0 8px 30px rgba(15,23,42,.08);max-width:420px;text-align:center}
                button{background:#0b84f3;color:#fff;border:0;border-radius:10px;padding:12px 20px;font-size:15px;
                cursor:pointer}a{color:#0b84f3}</style></head><body><main><h2>%s</h2>%s</main></body></html>
                """.formatted(HtmlUtils.htmlEscape(title), body);
        return ResponseEntity.status(status)
                .contentType(MediaType.TEXT_HTML)
                .cacheControl(CacheControl.noStore())
                .header(HttpHeaders.PRAGMA, "no-cache")
                // PayHere checks the Referer against the merchant's approved domains, so this page (and only this
                // page) sends its origin - never a path or query - instead of the app-wide no-referrer policy.
                .header("Referrer-Policy", "origin")
                .body(html);
    }
}
