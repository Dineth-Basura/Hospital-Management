package com.hms.billing;

import com.hms.billing.BillingDtos.*;
import com.hms.common.dto.PageResponse;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;

@RestController
@RequestMapping("/api/billing")
@RequiredArgsConstructor
@PreAuthorize("hasAnyRole('ADMIN','ACCOUNTANT','RECEPTIONIST')")
public class BillingController {

    private final BillingService service;

    @GetMapping("/unbilled-patients")
    public List<UnbilledPatient> unbilledPatients() {
        return service.unbilledPatients();
    }

    @GetMapping("/unbilled")
    public List<ChargeLine> unbilled(@RequestParam Long patientId) {
        return service.unbilled(patientId);
    }

    @GetMapping("/invoices")
    public PageResponse<InvoiceSummary> search(@RequestParam(required = false) String q,
                                               @RequestParam(required = false) InvoiceStatus status,
                                               @RequestParam(required = false) Long patientId,
                                               @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                               @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                                               @RequestParam(defaultValue = "0") int page,
                                               @RequestParam(defaultValue = "20") int size) {
        return service.search(q, status, patientId, from, to, page, size);
    }

    @GetMapping("/invoices/{id}")
    public InvoiceResponse get(@PathVariable Long id) {
        return service.get(id);
    }

    @PostMapping("/invoices")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMIN','ACCOUNTANT')")
    public InvoiceResponse create(@Valid @RequestBody CreateInvoiceRequest req) {
        return service.create(req);
    }

    @PostMapping("/invoices/{id}/payments")
    public InvoiceResponse pay(@PathVariable Long id, @Valid @RequestBody PaymentRequest req) {
        return service.pay(id, req);
    }

    @PatchMapping("/invoices/{id}/cancel")
    @PreAuthorize("hasAnyRole('ADMIN','ACCOUNTANT')")
    public InvoiceResponse cancel(@PathVariable Long id) {
        return service.cancel(id);
    }
}
