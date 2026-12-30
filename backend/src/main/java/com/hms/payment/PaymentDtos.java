package com.hms.payment;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

public final class PaymentDtos {

    private PaymentDtos() {
    }

    /**
     * A patient's payment. {@code checkoutUrl} (relative, e.g. /pay/abc) opens PayHere's checkout while an online
     * payment is pending; {@code simulateAvailable} is true only in sandbox with the developer simulator turned on.
     * {@code orderId} is also the reference code shown to reception for cash and bank slip payments.
     */
    public record PaymentResponse(Long id, String orderId, OnlinePayment.Purpose purpose, String description,
                                  BigDecimal amount, String currency, OnlinePayment.Method method,
                                  OnlinePayment.Status status, String statusMessage,
                                  Long appointmentId, List<Long> labTestIds, Long invoiceId, Instant createdAt, Instant expiresAt,
                                  Instant paidAt, String payherePaymentId, String checkoutUrl,
                                  boolean simulateAvailable, boolean checkoutOpened) {
    }

    /** What the app needs to know before asking a patient to pay. */
    public record PaymentSettings(boolean required, boolean configured, boolean sandbox, boolean simulateAvailable,
                                  int holdMinutes, int cashHoldHours, String bankDetails, String message) {
    }

    /** Completed lab tests the patient still has to pay for before seeing the results. */
    public record LabDue(List<Long> labTestIds, BigDecimal amount, String currency, int count,
                         PaymentResponse waiting) {
    }

    /** Optional details typed with a bank slip. */
    public record SlipDetails(@Size(max = 80) String bank, @Size(max = 60) String reference,
                              @org.springframework.format.annotation.DateTimeFormat(
                                      iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) LocalDate paidOn) {
    }

    /** A payment as staff see it in the approval, refund and unconfirmed lists. */
    public record StaffPayment(Long id, String orderId, OnlinePayment.Purpose purpose, String description,
                               BigDecimal amount, String currency, OnlinePayment.Method method,
                               OnlinePayment.Status status, String statusMessage, Long patientId, String patientNo,
                               String payerName, String payerPhone, Long appointmentId, Long invoiceId,
                               Instant createdAt, Instant expiresAt, Instant paidAt, String payherePaymentId,
                               boolean checkoutOpened, boolean hasSlip, String slipName, String slipType,
                               String slipBank, String slipReference, LocalDate slipDate, String decidedBy,
                               Instant decidedAt, String decisionNote) {
    }

    public record RejectPaymentRequest(@NotBlank @Size(max = 200) String reason) {
    }

    /** {@code payherePaymentId} is the number shown for the payment in the PayHere dashboard. */
    public record ConfirmPayHereRequest(@NotBlank @Size(min = 4, max = 40) String payherePaymentId) {
    }

    /** {@code refunded} false closes the case without giving money back; the note says why. */
    public record RefundRequest(@NotNull Boolean refunded, @NotBlank @Size(max = 200) String note) {
    }

    public record PaymentCounts(long toApprove, long refundsDue, long unconfirmed) {
    }
}
