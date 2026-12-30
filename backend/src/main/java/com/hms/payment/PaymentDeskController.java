package com.hms.payment;

import com.hms.payment.PaymentDtos.*;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;

/** "Payments to approve", "PayHere not confirmed" and "Refunds due" for reception, accounts and administrators. */
@RestController
@RequestMapping("/api/payments")
@RequiredArgsConstructor
@PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST','ACCOUNTANT')")
public class PaymentDeskController {

    private final PaymentDeskService service;
    private final PaymentVerifier verifier;

    @GetMapping("/to-approve")
    public List<StaffPayment> toApprove() {
        return service.toApprove();
    }

    @GetMapping("/refunds-due")
    public List<StaffPayment> refundsDue() {
        return service.refundsDue();
    }

    @GetMapping("/unconfirmed")
    public List<StaffPayment> unconfirmed() {
        return service.unconfirmed();
    }

    @GetMapping("/counts")
    public PaymentCounts counts() {
        return service.counts();
    }

    @PostMapping("/{id}/approve")
    public StaffPayment approve(@PathVariable Long id) {
        return service.approve(id);
    }

    @PostMapping("/{id}/reject")
    public StaffPayment reject(@PathVariable Long id, @Valid @RequestBody RejectPaymentRequest req) {
        return service.reject(id, req.reason());
    }

    /** Asks PayHere again about an unconfirmed payment (needs a PayHere API key). */
    @PostMapping("/{id}/check")
    public Map<String, Object> check(@PathVariable Long id) {
        return Map.of("available", verifier.available(), "confirmed", verifier.check(id));
    }

    /** Needs access to the PayHere dashboard, so reception cannot do this. */
    @PostMapping("/{id}/confirm-payhere")
    @PreAuthorize("hasAnyRole('ADMIN','ACCOUNTANT')")
    public StaffPayment confirmPayHere(@PathVariable Long id, @Valid @RequestBody ConfirmPayHereRequest req) {
        return service.confirmPayHere(id, req.payherePaymentId());
    }

    @PostMapping("/{id}/refund")
    @PreAuthorize("hasAnyRole('ADMIN','ACCOUNTANT')")
    public StaffPayment refund(@PathVariable Long id, @Valid @RequestBody RefundRequest req) {
        return service.closeRefund(id, req.refunded(), req.note());
    }

    @GetMapping("/{id}/slip")
    public ResponseEntity<byte[]> slip(@PathVariable Long id) {
        PaymentDeskService.Slip s = service.slip(id);
        return ResponseEntity.ok().contentType(MediaType.parseMediaType(s.contentType()))
                .header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment()
                        .filename(s.name(), StandardCharsets.UTF_8).build().toString())
                .header("X-Content-Type-Options", "nosniff")
                .body(s.data());
    }
}
