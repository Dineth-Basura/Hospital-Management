package com.hms.emr;

import com.hms.pharmacy.Medicine;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

@Getter
@Setter
@Entity
@Table(name = "prescription_items")
public class PrescriptionItem {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "prescription_id", nullable = false, foreignKey = @ForeignKey(name = "fk_rx_item_rx"))
    private Prescription prescription;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "medicine_id", nullable = false, foreignKey = @ForeignKey(name = "fk_rx_item_medicine"))
    private Medicine medicine;

    @Column(nullable = false, length = 60)
    private String dosage;

    @Column(nullable = false, length = 60)
    private String frequency;

    @Column(name = "duration_days", nullable = false)
    private int durationDays;

    @Column(nullable = false)
    private int quantity;

    @Column(name = "dispensed_quantity", nullable = false)
    private int dispensedQuantity;

    @Column(length = 255)
    private String instructions;

    public int remaining() {
        return quantity - dispensedQuantity;
    }
}
