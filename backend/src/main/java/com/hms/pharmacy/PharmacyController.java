package com.hms.pharmacy;

import com.hms.common.dto.PageResponse;
import com.hms.pharmacy.PharmacyDtos.*;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/pharmacy")
@RequiredArgsConstructor
public class PharmacyController {

    private final PharmacyService service;

    /** Doctors need the medicine list to write prescriptions. */
    @GetMapping("/medicines")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST','DOCTOR')")
    public PageResponse<MedicineResponse> search(@RequestParam(required = false) String q,
                                                 @RequestParam(defaultValue = "false") boolean lowStock,
                                                 @RequestParam(defaultValue = "false") boolean activeOnly,
                                                 @RequestParam(defaultValue = "0") int page,
                                                 @RequestParam(defaultValue = "20") int size) {
        return service.search(q, lowStock, activeOnly, page, size);
    }

    @GetMapping("/medicines/{id}")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST','DOCTOR')")
    public MedicineResponse get(@PathVariable Long id) {
        return service.get(id);
    }

    @PostMapping("/medicines")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public MedicineResponse create(@Valid @RequestBody MedicineRequest req) {
        return service.create(req);
    }

    @PutMapping("/medicines/{id}")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public MedicineResponse update(@PathVariable Long id, @Valid @RequestBody MedicineRequest req) {
        return service.update(id, req);
    }

    @GetMapping("/medicines/{id}/batches")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public List<BatchResponse> batches(@PathVariable Long id) {
        return service.batches(id);
    }

    @PostMapping("/medicines/{id}/batches")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public BatchResponse receive(@PathVariable Long id, @Valid @RequestBody BatchRequest req) {
        return service.receive(id, req);
    }

    @PostMapping("/medicines/{id}/adjust")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public MedicineResponse adjust(@PathVariable Long id, @Valid @RequestBody AdjustRequest req) {
        return service.adjust(id, req);
    }

    @PostMapping("/medicines/{id}/batches/{batchId}/write-off")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public MedicineResponse writeOff(@PathVariable Long id, @PathVariable Long batchId) {
        return service.writeOffExpired(id, batchId);
    }

    @GetMapping("/transactions")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public PageResponse<StockTransactionResponse> transactions(@RequestParam(required = false) Long medicineId,
                                                               @RequestParam(defaultValue = "0") int page,
                                                               @RequestParam(defaultValue = "20") int size) {
        return service.transactions(medicineId, page, size);
    }

    @GetMapping("/alerts")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public PharmacyAlerts alerts() {
        return service.alerts();
    }
}
