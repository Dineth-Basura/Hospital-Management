package com.hms.donation;

import com.hms.payment.OnlinePayment;
import jakarta.validation.constraints.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

public final class DonationDtos {

    private DonationDtos() {
    }

    /** What the public donation page needs: purposes, smallest gift, and which ways to pay are ready. */
    public record DonationSettings(List<String> purposes, BigDecimal minAmount, String currency, boolean onlineAvailable,
                                   boolean sandbox, String bankDetails) {
    }

    public record DonationRequest(
            @NotNull @DecimalMax(value = "5000000", message = "Please contact the hospital for larger donations")
            @Digits(integer = 8, fraction = 2) BigDecimal amount,
            @NotBlank @Size(max = 60) String purpose,
            @Size(max = 100) String name,
            @Email @Size(max = 120) String email,
            @Pattern(regexp = "^$|^[+0-9 ()-]{7,30}$", message = "Invalid phone number") String phone,
            boolean anonymous,
            @Size(max = 300) String message,
            /* PAYHERE when left out, or CASH at reception. A bank slip has its own address. */
            OnlinePayment.Method method) {
    }

    /** The donor's own view, opened with the unguessable token. Holds no contact details. */
    public record PublicDonation(String token, String reference, String purpose, BigDecimal amount, String currency,
                                 OnlinePayment.Method method, OnlinePayment.Status status, String statusMessage,
                                 String donorName, Instant createdAt, Instant paidAt, String checkoutUrl,
                                 boolean simulateAvailable) {
    }

    /** For administrators and accountants only. */
    public record DonationRow(Long id, Long paymentId, String reference, String purpose, BigDecimal amount,
                              String currency, OnlinePayment.Method method, OnlinePayment.Status status,
                              boolean anonymous, String donorName, String email, String phone, String message,
                              Instant createdAt, Instant paidAt, String approvedBy) {
    }

    public record NamedAmount(String label, BigDecimal value, long count) {
    }

    public record DonationReport(LocalDate from, LocalDate to, BigDecimal received, long receivedCount,
                                 BigDecimal waiting, long waitingCount, BigDecimal average,
                                 List<NamedAmount> byPurpose, List<NamedAmount> byDay, List<DonationRow> rows) {
    }
}
