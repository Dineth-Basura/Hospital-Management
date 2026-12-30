package com.hms.billing;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;

public final class BillingDtos {
    private BillingDtos() {
    }

    /** An unbilled service that can be added to an invoice. */
    public record ChargeLine(String sourceType, Long sourceId, ChargeCategory category, String description,
                             int quantity, BigDecimal unitPrice, BigDecimal amount, Instant date) {
    }

    public record ChargeRef(@NotBlank String sourceType, @NotNull Long sourceId) {
    }

    public record ManualItem(@NotBlank @Size(max = 255) String description, ChargeCategory category,
                             @Min(1) @Max(10000) int quantity,
                             @NotNull @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal unitPrice) {
    }

    public record CreateInvoiceRequest(@NotNull Long patientId, @Valid List<ChargeRef> charges,
                                       @Valid List<ManualItem> extraItems,
                                       @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal discount,
                                       @DecimalMin("0.00") @DecimalMax("100.00") BigDecimal taxPercent,
                                       @Size(max = 500) String notes) {
    }

    public record PaymentRequest(@NotNull @DecimalMin("0.01") @Digits(integer = 10, fraction = 2) BigDecimal amount,
                                 @NotNull PaymentMethod method, @Size(max = 60) String reference) {
    }

    public record ItemResponse(Long id, ChargeCategory category, String description, int quantity,
                               BigDecimal unitPrice, BigDecimal amount) {
    }

    public record PaymentResponse(Long id, String receiptNo, BigDecimal amount, PaymentMethod method,
                                  String reference, Instant paidAt, String receivedBy) {
        public static PaymentResponse from(Payment p) {
            return new PaymentResponse(p.getId(), p.getReceiptNo(), p.getAmount(), p.getMethod(), p.getReference(),
                    p.getPaidAt(), p.getReceivedBy());
        }
    }

    public record InvoiceSummary(Long id, String invoiceNo, Long patientId, String patientNo, String patientName,
                                 InvoiceStatus status, BigDecimal total, BigDecimal paidAmount, BigDecimal balance,
                                 Instant createdAt) {
        public static InvoiceSummary from(Invoice i) {
            return new InvoiceSummary(i.getId(), i.getInvoiceNo(), i.getPatient().getId(), i.getPatient().getPatientNo(),
                    i.getPatient().getFullName(), i.getStatus(), i.getTotal(), i.getPaidAmount(), i.getBalance(),
                    i.getCreatedAt());
        }
    }

    public record InvoiceResponse(Long id, String invoiceNo, Long patientId, String patientNo, String patientName,
                                  String patientPhone, InvoiceStatus status, BigDecimal subtotal, BigDecimal discount,
                                  BigDecimal taxPercent, BigDecimal taxAmount, BigDecimal total, BigDecimal paidAmount,
                                  BigDecimal balance, String notes, String createdBy, Instant createdAt,
                                  List<ItemResponse> items, List<PaymentResponse> payments) {
        public static InvoiceResponse from(Invoice i) {
            return new InvoiceResponse(i.getId(), i.getInvoiceNo(), i.getPatient().getId(), i.getPatient().getPatientNo(),
                    i.getPatient().getFullName(), i.getPatient().getPhone(), i.getStatus(), i.getSubtotal(),
                    i.getDiscount(), i.getTaxPercent(), i.getTaxAmount(), i.getTotal(), i.getPaidAmount(),
                    i.getBalance(), i.getNotes(), i.getCreatedBy(), i.getCreatedAt(),
                    i.getItems().stream().map(it -> new ItemResponse(it.getId(), it.getCategory(), it.getDescription(),
                            it.getQuantity(), it.getUnitPrice(), it.getAmount())).toList(),
                    i.getPayments().stream().map(PaymentResponse::from).toList());
        }
    }

    /** A patient with completed services that are not on an invoice yet ("ready to bill"). */
    public record UnbilledPatient(Long patientId, String patientNo, String patientName, int items, BigDecimal total,
                                  Instant oldest) {
    }
}
