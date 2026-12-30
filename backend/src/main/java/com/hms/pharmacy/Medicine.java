package com.hms.pharmacy;

import com.hms.common.entity.BaseEntity;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

import java.math.BigDecimal;

@Getter
@Setter
@Entity
@Table(name = "medicines", indexes = @Index(name = "idx_medicines_name", columnList = "name"))
public class Medicine extends BaseEntity {

    @Column(nullable = false, unique = true, length = 30)
    private String code;

    @Column(nullable = false, length = 120)
    private String name;

    @Column(name = "generic_name", length = 120)
    private String genericName;

    @Column(length = 60)
    private String category;

    @Column(length = 30)
    private String form;

    @Column(length = 30)
    private String strength;

    @Column(length = 120)
    private String manufacturer;

    @Column(name = "unit_price", nullable = false, precision = 12, scale = 2)
    private BigDecimal unitPrice;

    @Column(name = "reorder_level", nullable = false)
    private int reorderLevel;

    /** Sum of remaining quantity across batches; maintained transactionally by the stock service. */
    @Column(name = "stock_quantity", nullable = false)
    private int stockQuantity;

    @Column(nullable = false)
    private boolean active = true;

    public boolean isLowStock() {
        return stockQuantity <= reorderLevel;
    }
}
