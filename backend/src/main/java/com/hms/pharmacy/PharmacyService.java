package com.hms.pharmacy;

import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.emr.Prescription;
import com.hms.emr.PrescriptionItem;
import com.hms.emr.PrescriptionRepository;
import com.hms.emr.PrescriptionStatus;
import com.hms.pharmacy.PharmacyDtos.*;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

@Service
@RequiredArgsConstructor
public class PharmacyService {

    public static final int EXPIRY_WARNING_DAYS = 60;

    private final MedicineRepository medicines;
    private final MedicineBatchRepository batches;
    private final StockTransactionRepository transactions;
    private final DispensationRepository dispensations;
    private final PrescriptionRepository prescriptions;

    @Transactional(readOnly = true)
    public PageResponse<MedicineResponse> search(String q, boolean lowStock, boolean activeOnly, int page, int size) {
        return PageResponse.of(medicines.search(StringUtils.hasText(q) ? q.trim() : null, lowStock, activeOnly,
                Pages.of(page, size, Sort.by("name"))), MedicineResponse::from);
    }

    @Transactional(readOnly = true)
    public MedicineResponse get(Long id) {
        return MedicineResponse.from(find(id));
    }

    @Transactional
    public MedicineResponse create(MedicineRequest req) {
        if (medicines.existsByCodeIgnoreCase(req.code().trim())) {
            throw new BusinessException("Medicine code already exists");
        }
        Medicine m = new Medicine();
        apply(m, req);
        return MedicineResponse.from(medicines.save(m));
    }

    @Transactional
    public MedicineResponse update(Long id, MedicineRequest req) {
        Medicine m = find(id);
        if (!m.getCode().equalsIgnoreCase(req.code().trim()) && medicines.existsByCodeIgnoreCase(req.code().trim())) {
            throw new BusinessException("Medicine code already exists");
        }
        apply(m, req);
        return MedicineResponse.from(m);
    }

    @Transactional(readOnly = true)
    public List<BatchResponse> batches(Long medicineId) {
        find(medicineId);
        return batches.findByMedicineIdOrderByExpiryDateAsc(medicineId).stream().map(BatchResponse::from).toList();
    }

    @Transactional
    public BatchResponse receive(Long medicineId, BatchRequest req) {
        Medicine m = medicines.findByIdForUpdate(medicineId)
                .orElseThrow(() -> new ResourceNotFoundException("Medicine", medicineId));
        if (batches.existsByMedicineIdAndBatchNoIgnoreCase(medicineId, req.batchNo().trim())) {
            throw new BusinessException("Batch number already exists for this medicine");
        }
        MedicineBatch b = new MedicineBatch();
        b.setMedicine(m);
        b.setBatchNo(req.batchNo().trim().toUpperCase());
        b.setExpiryDate(req.expiryDate());
        b.setReceivedDate(LocalDate.now());
        b.setInitialQuantity(req.quantity());
        b.setQuantity(req.quantity());
        b.setCostPrice(req.costPrice());
        b.setSupplier(req.supplier());
        batches.save(b);
        m.setStockQuantity(m.getStockQuantity() + req.quantity());
        record(m, b, StockTransaction.Type.RECEIVE, req.quantity(), b.getBatchNo(), "Stock received");
        return BatchResponse.from(b);
    }

    @Transactional
    public MedicineResponse adjust(Long medicineId, AdjustRequest req) {
        Medicine m = medicines.findByIdForUpdate(medicineId)
                .orElseThrow(() -> new ResourceNotFoundException("Medicine", medicineId));
        MedicineBatch b = batch(req.batchId(), medicineId);
        int next = b.getQuantity() + req.quantityChange();
        if (req.quantityChange() == 0 || next < 0) {
            throw new BusinessException("Adjustment would make batch stock negative");
        }
        b.setQuantity(next);
        m.setStockQuantity(m.getStockQuantity() + req.quantityChange());
        record(m, b, StockTransaction.Type.ADJUST, req.quantityChange(), b.getBatchNo(), req.reason());
        return MedicineResponse.from(m);
    }

    @Transactional
    public MedicineResponse writeOffExpired(Long medicineId, Long batchId) {
        Medicine m = medicines.findByIdForUpdate(medicineId)
                .orElseThrow(() -> new ResourceNotFoundException("Medicine", medicineId));
        MedicineBatch b = batch(batchId, medicineId);
        if (b.getExpiryDate().isAfter(LocalDate.now())) {
            throw new BusinessException("Batch has not expired yet");
        }
        if (b.getQuantity() == 0) {
            throw new BusinessException("Batch has no remaining stock");
        }
        int qty = b.getQuantity();
        b.setQuantity(0);
        m.setStockQuantity(m.getStockQuantity() - qty);
        record(m, b, StockTransaction.Type.EXPIRED_WRITE_OFF, -qty, b.getBatchNo(), "Expired stock disposed");
        return MedicineResponse.from(m);
    }

    @Transactional(readOnly = true)
    public PageResponse<StockTransactionResponse> transactions(Long medicineId, int page, int size) {
        return PageResponse.of(transactions.search(medicineId,
                Pages.of(page, size, Sort.by(Sort.Direction.DESC, "createdAt"))), StockTransactionResponse::from);
    }

    @Transactional(readOnly = true)
    public PharmacyAlerts alerts() {
        LocalDate today = LocalDate.now();
        List<BatchResponse> expiring = batches.findExpiringBy(today.plusDays(EXPIRY_WARNING_DAYS)).stream()
                .map(BatchResponse::from).toList();
        return new PharmacyAlerts(medicines.findLowStock().stream().map(MedicineResponse::from).toList(),
                expiring.stream().filter(b -> !b.expired()).toList(),
                expiring.stream().filter(BatchResponse::expired).toList());
    }

    /** Dispenses prescription items first-expiry-first-out across non-expired batches and records pharmacy charges. */
    @Transactional
    public Prescription dispense(Long prescriptionId, DispenseRequest req) {
        Prescription rx = prescriptions.findById(prescriptionId)
                .orElseThrow(() -> new ResourceNotFoundException("Prescription", prescriptionId));
        if (rx.getStatus() == PrescriptionStatus.DISPENSED || rx.getStatus() == PrescriptionStatus.CANCELLED) {
            throw new BusinessException("Prescription is already " + rx.getStatus().name().toLowerCase());
        }
        boolean any = false;
        for (DispenseLine line : req.lines()) {
            if (line.quantity() == 0) {
                continue;
            }
            PrescriptionItem item = rx.getItems().stream().filter(i -> i.getId().equals(line.itemId())).findFirst()
                    .orElseThrow(() -> new ResourceNotFoundException("Prescription item", line.itemId()));
            if (line.quantity() > item.remaining()) {
                throw new BusinessException("Cannot dispense more than prescribed for " + item.getMedicine().getName());
            }
            Medicine m = medicines.findByIdForUpdate(item.getMedicine().getId()).orElseThrow();
            int needed = line.quantity();
            List<MedicineBatch> available = batches.findDispensable(m.getId(), LocalDate.now());
            int availableQty = available.stream().mapToInt(MedicineBatch::getQuantity).sum();
            if (availableQty < needed) {
                throw new BusinessException("Insufficient non-expired stock for " + m.getName()
                        + " (available " + availableQty + ")");
            }
            for (MedicineBatch b : available) {
                if (needed == 0) {
                    break;
                }
                int take = Math.min(needed, b.getQuantity());
                b.setQuantity(b.getQuantity() - take);
                needed -= take;
                record(m, b, StockTransaction.Type.DISPENSE, -take, rx.getPrescriptionNo(), "Dispensed");
            }
            m.setStockQuantity(m.getStockQuantity() - line.quantity());
            item.setDispensedQuantity(item.getDispensedQuantity() + line.quantity());

            Dispensation d = new Dispensation();
            d.setPatient(rx.getPatient());
            d.setPrescription(rx);
            d.setMedicine(m);
            d.setQuantity(line.quantity());
            d.setUnitPrice(m.getUnitPrice());
            d.setAmount(m.getUnitPrice().multiply(BigDecimal.valueOf(line.quantity())));
            dispensations.save(d);
            any = true;
        }
        if (!any) {
            throw new BusinessException("Enter a quantity to dispense for at least one item");
        }
        boolean complete = rx.getItems().stream().allMatch(i -> i.remaining() == 0);
        rx.setStatus(complete ? PrescriptionStatus.DISPENSED : PrescriptionStatus.PARTIALLY_DISPENSED);
        return rx;
    }

    public Medicine find(Long id) {
        return medicines.findById(id).orElseThrow(() -> new ResourceNotFoundException("Medicine", id));
    }

    private MedicineBatch batch(Long batchId, Long medicineId) {
        return batches.findById(batchId).filter(b -> b.getMedicine().getId().equals(medicineId))
                .orElseThrow(() -> new ResourceNotFoundException("Batch", batchId));
    }

    private void record(Medicine m, MedicineBatch b, StockTransaction.Type type, int qty, String ref, String note) {
        StockTransaction t = new StockTransaction();
        t.setMedicine(m);
        t.setBatch(b);
        t.setType(type);
        t.setQuantity(qty);
        t.setReference(ref);
        t.setNote(note);
        transactions.save(t);
    }

    private void apply(Medicine m, MedicineRequest req) {
        m.setCode(req.code().trim().toUpperCase());
        m.setName(req.name().trim());
        m.setGenericName(req.genericName());
        m.setCategory(req.category());
        m.setForm(req.form());
        m.setStrength(req.strength());
        m.setManufacturer(req.manufacturer());
        m.setUnitPrice(req.unitPrice());
        m.setReorderLevel(req.reorderLevel());
        m.setActive(req.active() == null || req.active());
    }
}
