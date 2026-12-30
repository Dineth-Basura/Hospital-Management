package com.hms.billing;

import com.hms.admission.Admission;
import com.hms.admission.AdmissionRepository;
import com.hms.admission.AdmissionStatus;
import com.hms.appointment.Appointment;
import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentStatus;
import com.hms.billing.BillingDtos.*;
import com.hms.common.dto.PageResponse;
import com.hms.common.dto.Pages;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.lab.LabTest;
import com.hms.lab.LabTestRepository;
import com.hms.lab.LabTestStatus;
import com.hms.patient.Patient;
import com.hms.patient.PatientService;
import com.hms.pharmacy.Dispensation;
import com.hms.pharmacy.DispensationRepository;
import com.hms.security.CurrentUser;
import lombok.RequiredArgsConstructor;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

@Service
@RequiredArgsConstructor
public class BillingService {

    public static final String APPOINTMENT = "APPOINTMENT";
    public static final String LAB_TEST = "LAB_TEST";
    static final String DISPENSATION = "DISPENSATION";
    static final String ADMISSION = "ADMISSION";

    private final InvoiceRepository invoices;
    private final PaymentRepository payments;
    private final PatientService patientService;
    private final AppointmentRepository appointments;
    private final LabTestRepository labTests;
    private final DispensationRepository dispensations;
    private final AdmissionRepository admissions;
    private final ApplicationEventPublisher events;

    /** Patients with completed services that are not on an invoice yet, longest waiting first (max 100). */
    @Transactional(readOnly = true)
    public List<UnbilledPatient> unbilledPatients() {
        java.util.Set<Long> ids = new java.util.LinkedHashSet<>();
        ids.addAll(appointments.findUnbilledPatientIds());
        ids.addAll(labTests.findUnbilledPatientIds());
        ids.addAll(dispensations.findUnbilledPatientIds());
        ids.addAll(admissions.findUnbilledPatientIds());
        List<UnbilledPatient> result = new ArrayList<>();
        for (Long id : ids) {
            List<ChargeLine> lines = unbilled(id);
            if (lines.isEmpty()) {
                continue;
            }
            Patient p = patientService.find(id);
            BigDecimal total = lines.stream().map(ChargeLine::amount).reduce(BigDecimal.ZERO, BigDecimal::add);
            Instant oldest = lines.stream().map(ChargeLine::date).filter(java.util.Objects::nonNull)
                    .min(Instant::compareTo).orElse(null);
            result.add(new UnbilledPatient(p.getId(), p.getPatientNo(), p.getFullName(), lines.size(), total, oldest));
        }
        result.sort(java.util.Comparator.comparing(UnbilledPatient::oldest,
                java.util.Comparator.nullsLast(java.util.Comparator.naturalOrder())));
        return result.size() > 100 ? result.subList(0, 100) : result;
    }

    /** All completed services for the patient that have not yet been invoiced. */
    @Transactional(readOnly = true)
    public List<ChargeLine> unbilled(Long patientId) {
        patientService.find(patientId);
        List<ChargeLine> lines = new ArrayList<>();
        for (Appointment a : appointments.findByPatientIdAndStatusAndBilledFalse(patientId, AppointmentStatus.COMPLETED)) {
            lines.add(new ChargeLine(APPOINTMENT, a.getId(), ChargeCategory.CONSULTATION,
                    "Consultation - " + a.getDoctor().getFullName() + " (" + a.getAppointmentDate() + ")", 1, a.getFee(),
                    a.getFee(), a.getAppointmentDate().atTime(a.getStartTime()).atZone(ZoneId.systemDefault()).toInstant()));
        }
        for (LabTest t : labTests.findByPatientIdAndStatusAndBilledFalse(patientId, LabTestStatus.COMPLETED)) {
            lines.add(new ChargeLine(LAB_TEST, t.getId(), ChargeCategory.LABORATORY,
                    "Lab test - " + t.getTestType().getName() + " (" + t.getRequestNo() + ")", 1, t.getPrice(),
                    t.getPrice(), t.getCompletedAt()));
        }
        for (Dispensation d : dispensations.findByPatientIdAndBilledFalse(patientId)) {
            lines.add(new ChargeLine(DISPENSATION, d.getId(), ChargeCategory.PHARMACY,
                    "Pharmacy - " + d.getMedicine().getName() + " (" + d.getPrescription().getPrescriptionNo() + ")",
                    d.getQuantity(), d.getUnitPrice(), d.getAmount(), d.getCreatedAt()));
        }
        for (Admission a : admissions.findByPatientIdAndStatusAndBilledFalse(patientId, AdmissionStatus.DISCHARGED)) {
            long days = a.chargeableDays();
            lines.add(new ChargeLine(ADMISSION, a.getId(), ChargeCategory.ADMISSION,
                    "Admission - " + a.getWard() + " bed " + a.getBedNo() + " (" + a.getAdmissionNo() + ")", (int) days,
                    a.getDailyRate(), a.getDailyRate().multiply(BigDecimal.valueOf(days)), a.getDischargedAt()));
        }
        return lines;
    }

    @Transactional
    public InvoiceResponse create(CreateInvoiceRequest req) {
        Patient patient = patientService.find(req.patientId());
        Invoice invoice = new Invoice();
        invoice.setInvoiceNo("INV-" + LocalDate.now().getYear() + "-" + UUID.randomUUID().toString().substring(0, 6).toUpperCase());
        invoice.setPatient(patient);
        invoice.setNotes(req.notes());

        if (req.charges() != null) {
            for (ChargeRef ref : req.charges()) {
                invoice.addItem(claim(ref, patient.getId()));
            }
        }
        if (req.extraItems() != null) {
            for (ManualItem m : req.extraItems()) {
                InvoiceItem item = new InvoiceItem();
                item.setCategory(m.category() == null ? ChargeCategory.OTHER : m.category());
                item.setDescription(m.description().trim());
                item.setQuantity(m.quantity());
                item.setUnitPrice(m.unitPrice());
                item.setAmount(m.unitPrice().multiply(BigDecimal.valueOf(m.quantity())));
                invoice.addItem(item);
            }
        }
        if (invoice.getItems().isEmpty()) {
            throw new BusinessException("Add at least one charge to the invoice");
        }
        BigDecimal subtotal = invoice.getItems().stream().map(InvoiceItem::getAmount).reduce(BigDecimal.ZERO, BigDecimal::add);
        BigDecimal discount = req.discount() == null ? BigDecimal.ZERO : req.discount();
        if (discount.compareTo(subtotal) > 0) {
            throw new BusinessException("Discount cannot exceed the subtotal");
        }
        BigDecimal taxPercent = req.taxPercent() == null ? BigDecimal.ZERO : req.taxPercent();
        BigDecimal taxable = subtotal.subtract(discount);
        BigDecimal tax = taxable.multiply(taxPercent).divide(BigDecimal.valueOf(100), 2, RoundingMode.HALF_UP);
        invoice.setSubtotal(subtotal);
        invoice.setDiscount(discount);
        invoice.setTaxPercent(taxPercent);
        invoice.setTaxAmount(tax);
        invoice.setTotal(taxable.add(tax));
        invoice.setStatus(invoice.getTotal().signum() == 0 ? InvoiceStatus.PAID : InvoiceStatus.UNPAID);
        return InvoiceResponse.from(invoices.save(invoice));
    }

    @Transactional(readOnly = true)
    public PageResponse<InvoiceSummary> search(String q, InvoiceStatus status, Long patientId, LocalDate from,
                                               LocalDate to, int page, int size) {
        ZoneId zone = ZoneId.systemDefault();
        Instant f = from == null ? null : from.atStartOfDay(zone).toInstant();
        Instant t = to == null ? null : to.plusDays(1).atStartOfDay(zone).toInstant();
        return PageResponse.of(invoices.search(StringUtils.hasText(q) ? q.trim() : null, status, patientId, f, t,
                Pages.of(page, size, Sort.by(Sort.Direction.DESC, "createdAt"))), InvoiceSummary::from);
    }

    @Transactional(readOnly = true)
    public InvoiceResponse get(Long id) {
        return InvoiceResponse.from(find(id));
    }

    @Transactional
    public InvoiceResponse pay(Long id, PaymentRequest req) {
        Invoice invoice = find(id);
        if (invoice.getStatus() == InvoiceStatus.CANCELLED || invoice.getStatus() == InvoiceStatus.PAID) {
            throw new BusinessException("Invoice is " + invoice.getStatus().name().toLowerCase().replace('_', ' '));
        }
        if (req.method() == PaymentMethod.ONLINE) {
            throw new BusinessException("Online payments are recorded automatically when PayHere confirms them");
        }
        if (req.amount().compareTo(invoice.getBalance()) > 0) {
            throw new BusinessException("Payment exceeds the outstanding balance of " + invoice.getBalance());
        }
        Payment p = new Payment();
        p.setReceiptNo("RCP-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase());
        p.setInvoice(invoice);
        p.setAmount(req.amount());
        p.setMethod(req.method());
        p.setReference(req.reference());
        p.setPaidAt(Instant.now());
        p.setReceivedBy(CurrentUser.username().orElse("system"));
        invoice.getPayments().add(p);
        invoice.setPaidAmount(invoice.getPaidAmount().add(req.amount()));
        invoice.setStatus(invoice.getBalance().signum() == 0 ? InvoiceStatus.PAID : InvoiceStatus.PARTIALLY_PAID);
        payments.save(p);
        events.publishEvent(new InvoiceSettledEvent(id, "The invoice was paid in Billing"));
        return InvoiceResponse.from(invoice);
    }

    /** A charge the patient paid online: billed and paid in one step. */
    public record OnlineCharge(String sourceType, Long sourceId, ChargeCategory category, String description,
                               BigDecimal amount) {
    }

    /**
     * Records a confirmed portal payment (PayHere, approved cash or bank slip) as a paid invoice with one item per charge, so Billing shows it and the
     * charges are not billed again. Returns the invoice id.
     */
    @Transactional
    public Long recordOnlinePayment(Patient patient, List<OnlineCharge> charges, BigDecimal paid, PaymentMethod method,
                                    String reference, String notes, String receivedBy) {
        Invoice invoice = new Invoice();
        invoice.setInvoiceNo("INV-" + LocalDate.now().getYear() + "-" + UUID.randomUUID().toString().substring(0, 6).toUpperCase());
        invoice.setPatient(patient);
        invoice.setNotes(notes);
        for (OnlineCharge c : charges) {
            InvoiceItem item = new InvoiceItem();
            item.setCategory(c.category());
            item.setDescription(c.description());
            item.setQuantity(1);
            item.setUnitPrice(c.amount());
            item.setAmount(c.amount());
            item.setSourceType(c.sourceType());
            item.setSourceId(c.sourceId());
            invoice.addItem(item);
        }
        BigDecimal subtotal = charges.stream().map(OnlineCharge::amount).reduce(BigDecimal.ZERO, BigDecimal::add);
        invoice.setSubtotal(subtotal);
        invoice.setTotal(subtotal);
        invoice.setPaidAmount(paid);
        invoice.setStatus(InvoiceStatus.PAID);
        Payment p = new Payment();
        p.setReceiptNo("RCP-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase());
        p.setInvoice(invoice);
        p.setAmount(paid);
        p.setMethod(method);
        p.setReference(reference);
        p.setPaidAt(Instant.now());
        p.setReceivedBy(receivedBy);
        invoice.getPayments().add(p);
        return invoices.save(invoice).getId();
    }

    /**
     * Takes a refunded portal payment back out of the books: a negative payment on the same invoice, which is then
     * closed. Revenue totals go down by the refunded amount on the day of the refund.
     */
    @Transactional
    public void recordRefund(Long invoiceId, String note, String by) {
        Invoice invoice = find(invoiceId);
        BigDecimal paid = invoice.getPaidAmount();
        if (paid.signum() <= 0) {
            return;
        }
        PaymentMethod method = invoice.getPayments().isEmpty() ? PaymentMethod.ONLINE
                : invoice.getPayments().getFirst().getMethod();
        Payment p = new Payment();
        p.setReceiptNo("RFD-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase());
        p.setInvoice(invoice);
        p.setAmount(paid.negate());
        p.setMethod(method);
        p.setReference("Refund: " + (note.length() > 50 ? note.substring(0, 50) : note));
        p.setPaidAt(Instant.now());
        p.setReceivedBy(by);
        invoice.getPayments().add(p);
        payments.save(p);
        invoice.setPaidAmount(BigDecimal.ZERO);
        invoice.setStatus(InvoiceStatus.CANCELLED);
    }

    /** Cancels an unpaid invoice and releases its charges so they can be billed again. */
    @Transactional
    public InvoiceResponse cancel(Long id) {
        Invoice invoice = find(id);
        if (invoice.getPaidAmount().signum() > 0) {
            throw new BusinessException("Invoices with payments cannot be cancelled");
        }
        if (invoice.getStatus() == InvoiceStatus.CANCELLED) {
            throw new BusinessException("Invoice is already cancelled");
        }
        for (InvoiceItem item : invoice.getItems()) {
            if (item.getSourceType() != null) {
                setBilled(item.getSourceType(), item.getSourceId(), false);
            }
        }
        invoice.setStatus(InvoiceStatus.CANCELLED);
        events.publishEvent(new InvoiceSettledEvent(id, "The invoice was cancelled"));
        return InvoiceResponse.from(invoice);
    }

    private InvoiceItem claim(ChargeRef ref, Long patientId) {
        ChargeLine line = unbilled(patientId).stream()
                .filter(l -> l.sourceType().equals(ref.sourceType()) && l.sourceId().equals(ref.sourceId()))
                .findFirst()
                .orElseThrow(() -> new BusinessException("Charge " + ref.sourceType() + " #" + ref.sourceId()
                        + " is not billable for this patient (already billed or not completed)"));
        setBilled(ref.sourceType(), ref.sourceId(), true);
        InvoiceItem item = new InvoiceItem();
        item.setCategory(line.category());
        item.setDescription(line.description());
        item.setQuantity(line.quantity());
        item.setUnitPrice(line.unitPrice());
        item.setAmount(line.amount());
        item.setSourceType(line.sourceType());
        item.setSourceId(line.sourceId());
        return item;
    }

    private void setBilled(String type, Long id, boolean billed) {
        switch (type) {
            case APPOINTMENT -> appointments.findById(id).ifPresent(a -> a.setBilled(billed));
            case LAB_TEST -> labTests.findById(id).ifPresent(t -> t.setBilled(billed));
            case DISPENSATION -> dispensations.findById(id).ifPresent(d -> d.setBilled(billed));
            case ADMISSION -> admissions.findById(id).ifPresent(a -> a.setBilled(billed));
            default -> throw new IllegalArgumentException("Unknown charge type " + type);
        }
    }

    private Invoice find(Long id) {
        return invoices.findById(id).orElseThrow(() -> new ResourceNotFoundException("Invoice", id));
    }
}
