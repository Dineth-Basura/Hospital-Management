package com.hms.payment;

import com.hms.appointment.AppointmentService;
import com.hms.audit.AuditService;
import com.hms.billing.BillingService;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.common.storage.SecureFileStore;
import com.hms.donation.Donation;
import com.hms.donation.DonationRepository;
import com.hms.lab.LabTest;
import com.hms.lab.LabTestRepository;
import com.hms.patient.Patient;
import com.hms.payment.PaymentDtos.PaymentCounts;
import com.hms.payment.PaymentDtos.StaffPayment;
import com.hms.security.CurrentUser;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;
import java.util.List;

/** Staff side of portal payments: approving cash and bank slips, unconfirmed PayHere payments and refunds. */
@Service
@RequiredArgsConstructor
public class PaymentDeskService {

    private static final Duration UNCONFIRMED_WINDOW = Duration.ofDays(30);

    private final OnlinePaymentRepository payments;
    private final OnlinePaymentService service;
    private final AppointmentService appointments;
    private final LabTestRepository labTests;
    private final DonationRepository donations;
    private final BillingService billing;
    private final SecureFileStore files;
    private final AuditService audit;

    @Transactional(readOnly = true)
    public List<StaffPayment> toApprove() {
        return payments.findByStatusOrderByCreatedAtAsc(OnlinePayment.Status.PENDING_VERIFICATION).stream()
                .map(this::toStaff).toList();
    }

    @Transactional(readOnly = true)
    public List<StaffPayment> refundsDue() {
        return payments.findByStatusOrderByCreatedAtAsc(OnlinePayment.Status.REFUND_DUE).stream()
                .map(this::toStaff).toList();
    }

    /** PayHere payments that were started in the last 30 days, never confirmed, and whose service is still unpaid. */
    @Transactional(readOnly = true)
    public List<StaffPayment> unconfirmed() {
        return payments.findUnconfirmed(Instant.now().minus(UNCONFIRMED_WINDOW)).stream()
                .filter(this::stillUnpaid).map(this::toStaff).toList();
    }

    private boolean stillUnpaid(OnlinePayment p) {
        return switch (p.getPurpose()) {
            case LAB -> labTests.findAllById(p.labTestIdList()).stream().anyMatch(t -> !t.isPaidOnline() && !t.isBilled());
            case APPOINTMENT -> payments.findByAppointmentId(p.getAppointmentId()).stream()
                    .noneMatch(o -> o.getStatus().received());
            case DONATION, INVOICE -> true;
        };
    }

    @Transactional(readOnly = true)
    public PaymentCounts counts() {
        return new PaymentCounts(payments.countByStatus(OnlinePayment.Status.PENDING_VERIFICATION),
                payments.countByStatus(OnlinePayment.Status.REFUND_DUE),
                unconfirmed().stream().filter(StaffPayment::checkoutOpened).count());
    }

    /** Approving twice changes nothing the second time. */
    @Transactional
    public StaffPayment approve(Long id) {
        OnlinePayment p = lock(id);
        if (p.getStatus().received()) {
            return toStaff(p);
        }
        if (p.getStatus() != OnlinePayment.Status.PENDING_VERIFICATION) {
            throw new BusinessException("This payment is not waiting for approval any more. Please refresh the list.");
        }
        decide(p, null);
        service.succeed(p);
        log("PAYMENT_APPROVED", p, p.getStatus() == OnlinePayment.Status.REFUND_DUE ? "refund due" : null);
        return toStaff(p);
    }

    @Transactional
    public StaffPayment reject(Long id, String reason) {
        OnlinePayment p = lock(id);
        if (p.getStatus() != OnlinePayment.Status.PENDING_VERIFICATION) {
            throw new BusinessException("This payment is not waiting for approval any more. Please refresh the list.");
        }
        decide(p, reason);
        p.setStatus(OnlinePayment.Status.REJECTED);
        p.setStatusMessage(reason.trim());
        if (p.getPurpose() == OnlinePayment.Purpose.APPOINTMENT) {
            // The patient gets time to pay another way before the slot is released.
            appointments.holdUntil(p.getAppointmentId(), Instant.now().plus(service.retryHold()));
        }
        log("PAYMENT_REJECTED", p, reason);
        return toStaff(p);
    }

    /**
     * A PayHere payment that never got confirmed automatically: staff found it in the PayHere dashboard and enter its
     * payment number.
     */
    @Transactional
    public StaffPayment confirmPayHere(Long id, String payherePaymentId) {
        OnlinePayment p = lock(id);
        if (p.getStatus().received()) {
            return toStaff(p);
        }
        if (p.getMethod() != OnlinePayment.Method.PAYHERE) {
            throw new BusinessException("This is not a PayHere payment");
        }
        p.setPayherePaymentId(payherePaymentId.trim());
        decide(p, "Found in the PayHere dashboard");
        service.succeed(p);
        log("PAYMENT_CONFIRMED", p, "PayHere no. " + p.getPayherePaymentId() + " entered by staff");
        return toStaff(p);
    }

    /** The money was given back (by hand, e.g. in the PayHere dashboard), or staff decided not to refund it. */
    @Transactional
    public StaffPayment closeRefund(Long id, boolean refunded, String note) {
        OnlinePayment p = lock(id);
        if (p.getStatus() == OnlinePayment.Status.REFUNDED) {
            return toStaff(p);
        }
        if (p.getStatus() != OnlinePayment.Status.REFUND_DUE) {
            throw new BusinessException("This payment is not waiting for a refund any more. Please refresh the list.");
        }
        decide(p, note);
        if (refunded) {
            p.setStatus(OnlinePayment.Status.REFUNDED);
            p.setStatusMessage("Refunded: " + note.trim());
            // A lab report paid twice was still delivered once, so its invoice stays.
            if (p.getInvoiceId() != null && p.getPurpose() == OnlinePayment.Purpose.APPOINTMENT) {
                billing.recordRefund(p.getInvoiceId(), note.trim(), p.getDecidedBy());
            }
        } else {
            p.setStatus(OnlinePayment.Status.SUCCESS);
            p.setStatusMessage("Not refunded: " + note.trim());
        }
        log(refunded ? "PAYMENT_REFUNDED" : "REFUND_DECLINED", p, note);
        return toStaff(p);
    }

    public record Slip(String name, String contentType, byte[] data) {
    }

    @Transactional(readOnly = true)
    public Slip slip(Long id) {
        OnlinePayment p = payments.findById(id).filter(x -> x.getSlipStored() != null)
                .orElseThrow(() -> new ResourceNotFoundException("Bank slip", id));
        return new Slip(p.getSlipName(), p.getSlipType(),
                files.read(OnlinePaymentService.SLIP_FOLDER, p.getSlipStored(), "Bank slip", id));
    }

    private OnlinePayment lock(Long id) {
        return payments.findByIdForUpdate(id).orElseThrow(() -> new ResourceNotFoundException("Payment", id));
    }

    private static void decide(OnlinePayment p, String note) {
        p.setDecidedBy(CurrentUser.username().orElse("system"));
        p.setDecidedAt(Instant.now());
        p.setDecisionNote(note == null ? null : note.trim());
    }

    private void log(String action, OnlinePayment p, String extra) {
        audit.record(p.getDecidedBy(), action, "OnlinePayment", p.getId(), p.getPurpose() + " " + p.getMethod() + " "
                + PayHereGateway.formatAmount(p.getAmount()) + " " + p.getCurrency() + " ref " + p.getOrderId()
                + (extra == null ? "" : " - " + extra), null);
    }

    private StaffPayment toStaff(OnlinePayment p) {
        Patient pt = p.getPatient();
        String name;
        String phone = null;
        if (pt != null) {
            name = pt.getFullName();
            phone = pt.getPhone();
        } else if (CurrentUser.hasRole("ADMIN") || CurrentUser.hasRole("ACCOUNTANT")) {
            Donation d = donations.findByPaymentId(p.getId()).orElse(null);
            name = d == null || d.getDonorName() == null ? "Anonymous donor" : d.getDonorName();
            phone = d == null ? null : d.getPhone();
        } else {
            name = "Donor";
        }
        return new StaffPayment(p.getId(), p.getOrderId(), p.getPurpose(), p.getDescription(), p.getAmount(),
                p.getCurrency(), p.getMethod(), p.getStatus(), p.getStatusMessage(), pt == null ? null : pt.getId(),
                pt == null ? null : pt.getPatientNo(), name, phone, p.getAppointmentId(), p.getInvoiceId(),
                p.getCreatedAt(), p.getExpiresAt(), p.getPaidAt(), p.getPayherePaymentId(),
                p.getCheckoutOpenedAt() != null, p.getSlipStored() != null, p.getSlipName(), p.getSlipType(),
                p.getSlipBank(), p.getSlipReference(), p.getSlipDate(), p.getDecidedBy(), p.getDecidedAt(),
                p.getDecisionNote());
    }
}
