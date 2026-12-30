package com.hms.payment;

import com.hms.common.entity.BaseEntity;
import com.hms.patient.Patient;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.Arrays;
import java.util.List;

/**
 * A payment made through the portal or the public site: a consultation fee, lab report fees, a
 * hospital invoice or a donation. Paid on
 * PayHere, in cash at reception, or by bank transfer with an uploaded slip; the last two count only after staff
 * approve them.
 */
@Getter
@Setter
@Entity
@Table(name = "online_payments", indexes = {
        @Index(name = "idx_opay_patient", columnList = "patient_id"),
        @Index(name = "idx_opay_status_expiry", columnList = "status, expires_at")})
public class OnlinePayment extends BaseEntity {

    public enum Purpose { APPOINTMENT, LAB, DONATION, INVOICE }

    public enum Method { PAYHERE, CASH, BANK_SLIP }

    public enum Status {
        PENDING, SUCCESS, FAILED, CANCELED, EXPIRED,
        /** Cash or bank slip: waiting for reception, accounts or an administrator to approve. */
        PENDING_VERIFICATION,
        REJECTED,
        /** Money was received but the service cannot be given; staff refund it by hand. */
        REFUND_DUE,
        REFUNDED;

        /** The money was received at some point; the payment must never be taken again. */
        public boolean received() {
            return this == SUCCESS || this == REFUND_DUE || this == REFUNDED;
        }
    }

    /** Sent to PayHere as order_id; unique and not guessable from other ids. */
    @Column(name = "order_id", nullable = false, unique = true, length = 40)
    private String orderId;

    /** One-time handle in the checkout link (/pay/{token}); cleared once used. */
    @Column(name = "checkout_token", unique = true, length = 64)
    private String checkoutToken;

    /** Null for donations. */
    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "patient_id")
    private Patient patient;

    @Column(nullable = false, length = 20, columnDefinition = "varchar(20) not null default 'PAYHERE'")
    @Enumerated(EnumType.STRING)
    private Method method = Method.PAYHERE;

    @Column(nullable = false, length = 20, columnDefinition = "varchar(20) not null")
    @Enumerated(EnumType.STRING)
    private Purpose purpose;

    @Column(nullable = false, length = 20, columnDefinition = "varchar(20) not null")
    @Enumerated(EnumType.STRING)
    private Status status = Status.PENDING;

    @Column(name = "appointment_id")
    private Long appointmentId;

    /** Comma-separated lab test ids paid for (LAB payments). */
    @Column(name = "lab_test_ids", length = 500)
    private String labTestIds;

    @Column(nullable = false, length = 200)
    private String description;

    @Column(nullable = false, precision = 12, scale = 2)
    private BigDecimal amount;

    @Column(nullable = false, length = 3)
    private String currency = "LKR";

    @Column(name = "payhere_payment_id", length = 40)
    private String payherePaymentId;

    @Column(name = "payhere_method", length = 20)
    private String payhereMethod;

    @Column(name = "status_message", length = 255)
    private String statusMessage;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    @Column(name = "paid_at")
    private Instant paidAt;

    /** The invoice this payment created, or the existing invoice it pays (INVOICE payments). */
    @Column(name = "invoice_id")
    private Long invoiceId;

    /** When the payer was first sent to PayHere; tells staff which unconfirmed payments may have been paid. */
    @Column(name = "checkout_opened_at")
    private Instant checkoutOpenedAt;

    @Column(name = "slip_name", length = 255)
    private String slipName;

    @Column(name = "slip_stored", length = 64)
    private String slipStored;

    @Column(name = "slip_type", length = 100)
    private String slipType;

    @Column(name = "slip_bank", length = 80)
    private String slipBank;

    @Column(name = "slip_reference", length = 60)
    private String slipReference;

    @Column(name = "slip_date")
    private java.time.LocalDate slipDate;

    /** Who approved, rejected or refunded it, when, and why. */
    @Column(name = "decided_by", length = 50)
    private String decidedBy;

    @Column(name = "decided_at")
    private Instant decidedAt;

    @Column(name = "decision_note", length = 255)
    private String decisionNote;

    public List<Long> labTestIdList() {
        if (labTestIds == null || labTestIds.isBlank()) {
            return List.of();
        }
        return Arrays.stream(labTestIds.split(",")).map(String::trim).map(Long::valueOf).toList();
    }
}
