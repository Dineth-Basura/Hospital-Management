package com.hms.pharmacy;

import com.hms.common.entity.BaseEntity;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

@Getter
@Setter
@Entity
@Table(name = "stock_transactions", indexes = @Index(name = "idx_stock_tx_medicine", columnList = "medicine_id"))
public class StockTransaction extends BaseEntity {

    public enum Type { RECEIVE, DISPENSE, ADJUST, EXPIRED_WRITE_OFF }

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "medicine_id", nullable = false, foreignKey = @ForeignKey(name = "fk_stock_tx_medicine"))
    private Medicine medicine;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "batch_id", foreignKey = @ForeignKey(name = "fk_stock_tx_batch"))
    private MedicineBatch batch;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private Type type;

    /** Positive for stock in, negative for stock out. */
    @Column(nullable = false)
    private int quantity;

    @Column(length = 60)
    private String reference;

    @Column(length = 255)
    private String note;
}
