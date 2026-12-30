package com.hms.donation;

import com.hms.audit.AuditService;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.common.storage.SecureFileStore;
import com.hms.donation.DonationDtos.*;
import com.hms.payment.OnlinePayment;
import com.hms.payment.OnlinePaymentService;
import com.hms.payment.PaymentDtos.PaymentResponse;
import com.hms.payment.PaymentDtos.SlipDetails;
import com.hms.security.CurrentUser;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.security.SecureRandom;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/** Donations from the public site. Paid through the same PayHere flow, in cash at reception or by bank slip; seen only by admin and accounts. */
@Service
@RequiredArgsConstructor
public class DonationService {

    private static final SecureRandom RANDOM = new SecureRandom();

    private final DonationRepository donations;
    private final OnlinePaymentService payments;
    private final AuditService audit;

    @Value("${hms.donations.purposes:General fund,Equipment,Patient care fund}")
    private List<String> purposes = List.of("General fund", "Equipment", "Patient care fund");

    @Value("${hms.donations.min-amount:100}")
    private BigDecimal minAmount = new BigDecimal("100");

    public DonationSettings settings() {
        var s = payments.settings();
        return new DonationSettings(purposes, minAmount, "LKR", s.configured(), s.sandbox(), s.bankDetails());
    }

    /** {@code file} null: PayHere or cash, as asked. Otherwise the slip of a bank transfer already made. */
    @Transactional
    public PublicDonation start(DonationRequest req, SecureFileStore.Checked file, SlipDetails slip) {
        OnlinePayment.Method method = file != null ? OnlinePayment.Method.BANK_SLIP
                : req.method() == null ? OnlinePayment.Method.PAYHERE : req.method();
        if (file == null && method == OnlinePayment.Method.BANK_SLIP) {
            throw new BusinessException("Please attach the bank slip");
        }
        if (req.amount().compareTo(minAmount) < 0) {
            throw new BusinessException("The smallest donation is LKR " + minAmount.toPlainString());
        }
        String purpose = purposes.stream().filter(p -> p.equalsIgnoreCase(req.purpose().trim())).findFirst()
                .orElseThrow(() -> new BusinessException("Please choose one of the listed purposes"));
        Donation d = new Donation();
        byte[] t = new byte[24];
        RANDOM.nextBytes(t);
        d.setToken(HexFormat.of().formatHex(t));
        d.setPurpose(purpose);
        d.setAnonymous(req.anonymous());
        // Anonymous means nothing about the donor is kept at all.
        if (!req.anonymous()) {
            d.setDonorName(text(req.name()));
            d.setEmail(text(req.email()));
            d.setPhone(text(req.phone()));
        }
        d.setMessage(text(req.message()));
        d.setPayment(payments.startDonation(req.amount().setScale(2, RoundingMode.HALF_UP), purpose, method, file,
                slip));
        return toPublic(donations.save(d));
    }

    private static String text(String v) {
        return StringUtils.hasText(v) ? v.trim() : null;
    }

    @Transactional(readOnly = true)
    public PublicDonation get(String token) {
        return toPublic(find(token));
    }

    @Transactional
    public PublicDonation simulate(String token) {
        Donation d = find(token);
        payments.simulateDonation(d.getPayment().getId());
        return toPublic(d);
    }

    @Transactional(readOnly = true)
    public Long paymentId(String token) {
        return find(token).getPayment().getId();
    }

    private Donation find(String token) {
        if (token == null || token.length() != 48) {
            throw new ResourceNotFoundException("Donation", 0L);
        }
        return donations.findByToken(token).orElseThrow(() -> new ResourceNotFoundException("Donation", 0L));
    }

    private PublicDonation toPublic(Donation d) {
        OnlinePayment p = d.getPayment();
        PaymentResponse r = payments.toResponse(p);
        return new PublicDonation(d.getToken(), p.getOrderId(), d.getPurpose(), p.getAmount(), p.getCurrency(),
                p.getMethod(), p.getStatus(), p.getStatusMessage(), d.getDonorName(), p.getCreatedAt(), p.getPaidAt(),
                r.checkoutUrl(), r.simulateAvailable());
    }

    // ---------------------------------------------------------------- admin and accounts

    /** The donations of a period with totals; each view is written to the audit log because it shows donor details. */
    @Transactional(readOnly = true)
    public DonationReport report(LocalDate from, LocalDate to, String purpose, OnlinePayment.Status status,
                                 OnlinePayment.Method method, boolean export) {
        ZoneId zone = ZoneId.systemDefault();
        List<Donation> found = donations.search(from.atStartOfDay(zone).toInstant(),
                to.plusDays(1).atStartOfDay(zone).toInstant(), text(purpose), status, method);
        List<Donation> received = found.stream().filter(d -> d.getPayment().getStatus() == OnlinePayment.Status.SUCCESS).toList();
        List<Donation> waiting = found.stream()
                .filter(d -> d.getPayment().getStatus() == OnlinePayment.Status.PENDING_VERIFICATION).toList();
        BigDecimal total = sum(received);
        Map<String, List<Donation>> byPurpose = new TreeMap<>();
        Map<String, List<Donation>> byDay = new TreeMap<>();
        for (Donation d : received) {
            byPurpose.computeIfAbsent(d.getPurpose(), k -> new java.util.ArrayList<>()).add(d);
            byDay.computeIfAbsent(d.getCreatedAt().atZone(zone).toLocalDate().toString(),
                    k -> new java.util.ArrayList<>()).add(d);
        }
        audit.record(CurrentUser.username().orElse("system"), export ? "DONATIONS_EXPORT" : "DONATIONS_VIEW", "Donation",
                null, from + " to " + to + (purpose == null ? "" : ", purpose " + purpose)
                        + (status == null ? "" : ", status " + status) + (method == null ? "" : ", method " + method)
                        + ", " + found.size() + " rows", null);
        return new DonationReport(from, to, total, received.size(), sum(waiting), waiting.size(),
                received.isEmpty() ? BigDecimal.ZERO
                        : total.divide(BigDecimal.valueOf(received.size()), 2, RoundingMode.HALF_UP),
                named(byPurpose), named(byDay), found.stream().limit(1000).map(DonationService::toRow).toList());
    }

    private static List<NamedAmount> named(Map<String, List<Donation>> groups) {
        return groups.entrySet().stream().map(e -> new NamedAmount(e.getKey(), sum(e.getValue()), e.getValue().size())).toList();
    }

    private static BigDecimal sum(List<Donation> list) {
        return list.stream().map(d -> d.getPayment().getAmount()).reduce(BigDecimal.ZERO, BigDecimal::add);
    }

    private static DonationRow toRow(Donation d) {
        OnlinePayment p = d.getPayment();
        return new DonationRow(d.getId(), p.getId(), p.getOrderId(), d.getPurpose(), p.getAmount(), p.getCurrency(),
                p.getMethod(), p.getStatus(), d.isAnonymous(), d.getDonorName(), d.getEmail(), d.getPhone(),
                d.getMessage(), d.getCreatedAt(), p.getPaidAt(), p.getDecidedBy());
    }
}
