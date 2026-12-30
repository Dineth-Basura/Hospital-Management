package com.hms.billing;

/** An invoice was paid (fully or in part) or cancelled, so what is owed on it changed. */
public record InvoiceSettledEvent(Long invoiceId, String reason) {
}
