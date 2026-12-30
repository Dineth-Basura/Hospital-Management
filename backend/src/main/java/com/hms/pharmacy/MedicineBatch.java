package com.hms.pharmacy;

import com.hms.common.entity.BaseEntity;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.math.BigDecimal;
import java.time.LocalDate;

@Getter
@Setter
@Entity
@Table(name = "medicine_batches",
        uniqueConstraints = @UniqueConstraint(name = "uk_batch_medicine_no", columnNames = {"medicine_id", "batch_no"}),
        indexes = @Index(name = "idx_batch_expiry", columnList = "expiry_date"))
public class MedicineBatch extends BaseEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "medicine_id", nullable = false, foreignKey = @ForeignKey(name = "fk_batch_medicine"))
    private Medicine medicine;

    @Column(name = "batch_no", nullable = false, length = 40)
    private String batchNo;

    @Column(name = "expiry_date", nullable = false)
    private LocalDate expiryDate;

    @Column(name = "received_date", nullable = false)
    private LocalDate receivedDate;

    @Column(name = "initial_quantity", nullable = false)
    private int initialQuantity;

    @Column(nullable = false)
    private int quantity;

    @Column(name = "cost_price", precision = 12, scale = 2)
    private BigDecimal costPrice;

    @Column(length = 120)
    private String supplier;
}
