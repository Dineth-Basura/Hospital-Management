package com.hms.donation;

import com.hms.common.crypto.EncryptedStringConverter;
import com.hms.common.entity.BaseEntity;
import com.hms.payment.OnlinePayment;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;

/** Who gave a donation and what for; the money itself is its {@link OnlinePayment}. Donor details are encrypted. */
@Getter
@Setter
@Entity
@Table(name = "donations")
public class Donation extends BaseEntity {

    /** Unguessable handle for the public thank-you page. */
    @Column(nullable = false, unique = true, length = 64)
    private String token;

    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "payment_id", nullable = false, unique = true, foreignKey = @ForeignKey(name = "fk_donation_payment"))
    private OnlinePayment payment;

    @Column(nullable = false, length = 60)
    private String purpose;

    @Column(nullable = false)
    private boolean anonymous;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(name = "donor_name", columnDefinition = "TEXT")
    private String donorName;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(columnDefinition = "TEXT")
    private String email;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(columnDefinition = "TEXT")
    private String phone;

    @Convert(converter = EncryptedStringConverter.class)
    @Column(columnDefinition = "TEXT")
    private String message;
}
