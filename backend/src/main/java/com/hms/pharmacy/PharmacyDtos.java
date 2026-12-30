package com.hms.pharmacy;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

public final class PharmacyDtos {
    private PharmacyDtos() {
    }

    public record MedicineRequest(@NotBlank @Size(max = 30) String code, @NotBlank @Size(max = 120) String name,
                                  @Size(max = 120) String genericName, @Size(max = 60) String category,
                                  @Size(max = 30) String form, @Size(max = 30) String strength,
                                  @Size(max = 120) String manufacturer,
                                  @NotNull @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal unitPrice,
                                  @Min(0) int reorderLevel, Boolean active) {
    }

    public record MedicineResponse(Long id, String code, String name, String genericName, String category, String form,
                                   String strength, String manufacturer, BigDecimal unitPrice, int reorderLevel,
                                   int stockQuantity, boolean lowStock, boolean active) {
        public static MedicineResponse from(Medicine m) {
            return new MedicineResponse(m.getId(), m.getCode(), m.getName(), m.getGenericName(), m.getCategory(),
                    m.getForm(), m.getStrength(), m.getManufacturer(), m.getUnitPrice(), m.getReorderLevel(),
                    m.getStockQuantity(), m.isLowStock(), m.isActive());
        }
    }

    public record BatchRequest(@NotBlank @Size(max = 40) String batchNo, @NotNull @Future LocalDate expiryDate,
                               @Min(1) @Max(1_000_000) int quantity,
                               @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal costPrice,
                               @Size(max = 120) String supplier) {
    }

    public record BatchResponse(Long id, Long medicineId, String medicineName, String batchNo, LocalDate expiryDate,
                                LocalDate receivedDate, int initialQuantity, int quantity, BigDecimal costPrice,
                                String supplier, boolean expired, long daysToExpiry) {
        public static BatchResponse from(MedicineBatch b) {
            long days = java.time.temporal.ChronoUnit.DAYS.between(LocalDate.now(), b.getExpiryDate());
            return new BatchResponse(b.getId(), b.getMedicine().getId(), b.getMedicine().getName(), b.getBatchNo(),
                    b.getExpiryDate(), b.getReceivedDate(), b.getInitialQuantity(), b.getQuantity(), b.getCostPrice(),
                    b.getSupplier(), days <= 0, days);
        }
    }

    public record AdjustRequest(@NotNull Long batchId, @NotNull Integer quantityChange,
                                @NotBlank @Size(max = 255) String reason) {
    }

    public record StockTransactionResponse(Long id, Long medicineId, String medicineName, String batchNo, String type,
                                           int quantity, String reference, String note, String performedBy,
                                           Instant at) {
        public static StockTransactionResponse from(StockTransaction t) {
            return new StockTransactionResponse(t.getId(), t.getMedicine().getId(), t.getMedicine().getName(),
                    t.getBatch() == null ? null : t.getBatch().getBatchNo(), t.getType().name(), t.getQuantity(),
                    t.getReference(), t.getNote(), t.getCreatedBy(), t.getCreatedAt());
        }
    }

    public record PharmacyAlerts(List<MedicineResponse> lowStock, List<BatchResponse> expiringSoon,
                                 List<BatchResponse> expired) {
    }

    public record DispenseLine(@NotNull Long itemId, @Min(0) int quantity) {
    }

    public record DispenseRequest(@NotEmpty @Valid List<DispenseLine> lines) {
    }
}
