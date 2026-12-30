package com.hms.payment;

import com.hms.appointment.Appointment;
import com.hms.appointment.AppointmentClosedEvent;
import com.hms.appointment.AppointmentService;
import com.hms.appointment.AppointmentStatus;
import com.hms.audit.AuditService;
import com.hms.billing.BillingService;
import com.hms.billing.BillingService.OnlineCharge;
import com.hms.billing.ChargeCategory;
import com.hms.billing.BillingDtos.InvoiceResponse;
import com.hms.billing.BillingDtos.PaymentRequest;
import com.hms.billing.InvoiceItemRepository;
import com.hms.billing.InvoiceSettledEvent;
import com.hms.billing.InvoiceStatus;
import com.hms.billing.PaymentMethod;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.common.storage.SecureFileStore;
import com.hms.donation.Donation;
import com.hms.donation.DonationRepository;
import com.hms.lab.LabDtos.LabTestResponse;
import com.hms.lab.LabTest;
import com.hms.lab.LabTestRepository;
import com.hms.lab.LabTestStatus;
import com.hms.patient.Patient;
import com.hms.payment.PaymentDtos.LabDue;
import com.hms.payment.PaymentDtos.PaymentResponse;
import com.hms.payment.PaymentDtos.PaymentSettings;
import com.hms.payment.PaymentDtos.SlipDetails;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.event.EventListener;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.math.BigDecimal;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.util.*;
import java.util.stream.Collectors;

/**
 * Payments made through the portal and the public site: consultation fees before an online booking goes to the doctor,
 * lab report fees before a patient can see the results, hospital invoices and donations. A PayHere payment counts once PayHere confirms
 * it (signed notification or a lookup with PayHere); cash and bank slips count once staff approve them.
 */
@Service
public class OnlinePaymentService {

    private static final Logger log = LoggerFactory.getLogger(OnlinePaymentService.class);
    private static final SecureRandom RANDOM = new SecureRandom();
    static final String NOT_CONFIGURED = "Online payments are not configured yet. Please contact the hospital.";
    static final String SLIP_FOLDER = "payment-slips";
    /** A new try after a rejected cash or slip payment keeps the slot this long. */
    private static final Duration RETRY_HOLD = Duration.ofHours(3);
    private static final int MAX_OPEN_CASH_BOOKINGS = 3;
    /** How long a cash code works when no booked time depends on it. */
    private static final Duration CASH_CODE_VALID = Duration.ofDays(14);

    private final OnlinePaymentRepository payments;
    private final PayHereGateway gateway;
    private final PaymentProperties props;
    private final AppointmentService appointments;
    private final LabTestRepository labTests;
    private final InvoiceItemRepository invoiceItems;
    private final BillingService billing;
    private final AuditService audit;
    private final SecureFileStore files;
    private final DonationRepository donations;

    public OnlinePaymentService(OnlinePaymentRepository payments, PayHereGateway gateway, PaymentProperties props,
                                AppointmentService appointments, LabTestRepository labTests,
                                InvoiceItemRepository invoiceItems, BillingService billing, AuditService audit,
                                SecureFileStore files, DonationRepository donations) {
        this.payments = payments;
        this.gateway = gateway;
        this.props = props;
        this.appointments = appointments;
        this.labTests = labTests;
        this.invoiceItems = invoiceItems;
        this.billing = billing;
        this.audit = audit;
        this.files = files;
        this.donations = donations;
    }

    // ---------------------------------------------------------------- settings

    public boolean required() {
        return props.enabled();
    }

    public boolean simulateAvailable() {
        return props.enabled() && props.devSimulate() && gateway.sandbox() && gateway.configured();
    }

    public PaymentSettings settings() {
        String message = !props.enabled() ? null
                : gateway.configured() ? null : NOT_CONFIGURED;
        return new PaymentSettings(props.enabled(), gateway.configured(), gateway.sandbox(), simulateAvailable(),
                props.holdMinutes(), props.cashHoldHours(), props.bankDetails(), message);
    }

    /** 503 when payments are required but the merchant secret is missing. */
    public void requireConfigured() {
        if (props.enabled() && !gateway.configured()) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, NOT_CONFIGURED);
        }
    }

    // ---------------------------------------------------------------- starting payments

    /** When a new unpaid booking gives its slot back. */
    public Instant newHold() {
        return Instant.now().plus(Duration.ofMinutes(props.holdMinutes()));
    }

    /** Creates (or reuses) the pending PayHere payment for a booking that is waiting for payment. */
    @Transactional
    public PaymentResponse startForAppointment(Patient patient, Appointment a) {
        requireConfigured();
        requirePayable(patient, a);
        refuseWhileSlipIsChecked(openFor(a.getId()));
        for (OnlinePayment existing : payments.findByAppointmentIdAndStatus(a.getId(), OnlinePayment.Status.PENDING)) {
            if (existing.getExpiresAt().isAfter(Instant.now())) {
                return toResponse(existing);
            }
        }
        // Changing from cash to card: the cash request is withdrawn and the normal payment window starts again.
        boolean hadCash = withdraw(openFor(a.getId()), "Changed to online payment");
        if (hadCash) {
            appointments.holdUntil(a.getId(), newHold());
        }
        OnlinePayment p = newPayment(patient, OnlinePayment.Purpose.APPOINTMENT, OnlinePayment.Method.PAYHERE,
                a.getFee(), describe(a));
        p.setAppointmentId(a.getId());
        // The payment window ends with the slot hold.
        p.setExpiresAt(a.getHoldUntil() != null ? a.getHoldUntil()
                : (a.getCreatedAt() == null ? Instant.now() : a.getCreatedAt())
                .plus(Duration.ofMinutes(props.holdMinutes())));
        return toResponse(payments.save(p));
    }

    /**
     * "Pay at reception" (no slip) or a bank transfer with its slip, for a booking. The slot stays reserved, but
     * nothing is confirmed until staff approve the payment.
     */
    @Transactional
    public PaymentResponse payManually(Patient patient, Appointment a, SecureFileStore.Checked slip, SlipDetails details) {
        requirePayable(patient, a);
        List<OnlinePayment> open = openFor(a.getId());
        refuseWhileSlipIsChecked(open);
        if (slip == null) {
            for (OnlinePayment p : open) {
                if (p.getMethod() == OnlinePayment.Method.CASH) {
                    return toResponse(p);
                }
            }
            if (payments.countByPatientIdAndPurposeAndMethodAndStatus(patient.getId(),
                    OnlinePayment.Purpose.APPOINTMENT, OnlinePayment.Method.CASH,
                    OnlinePayment.Status.PENDING_VERIFICATION) >= MAX_OPEN_CASH_BOOKINGS) {
                throw new BusinessException("You already have " + MAX_OPEN_CASH_BOOKINGS
                        + " bookings waiting to be paid at reception. Please pay for one of them first or pay online.");
            }
        }
        withdraw(open, "Changed to another payment method");
        closePendingPayHere(payments.findByAppointmentIdAndStatus(a.getId(), OnlinePayment.Status.PENDING));
        Instant start = a.getAppointmentDate().atTime(a.getStartTime()).atZone(java.time.ZoneId.systemDefault()).toInstant();
        Instant cashUntil = Instant.now().plus(Duration.ofHours(props.cashHoldHours()));
        OnlinePayment p = newManual(patient, OnlinePayment.Purpose.APPOINTMENT, a.getFee(), describe(a), slip, details);
        p.setAppointmentId(a.getId());
        p.setExpiresAt(slip == null && cashUntil.isBefore(start) ? cashUntil : start);
        appointments.holdUntil(a.getId(), p.getExpiresAt());
        return toResponse(payments.save(p));
    }

    private static String describe(Appointment a) {
        return "Consultation with " + a.getDoctor().getFullName() + " on " + a.getAppointmentDate() + " at "
                + a.getStartTime();
    }

    private static void requirePayable(Patient patient, Appointment a) {
        if (!a.getPatient().getId().equals(patient.getId())) {
            throw new ResourceNotFoundException("Appointment", a.getId());
        }
        if (a.getStatus() != AppointmentStatus.PENDING_PAYMENT) {
            throw new BusinessException(a.getStatus() == AppointmentStatus.CANCELLED
                    ? "This booking was released because it was not paid in time. Please book again."
                    : "This appointment is already paid or does not need a payment.");
        }
    }

    private List<OnlinePayment> openFor(Long appointmentId) {
        return payments.findByAppointmentIdAndStatus(appointmentId, OnlinePayment.Status.PENDING_VERIFICATION);
    }

    private List<OnlinePayment> openLab(Long patientId) {
        return payments.findByPatientIdAndPurposeAndStatus(patientId, OnlinePayment.Purpose.LAB,
                OnlinePayment.Status.PENDING_VERIFICATION);
    }

    private static void refuseWhileSlipIsChecked(List<OnlinePayment> open) {
        if (open.stream().anyMatch(p -> p.getMethod() == OnlinePayment.Method.BANK_SLIP)) {
            throw new BusinessException("Your bank slip is being checked by reception. You do not need to pay again.");
        }
    }

    /** Withdraws cash requests; a bank slip is never withdrawn because money may already have been sent. */
    private static boolean withdraw(List<OnlinePayment> open, String why) {
        boolean any = false;
        for (OnlinePayment p : open) {
            if (p.getMethod() == OnlinePayment.Method.CASH && p.getStatus() == OnlinePayment.Status.PENDING_VERIFICATION) {
                p.setStatus(OnlinePayment.Status.CANCELED);
                p.setStatusMessage(why);
                any = true;
            }
        }
        return any;
    }

    /** The checkout link stops working, but a payment PayHere confirms later still counts. */
    private static void closePendingPayHere(List<OnlinePayment> pending) {
        for (OnlinePayment p : pending) {
            p.setStatus(OnlinePayment.Status.CANCELED);
            p.setStatusMessage("Changed to another payment method");
            p.setCheckoutToken(null);
        }
    }

    /** The patient gave up an unpaid booking. A slip already sent stays for staff to check and refund. */
    @Transactional
    public void cancelOpenFor(Long appointmentId) {
        withdraw(openFor(appointmentId), "Booking cancelled by the patient");
        for (OnlinePayment p : payments.findByAppointmentIdAndStatus(appointmentId, OnlinePayment.Status.PENDING)) {
            p.setStatus(OnlinePayment.Status.CANCELED);
            p.setStatusMessage("Booking cancelled by the patient");
            p.setCheckoutToken(null);
        }
    }

    /** Lab tests that are completed but not yet paid (online or on an invoice), with the amount due. */
    @Transactional(readOnly = true)
    public LabDue labDue(Long patientId) {
        List<LabTest> due = dueLabTests(patientId);
        BigDecimal total = due.stream().map(LabTest::getPrice).reduce(BigDecimal.ZERO, BigDecimal::add);
        Instant since = Instant.now().minus(Duration.ofHours(24));
        // Something is already on its way: a slip or cash being checked, or a PayHere payment not confirmed yet.
        PaymentResponse waiting = due.isEmpty() ? null : payments.findByPatientIdOrderByCreatedAtDesc(patientId).stream()
                .filter(p -> p.getPurpose() == OnlinePayment.Purpose.LAB)
                .filter(p -> p.getStatus() == OnlinePayment.Status.PENDING_VERIFICATION
                        || p.getMethod() == OnlinePayment.Method.PAYHERE && p.getCheckoutOpenedAt() != null
                        && p.getCheckoutOpenedAt().isAfter(since)
                        && (p.getStatus() == OnlinePayment.Status.PENDING || p.getStatus() == OnlinePayment.Status.EXPIRED))
                .findFirst().map(this::toResponse).orElse(null);
        return new LabDue(due.stream().map(LabTest::getId).toList(), total, "LKR", due.size(), waiting);
    }

    /**
     * Starts the PayHere payment for all unpaid lab reports. An unfinished payment for the same reports is reused,
     * so pressing Pay again never throws away a payment that is still being confirmed.
     */
    @Transactional
    public PaymentResponse startForLab(Patient patient) {
        requireConfigured();
        List<LabTest> due = requireLabDue(patient);
        refuseWhileSlipIsChecked(openLab(patient.getId()));
        withdraw(openLab(patient.getId()), "Changed to online payment");
        String ids = ids(due);
        for (OnlinePayment old : payments.findByPatientIdAndPurposeAndStatus(patient.getId(),
                OnlinePayment.Purpose.LAB, OnlinePayment.Status.PENDING)) {
            if (ids.equals(old.getLabTestIds()) && old.getExpiresAt().isAfter(Instant.now().plusSeconds(60))) {
                return toResponse(old);
            }
            old.setStatus(OnlinePayment.Status.CANCELED);
            old.setStatusMessage("Replaced by a newer payment");
            old.setCheckoutToken(null);
        }
        OnlinePayment p = newPayment(patient, OnlinePayment.Purpose.LAB, OnlinePayment.Method.PAYHERE, total(due),
                describe(due));
        p.setLabTestIds(ids);
        p.setExpiresAt(Instant.now().plus(Duration.ofMinutes(30)));
        return toResponse(payments.save(p));
    }

    /** Lab reports paid in cash at reception or by bank slip; the reports open when staff approve the payment. */
    @Transactional
    public PaymentResponse payLabManually(Patient patient, SecureFileStore.Checked slip, SlipDetails details) {
        List<LabTest> due = requireLabDue(patient);
        List<OnlinePayment> open = openLab(patient.getId());
        refuseWhileSlipIsChecked(open);
        String ids = ids(due);
        if (slip == null) {
            for (OnlinePayment p : open) {
                if (p.getMethod() == OnlinePayment.Method.CASH && ids.equals(p.getLabTestIds())) {
                    return toResponse(p);
                }
            }
        }
        withdraw(open, "Replaced by a newer payment");
        closePendingPayHere(payments.findByPatientIdAndPurposeAndStatus(patient.getId(), OnlinePayment.Purpose.LAB,
                OnlinePayment.Status.PENDING));
        OnlinePayment p = newManual(patient, OnlinePayment.Purpose.LAB, total(due), describe(due), slip, details);
        p.setLabTestIds(ids);
        p.setExpiresAt(Instant.now().plus(CASH_CODE_VALID));
        return toResponse(payments.save(p));
    }

    private List<LabTest> requireLabDue(Patient patient) {
        List<LabTest> due = dueLabTests(patient.getId());
        if (due.isEmpty()) {
            throw new BusinessException("There are no completed lab reports waiting for payment.");
        }
        return due;
    }

    private static String ids(List<LabTest> tests) {
        return tests.stream().map(LabTest::getId).sorted().map(String::valueOf).collect(Collectors.joining(","));
    }

    private static BigDecimal total(List<LabTest> tests) {
        return tests.stream().map(LabTest::getPrice).reduce(BigDecimal.ZERO, BigDecimal::add);
    }

    private static String describe(List<LabTest> tests) {
        return truncate("Lab report" + (tests.size() > 1 ? "s" : "") + ": "
                + tests.stream().map(t -> t.getTestType().getName()).collect(Collectors.joining(", ")), 200);
    }

    /**
     * What is still owed on a hospital invoice, paid in cash at reception. The invoice stays unpaid until staff approve
     * the payment.
     */
    @Transactional
    public PaymentResponse payInvoiceInCash(Patient patient, InvoiceResponse invoice) {
        if (!invoice.patientId().equals(patient.getId())) {
            throw new ResourceNotFoundException("Invoice", invoice.id());
        }
        if (invoice.status() != InvoiceStatus.UNPAID && invoice.status() != InvoiceStatus.PARTIALLY_PAID) {
            throw new BusinessException("This invoice does not need a payment.");
        }
        List<OnlinePayment> open = openInvoice(invoice.id());
        for (OnlinePayment p : open) {
            if (p.getAmount().compareTo(invoice.balance()) == 0) {
                return toResponse(p);
            }
        }
        withdraw(open, "Replaced by a newer payment");
        OnlinePayment p = newManual(patient, OnlinePayment.Purpose.INVOICE, invoice.balance(),
                "Invoice " + invoice.invoiceNo(), null, null);
        p.setInvoiceId(invoice.id());
        p.setExpiresAt(Instant.now().plus(CASH_CODE_VALID));
        return toResponse(payments.save(p));
    }

    private List<OnlinePayment> openInvoice(Long invoiceId) {
        return payments.findByInvoiceIdAndPurposeAndStatus(invoiceId, OnlinePayment.Purpose.INVOICE,
                OnlinePayment.Status.PENDING_VERIFICATION);
    }

    /** The invoice was paid or cancelled in Billing: a cash code for the old balance must not be taken any more. */
    @EventListener
    @Transactional
    public void onInvoiceSettled(InvoiceSettledEvent e) {
        withdraw(openInvoice(e.invoiceId()), e.reason());
    }

    /** A donation: on PayHere, in cash at reception, or by bank transfer when a slip is given. */
    @Transactional
    public OnlinePayment startDonation(BigDecimal amount, String purpose, OnlinePayment.Method method,
                                       SecureFileStore.Checked slip, SlipDetails details) {
        String description = truncate("Donation - " + purpose, 200);
        OnlinePayment p;
        if (method == OnlinePayment.Method.PAYHERE) {
            if (!gateway.configured()) {
                throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, NOT_CONFIGURED);
            }
            p = newPayment(null, OnlinePayment.Purpose.DONATION, OnlinePayment.Method.PAYHERE, amount, description);
            p.setExpiresAt(Instant.now().plus(Duration.ofMinutes(30)));
        } else {
            p = newManual(null, OnlinePayment.Purpose.DONATION, amount, description, slip, details);
            p.setExpiresAt(Instant.now().plus(slip == null ? CASH_CODE_VALID : Duration.ofDays(60)));
        }
        return payments.save(p);
    }

    private OnlinePayment newManual(Patient patient, OnlinePayment.Purpose purpose, BigDecimal amount,
                                    String description, SecureFileStore.Checked slip, SlipDetails details) {
        OnlinePayment p = newPayment(patient, purpose,
                slip == null ? OnlinePayment.Method.CASH : OnlinePayment.Method.BANK_SLIP, amount, description);
        p.setStatus(OnlinePayment.Status.PENDING_VERIFICATION);
        p.setCheckoutToken(null);
        // Short enough to read out at the reception desk.
        p.setOrderId((slip == null ? "CASH-" : "SLIP-") + randomCode(7));
        if (slip != null) {
            p.setSlipStored(files.save(SLIP_FOLDER, slip.data()));
            p.setSlipName(slip.name());
            p.setSlipType(slip.contentType());
            if (details != null) {
                p.setSlipBank(blankToNull(details.bank()));
                p.setSlipReference(blankToNull(details.reference()));
                p.setSlipDate(details.paidOn());
            }
        }
        return p;
    }

    private static String blankToNull(String v) {
        return v == null || v.isBlank() ? null : v.trim();
    }

    private List<LabTest> dueLabTests(Long patientId) {
        return labTests.findByPatientIdAndStatusAndBilledFalse(patientId, LabTestStatus.COMPLETED).stream()
                .filter(t -> !t.isPaidOnline() && t.getPrice() != null && t.getPrice().signum() > 0)
                .toList();
    }

    private OnlinePayment newPayment(Patient patient, OnlinePayment.Purpose purpose, OnlinePayment.Method method,
                                     BigDecimal amount, String description) {
        if (amount == null || amount.signum() <= 0) {
            throw new BusinessException("Nothing to pay.");
        }
        OnlinePayment p = new OnlinePayment();
        p.setPatient(patient);
        p.setPurpose(purpose);
        p.setMethod(method);
        p.setAmount(amount);
        p.setCurrency("LKR");
        p.setDescription(description);
        p.setOrderId("HMS" + purpose.name().charAt(0) + randomCode(12));
        p.setCheckoutToken(randomCode(40));
        return p;
    }

    // ---------------------------------------------------------------- PayHere checkout page

    /** The auto-submitting form that takes the patient to PayHere; null when the link is unknown or used up. */
    @Transactional
    public Map<String, String> checkoutFields(String token) {
        if (token == null || token.length() < 20 || !gateway.configured()) {
            return null;
        }
        OnlinePayment p = payments.findByCheckoutToken(token).orElse(null);
        if (p == null || p.getStatus() != OnlinePayment.Status.PENDING || p.getExpiresAt().isBefore(Instant.now())) {
            return null;
        }
        if (p.getCheckoutOpenedAt() == null) {
            p.setCheckoutOpenedAt(Instant.now());
        }
        Map<String, String> f = new LinkedHashMap<>();
        f.put("merchant_id", gateway.merchantId());
        f.put("return_url", props.appUrl() + "/pay/return?order_id=" + p.getOrderId());
        f.put("cancel_url", props.appUrl() + "/pay/cancel?order_id=" + p.getOrderId());
        f.put("notify_url", props.publicUrl() + "/api/payments/payhere/notify");
        Patient pt = p.getPatient();
        if (pt != null) {
            payer(f, pt.getFirstName(), pt.getLastName(), pt.getEmail(), pt.getPhone(), pt.getAddress());
        } else {
            Donation d = donations.findByPaymentId(p.getId()).orElse(null);
            String name = d == null || d.getDonorName() == null ? "Generous Donor" : d.getDonorName().trim();
            int space = name.lastIndexOf(' ');
            payer(f, space < 0 ? name : name.substring(0, space), space < 0 ? "-" : name.substring(space + 1),
                    d == null ? null : d.getEmail(), d == null ? null : d.getPhone(), null);
        }
        f.put("order_id", p.getOrderId());
        f.put("items", p.getDescription());
        f.put("currency", p.getCurrency());
        f.put("amount", PayHereGateway.formatAmount(p.getAmount()));
        f.put("hash", gateway.checkoutHash(p.getOrderId(), p.getAmount(), p.getCurrency()));
        return f;
    }

    /** PayHere refuses the form when any of these is missing, so absent details get neutral values. */
    private static void payer(Map<String, String> f, String first, String last, String email, String phone,
                              String address) {
        f.put("first_name", truncate(first, 50));
        f.put("last_name", truncate(last, 50));
        f.put("email", email == null || email.isBlank() ? "patient@medicare.local" : email);
        f.put("phone", phone == null || phone.isBlank() ? "0000000000" : phone);
        f.put("address", address == null || address.isBlank() ? "N/A" : truncate(address, 100));
        f.put("city", "Colombo");
        f.put("country", "Sri Lanka");
    }

    public String checkoutUrl() {
        return gateway.checkoutUrl();
    }

    /** Where the browser goes after PayHere: the patient's payment page, which waits for the confirmation. */
    @Transactional(readOnly = true)
    public String appPageFor(String orderId, boolean cancelled) {
        Optional<OnlinePayment> p = orderId == null ? Optional.empty() : payments.findByOrderId(orderId);
        if (p.isPresent() && p.get().getPurpose() == OnlinePayment.Purpose.DONATION) {
            return donations.findByPaymentId(p.get().getId()).map(d -> props.appUrl() + "/#/donate/thanks/" + d.getToken()
                    + (cancelled ? "?cancelled=1" : "")).orElse(props.appUrl() + "/#/donate");
        }
        return props.appUrl() + "/#/portal/payments" + p.map(x -> "/" + x.getId() + (cancelled ? "?cancelled=1" : ""))
                .orElse("");
    }

    // ---------------------------------------------------------------- PayHere notification

    public enum NotifyResult { ACCEPTED, DUPLICATE, INVALID_SIGNATURE, UNKNOWN_ORDER, MISMATCH }

    /**
     * Handles PayHere's server-to-server notification. Only a valid signature with the expected amount and currency
     * changes anything; repeated notifications are ignored.
     */
    @Transactional
    public NotifyResult handleNotification(Map<String, String> params) {
        String orderId = params.get("order_id");
        if (!gateway.validNotification(params)) {
            log.warn("PayHere notification rejected: invalid signature (order {})", safe(orderId));
            return NotifyResult.INVALID_SIGNATURE;
        }
        OnlinePayment p = payments.findByOrderIdForUpdate(orderId).orElse(null);
        if (p == null) {
            log.warn("PayHere notification for unknown order {}", safe(orderId));
            return NotifyResult.UNKNOWN_ORDER;
        }
        if (!PayHereGateway.formatAmount(p.getAmount()).equals(params.get("payhere_amount"))
                || !p.getCurrency().equals(params.get("payhere_currency"))) {
            log.warn("PayHere notification for order {} does not match the amount/currency on record", p.getOrderId());
            audit.record("payhere", "PAYMENT_MISMATCH", "OnlinePayment", p.getId(),
                    "Notified " + safe(params.get("payhere_amount")) + " " + safe(params.get("payhere_currency")), null);
            return NotifyResult.MISMATCH;
        }
        if (p.getStatus().received()) {
            return NotifyResult.DUPLICATE;
        }
        String status = params.getOrDefault("status_code", "");
        p.setPayherePaymentId(truncate(params.get("payment_id"), 40));
        p.setPayhereMethod(truncate(params.get("method"), 20));
        switch (status) {
            case PayHereGateway.STATUS_SUCCESS -> succeed(p);
            case "0" -> p.setStatusMessage("Payment is being processed by PayHere");
            case "-1" -> fail(p, OnlinePayment.Status.CANCELED, "Payment was cancelled");
            case "-2" -> fail(p, OnlinePayment.Status.FAILED, "Payment failed: " + truncate(
                    params.getOrDefault("status_message", "declined"), 200));
            case "-3" -> fail(p, OnlinePayment.Status.FAILED, "Payment was charged back");
            default -> p.setStatusMessage("Unknown PayHere status " + truncate(status, 10));
        }
        log.info("PayHere notification for order {}: status {}", p.getOrderId(), p.getStatus());
        audit.record("payhere", "PAYMENT_" + p.getStatus().name(), "OnlinePayment", p.getId(),
                p.getPurpose() + " " + PayHereGateway.formatAmount(p.getAmount()) + " " + p.getCurrency()
                        + " order " + p.getOrderId(), null);
        return NotifyResult.ACCEPTED;
    }

    // ---------------------------------------------------------------- checking with PayHere

    /** The order to look up at PayHere, or null when the payment does not need it. */
    @Transactional(readOnly = true)
    public String orderToVerify(Long paymentId) {
        return payments.findById(paymentId).filter(OnlinePaymentService::mayBePaid).map(OnlinePayment::getOrderId)
                .orElse(null);
    }

    @Transactional(readOnly = true)
    public List<Long> idsToVerify(Duration age) {
        Instant since = Instant.now().minus(age);
        return payments.findUnconfirmed(since).stream().filter(OnlinePaymentService::mayBePaid)
                .map(OnlinePayment::getId).toList();
    }

    private static boolean mayBePaid(OnlinePayment p) {
        return p.getMethod() == OnlinePayment.Method.PAYHERE && p.getCheckoutOpenedAt() != null
                && (p.getStatus() == OnlinePayment.Status.PENDING || p.getStatus() == OnlinePayment.Status.EXPIRED
                || p.getStatus() == OnlinePayment.Status.CANCELED);
    }

    /** PayHere says the money for this order was received; same checks and effects as its notification. */
    @Transactional
    public boolean confirmFromPayHere(String orderId, PayHereRetrieval.Received r) {
        OnlinePayment p = payments.findByOrderIdForUpdate(orderId).orElse(null);
        if (p == null) {
            return false;
        }
        if (p.getStatus().received()) {
            return true;
        }
        if (p.getAmount().compareTo(r.amount()) != 0 || !p.getCurrency().equals(r.currency())) {
            log.warn("PayHere lookup for order {} does not match the amount/currency on record", orderId);
            audit.record("payhere", "PAYMENT_MISMATCH", "OnlinePayment", p.getId(),
                    "Lookup found " + r.amount() + " " + safe(r.currency()), null);
            return false;
        }
        p.setPayherePaymentId(truncate(r.paymentId(), 40));
        p.setPayhereMethod(truncate(r.method(), 20));
        succeed(p);
        log.info("PayHere lookup confirmed order {}: {}", orderId, p.getStatus());
        auditPayment("payhere", "PAYMENT_" + p.getStatus().name(), p, "confirmed by PayHere lookup");
        return true;
    }

    private void auditPayment(String user, String action, OnlinePayment p, String extra) {
        audit.record(user, action, "OnlinePayment", p.getId(), p.getPurpose() + " " + p.getMethod() + " "
                + PayHereGateway.formatAmount(p.getAmount()) + " " + p.getCurrency() + " ref " + p.getOrderId()
                + (extra == null ? "" : " - " + extra), null);
    }

    // ---------------------------------------------------------------- granting what was paid for

    /** The money is in: give the patient what they paid for, or put the payment on the refund list. */
    void succeed(OnlinePayment p) {
        p.setStatus(OnlinePayment.Status.SUCCESS);
        p.setPaidAt(Instant.now());
        p.setCheckoutToken(null);
        p.setStatusMessage(null);
        if (p.getPurpose() == OnlinePayment.Purpose.DONATION) {
            return;
        }
        if (p.getPurpose() == OnlinePayment.Purpose.INVOICE) {
            // The invoice exists already: this adds the receipt to it instead of making another invoice.
            billing.pay(p.getInvoiceId(), new PaymentRequest(p.getAmount(), PaymentMethod.CASH, p.getOrderId()));
            return;
        }
        List<OnlineCharge> charges = new ArrayList<>();
        if (p.getPurpose() == OnlinePayment.Purpose.APPOINTMENT) {
            Appointment a = appointments.find(p.getAppointmentId());
            boolean alreadyPaid = payments.findByAppointmentId(a.getId()).stream()
                    .anyMatch(o -> o != p && o.getStatus() == OnlinePayment.Status.SUCCESS);
            if (alreadyPaid || !appointments.confirmPaid(a.getId())) {
                refundDue(p, alreadyPaid ? "This appointment was already paid. The hospital will refund this payment."
                        : "The booking was no longer available when the payment arrived. The hospital will refund you or "
                        + "help you book a new time.");
            }
            withdraw(openFor(a.getId()), "Paid another way");
            charges.add(new OnlineCharge(BillingService.APPOINTMENT, a.getId(), ChargeCategory.CONSULTATION,
                    "Consultation - " + a.getDoctor().getFullName() + " (" + a.getAppointmentDate() + ")", p.getAmount()));
        } else {
            BigDecimal alreadyPaid = BigDecimal.ZERO;
            for (LabTest t : labTests.findAllById(p.labTestIdList())) {
                if (t.isPaidOnline()) {
                    alreadyPaid = alreadyPaid.add(t.getPrice());
                    continue;
                }
                t.setPaidOnline(true);
                t.setBilled(true);
                charges.add(new OnlineCharge(BillingService.LAB_TEST, t.getId(), ChargeCategory.LABORATORY,
                        "Lab test - " + t.getTestType().getName() + " (" + t.getRequestNo() + ")", t.getPrice()));
            }
            if (alreadyPaid.signum() > 0) {
                refundDue(p, "LKR " + PayHereGateway.formatAmount(alreadyPaid)
                        + " was paid twice for the same report. The hospital will refund it.");
            }
            withdraw(openLab(p.getPatient().getId()), "Paid another way");
        }
        if (charges.isEmpty()) {
            return;
        }
        BigDecimal paid = p.getPurpose() == OnlinePayment.Purpose.APPOINTMENT ? p.getAmount()
                : charges.stream().map(OnlineCharge::amount).reduce(BigDecimal.ZERO, BigDecimal::add);
        String approver = p.getDecidedBy() == null ? "PayHere online" : p.getDecidedBy();
        switch (p.getMethod()) {
            case PAYHERE -> p.setInvoiceId(billing.recordOnlinePayment(p.getPatient(), charges, paid, PaymentMethod.ONLINE,
                    truncate("PayHere " + (p.getPayherePaymentId() == null ? "" : p.getPayherePaymentId() + " / ")
                            + p.getOrderId(), 60), "Paid online through PayHere", approver));
            case CASH -> p.setInvoiceId(billing.recordOnlinePayment(p.getPatient(), charges, paid, PaymentMethod.CASH,
                    p.getOrderId(), "Paid in cash at reception, approved by " + approver, approver));
            case BANK_SLIP -> p.setInvoiceId(billing.recordOnlinePayment(p.getPatient(), charges, paid,
                    PaymentMethod.BANK_TRANSFER, truncate("Bank slip " + p.getOrderId()
                            + (p.getSlipReference() == null ? "" : " / " + p.getSlipReference()), 60),
                    "Paid by bank transfer, slip approved by " + approver, approver));
        }
    }

    private void refundDue(OnlinePayment p, String message) {
        p.setStatus(OnlinePayment.Status.REFUND_DUE);
        p.setStatusMessage(truncate(message, 255));
        log.info("Payment {} needs a refund", p.getOrderId());
    }

    /** A paid appointment was rejected or cancelled: the payment goes on the refund list. */
    @EventListener
    @Transactional
    public void onAppointmentClosed(AppointmentClosedEvent e) {
        for (OnlinePayment p : payments.findByAppointmentId(e.appointmentId())) {
            if (p.getStatus() == OnlinePayment.Status.SUCCESS) {
                refundDue(p, e.reason() + ". The hospital will contact you about the refund.");
                auditPayment("system", "REFUND_DUE", p, null);
            }
        }
    }

    private void fail(OnlinePayment p, OnlinePayment.Status status, String message) {
        if (p.getStatus() != OnlinePayment.Status.PENDING) {
            return;
        }
        p.setStatus(status);
        p.setStatusMessage(message);
        // A failed or cancelled card payment can be retried while the slot is still held.
        if (p.getPurpose() == OnlinePayment.Purpose.APPOINTMENT && p.getExpiresAt().isBefore(Instant.now())) {
            appointments.releaseUnpaid(p.getAppointmentId(), AppointmentService.PAYMENT_EXPIRED);
        }
    }

    // ---------------------------------------------------------------- sandbox simulator

    /**
     * Sandbox only, and only with hms.payments.dev-simulate=true: confirms a payment as PayHere would, by signing a
     * success notification with the merchant secret. For testing on a computer PayHere cannot reach.
     */
    @Transactional
    public NotifyResult simulate(Long patientId, Long paymentId) {
        if (!simulateAvailable()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Not available");
        }
        return simulate(own(patientId, paymentId));
    }

    /** The simulator for a donation, which belongs to nobody's account. */
    @Transactional
    public NotifyResult simulateDonation(Long paymentId) {
        if (!simulateAvailable()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Not available");
        }
        return simulate(payments.findById(paymentId).orElseThrow(() -> new ResourceNotFoundException("Payment", paymentId)));
    }

    private NotifyResult simulate(OnlinePayment p) {
        if (p.getCheckoutOpenedAt() == null) {
            p.setCheckoutOpenedAt(Instant.now());
        }
        String amount = PayHereGateway.formatAmount(p.getAmount());
        Map<String, String> n = new HashMap<>();
        n.put("merchant_id", gateway.merchantId());
        n.put("order_id", p.getOrderId());
        n.put("payment_id", "SIM" + randomCode(9));
        n.put("payhere_amount", amount);
        n.put("payhere_currency", p.getCurrency());
        n.put("status_code", PayHereGateway.STATUS_SUCCESS);
        n.put("method", "TEST");
        n.put("md5sig", gateway.notificationSignature(gateway.merchantId(), p.getOrderId(), amount, p.getCurrency(),
                PayHereGateway.STATUS_SUCCESS));
        return handleNotification(n);
    }

    // ---------------------------------------------------------------- expiry

    /** Releases slots whose payment window has passed. */
    @Scheduled(fixedDelayString = "PT1M", initialDelayString = "PT30S")
    @Transactional
    public void expireUnpaid() {
        for (OnlinePayment p : payments.findByStatusAndExpiresAtBefore(OnlinePayment.Status.PENDING, Instant.now())) {
            p.setStatus(OnlinePayment.Status.EXPIRED);
            p.setStatusMessage("Not paid in time");
            p.setCheckoutToken(null);
            if (p.getPurpose() == OnlinePayment.Purpose.APPOINTMENT) {
                appointments.releaseUnpaid(p.getAppointmentId(), AppointmentService.PAYMENT_EXPIRED);
            }
        }
        // Cash that was never brought to reception. Bank slips wait until staff have looked at them.
        List<OnlinePayment> waiting = payments.findByStatusOrderByCreatedAtAsc(OnlinePayment.Status.PENDING_VERIFICATION);
        for (OnlinePayment p : waiting) {
            if (p.getMethod() == OnlinePayment.Method.CASH && p.getExpiresAt().isBefore(Instant.now())) {
                p.setStatus(OnlinePayment.Status.EXPIRED);
                p.setStatusMessage("Not paid at reception in time");
                if (p.getPurpose() == OnlinePayment.Purpose.APPOINTMENT) {
                    appointments.releaseUnpaid(p.getAppointmentId(), AppointmentService.PAYMENT_EXPIRED);
                }
            }
        }
        // Bookings left waiting without any payment started also give their slot back.
        appointments.releaseStaleHolds(Duration.ofMinutes(props.holdMinutes()), waiting.stream()
                .filter(p -> p.getStatus() == OnlinePayment.Status.PENDING_VERIFICATION)
                .map(OnlinePayment::getAppointmentId).filter(Objects::nonNull).collect(Collectors.toSet()));
    }

    // ---------------------------------------------------------------- patient views

    @Transactional(readOnly = true)
    public List<PaymentResponse> list(Long patientId) {
        return payments.findByPatientIdOrderByCreatedAtDesc(patientId).stream().map(this::toResponse).toList();
    }

    @Transactional(readOnly = true)
    public PaymentResponse get(Long patientId, Long paymentId) {
        return toResponse(own(patientId, paymentId));
    }

    private OnlinePayment own(Long patientId, Long paymentId) {
        OnlinePayment p = payments.findById(paymentId).orElseThrow(() -> new ResourceNotFoundException("Payment", paymentId));
        if (p.getPatient() == null || !p.getPatient().getId().equals(patientId)) {
            throw new ResourceNotFoundException("Payment", paymentId);
        }
        return p;
    }

    /** Patient-portal view of lab tests: results stay hidden until the report is paid for. */
    @Transactional(readOnly = true)
    public List<LabTestResponse> forPatient(List<LabTestResponse> tests) {
        if (!props.enabled()) {
            return tests;
        }
        List<Long> billedIds = tests.stream().filter(t -> t.billed() && !t.paidOnline()).map(LabTestResponse::id).toList();
        Set<Long> paidOnInvoice = billedIds.isEmpty() ? Set.of()
                : new HashSet<>(invoiceItems.findPaidSourceIds(BillingService.LAB_TEST, billedIds));
        return tests.stream().map(t -> unlocked(t, paidOnInvoice) ? t : t.locked()).toList();
    }

    private static boolean unlocked(LabTestResponse t, Set<Long> paidOnInvoice) {
        return t.status() != LabTestStatus.COMPLETED || t.paidOnline() || paidOnInvoice.contains(t.id())
                || t.price() == null || t.price().signum() == 0;
    }

    /** CASH or BANK_SLIP for each of the patient's bookings whose payment waits for staff approval. */
    @Transactional(readOnly = true)
    public Map<Long, String> waitingMethods(Long patientId) {
        Map<Long, String> m = new HashMap<>();
        payments.findByPatientIdAndPurposeAndStatus(patientId, OnlinePayment.Purpose.APPOINTMENT,
                OnlinePayment.Status.PENDING_VERIFICATION).forEach(p -> m.put(p.getAppointmentId(), p.getMethod().name()));
        return m;
    }

    public PaymentResponse toResponse(OnlinePayment p) {
        boolean pending = p.getStatus() == OnlinePayment.Status.PENDING && p.getExpiresAt().isAfter(Instant.now());
        return new PaymentResponse(p.getId(), p.getOrderId(), p.getPurpose(), p.getDescription(), p.getAmount(),
                p.getCurrency(), p.getMethod(), p.getStatus(), p.getStatusMessage(), p.getAppointmentId(), p.labTestIdList(),
                p.getInvoiceId(), p.getCreatedAt(), p.getExpiresAt(), p.getPaidAt(), p.getPayherePaymentId(),
                pending && p.getCheckoutToken() != null ? "/pay/" + p.getCheckoutToken() : null,
                pending && simulateAvailable(), p.getCheckoutOpenedAt() != null);
    }

    // ---------------------------------------------------------------- helpers

    private static String randomCode(int length) {
        String alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
        StringBuilder sb = new StringBuilder(length);
        for (int i = 0; i < length; i++) {
            sb.append(alphabet.charAt(RANDOM.nextInt(alphabet.length())));
        }
        return sb.toString();
    }

    Duration retryHold() {
        return RETRY_HOLD;
    }

    private static String truncate(String s, int max) {
        if (s == null) {
            return null;
        }
        return s.length() <= max ? s : s.substring(0, max);
    }

    /** Order ids are ours, but anything echoed into logs is limited and stripped of line breaks. */
    private static String safe(String s) {
        return s == null ? "-" : truncate(s.replaceAll("[\\r\\n]", ""), 60);
    }
}
