package com.hms.payment;

import com.hms.appointment.Appointment;
import com.hms.appointment.AppointmentClosedEvent;
import com.hms.appointment.AppointmentService;
import com.hms.appointment.AppointmentStatus;
import com.hms.audit.AuditService;
import com.hms.billing.BillingDtos.InvoiceResponse;
import com.hms.billing.BillingDtos.PaymentRequest;
import com.hms.billing.BillingService;
import com.hms.billing.InvoiceItemRepository;
import com.hms.billing.InvoiceSettledEvent;
import com.hms.billing.InvoiceStatus;
import com.hms.billing.PaymentMethod;
import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.common.storage.SecureFileStore;
import com.hms.doctor.Doctor;
import com.hms.donation.DonationRepository;
import com.hms.lab.LabTest;
import com.hms.lab.LabTestRepository;
import com.hms.lab.LabTestStatus;
import com.hms.lab.LabTestType;
import com.hms.patient.Patient;
import com.hms.payment.OnlinePayment.Method;
import com.hms.payment.OnlinePayment.Purpose;
import com.hms.payment.OnlinePayment.Status;
import com.hms.payment.PaymentDtos.SlipDetails;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

/** Cash and bank slip approval, refunds, and lab payments that PayHere confirms late or without a notification. */
class ManualPaymentTest {

    private static final SecureFileStore.Checked SLIP =
            new SecureFileStore.Checked("slip.pdf", "application/pdf", new byte[]{1});

    private final OnlinePaymentRepository repo = mock(OnlinePaymentRepository.class);
    private final AppointmentService appointments = mock(AppointmentService.class);
    private final LabTestRepository labTests = mock(LabTestRepository.class);
    private final BillingService billing = mock(BillingService.class);
    private final AuditService audit = mock(AuditService.class);
    private final SecureFileStore files = mock(SecureFileStore.class);
    private final DonationRepository donations = mock(DonationRepository.class);
    private final List<OnlinePayment> saved = new ArrayList<>();
    private OnlinePaymentService service;
    private PaymentDeskService desk;

    @BeforeEach
    void setUp() {
        when(repo.save(any())).thenAnswer(i -> {
            OnlinePayment p = i.getArgument(0);
            p.setId(100L + saved.size());
            saved.add(p);
            return p;
        });
        when(files.save(anyString(), any())).thenReturn("stored");
        when(billing.recordOnlinePayment(any(), anyList(), any(), any(), anyString(), anyString(), anyString())).thenReturn(900L);
        service = new OnlinePaymentService(repo,
                new PayHereGateway(new PayHereProperties("1239920", "TestSecret123", true, null, null)),
                new PaymentProperties(true, 15, false, null, null, 24, "Bank"), appointments, labTests,
                mock(InvoiceItemRepository.class), billing, audit, files, donations);
        desk = new PaymentDeskService(repo, service, appointments, labTests, donations, billing, files, audit);
    }

    @Test
    void cashGrantsNothingUntilApprovedAndOnlyOnce() {
        Appointment a = appointment(AppointmentStatus.PENDING_PAYMENT);
        when(appointments.find(55L)).thenReturn(a);
        when(appointments.confirmPaid(55L)).thenReturn(true);

        var r = service.payManually(a.getPatient(), a, null, null);
        assertThat(r.status()).isEqualTo(Status.PENDING_VERIFICATION);
        assertThat(r.method()).isEqualTo(Method.CASH);
        assertThat(r.amount()).isEqualByComparingTo("1500");
        assertThat(r.orderId()).startsWith("CASH-");
        assertThat(r.checkoutUrl()).isNull();
        verify(appointments, never()).confirmPaid(anyLong());
        verify(appointments).holdUntil(eq(55L), any());
        verifyNoInteractions(billing);

        OnlinePayment p = saved.getFirst();
        when(repo.findByIdForUpdate(p.getId())).thenReturn(Optional.of(p));
        assertThat(desk.approve(p.getId()).status()).isEqualTo(Status.SUCCESS);
        assertThat(desk.approve(p.getId()).status()).isEqualTo(Status.SUCCESS);
        verify(appointments, times(1)).confirmPaid(55L);
        verify(billing, times(1)).recordOnlinePayment(any(), anyList(), any(), eq(PaymentMethod.CASH), anyString(),
                anyString(), anyString());
        assertThatThrownBy(() -> desk.reject(p.getId(), "no")).isInstanceOf(BusinessException.class);
    }

    @Test
    void rejectedSlipCanBeTriedAgain() {
        Appointment a = appointment(AppointmentStatus.PENDING_PAYMENT);
        service.payManually(a.getPatient(), a, SLIP, new SlipDetails("BOC", "123", LocalDate.now()));
        OnlinePayment p = saved.getFirst();
        assertThat(p.getMethod()).isEqualTo(Method.BANK_SLIP);
        assertThat(p.getSlipStored()).isEqualTo("stored");

        // While the slip is being checked, the patient is told not to pay twice.
        when(repo.findByAppointmentIdAndStatus(55L, Status.PENDING_VERIFICATION)).thenReturn(List.of(p));
        assertThatThrownBy(() -> service.startForAppointment(a.getPatient(), a)).hasMessageContaining("do not need to pay again");

        when(repo.findByIdForUpdate(p.getId())).thenReturn(Optional.of(p));
        assertThat(desk.reject(p.getId(), "Slip is not readable").statusMessage()).isEqualTo("Slip is not readable");
        verify(appointments, times(2)).holdUntil(eq(55L), any());
        verifyNoInteractions(billing);

        when(repo.findByAppointmentIdAndStatus(55L, Status.PENDING_VERIFICATION)).thenReturn(List.of());
        assertThat(service.payManually(a.getPatient(), a, SLIP, null).status()).isEqualTo(Status.PENDING_VERIFICATION);
    }

    @Test
    void doctorRejectionPutsThePaymentOnTheRefundList() {
        OnlinePayment p = payment(Purpose.APPOINTMENT, Status.SUCCESS);
        p.setInvoiceId(900L);
        when(repo.findByAppointmentId(55L)).thenReturn(List.of(p));
        service.onAppointmentClosed(new AppointmentClosedEvent(55L, "Doctor could not take the appointment"));
        assertThat(p.getStatus()).isEqualTo(Status.REFUND_DUE);

        when(repo.findByIdForUpdate(7L)).thenReturn(Optional.of(p));
        assertThat(desk.closeRefund(7L, true, "PayHere refund 88").status()).isEqualTo(Status.REFUNDED);
        desk.closeRefund(7L, true, "again");
        verify(billing, times(1)).recordRefund(eq(900L), anyString(), anyString());
    }

    @Test
    void payingForALostSlotIsRefundedNotKept() {
        Appointment a = appointment(AppointmentStatus.CANCELLED);
        when(appointments.find(55L)).thenReturn(a);
        when(appointments.confirmPaid(55L)).thenReturn(false);
        OnlinePayment p = payment(Purpose.APPOINTMENT, Status.PENDING_VERIFICATION);
        p.setMethod(Method.CASH);
        when(repo.findByIdForUpdate(7L)).thenReturn(Optional.of(p));
        assertThat(desk.approve(7L).status()).isEqualTo(Status.REFUND_DUE);
    }

    /** The reported bug: pressing Pay again cancelled a lab payment that PayHere had not confirmed yet. */
    @Test
    void payingForLabReportsAgainReusesTheUnfinishedPayment() {
        LabTest t = labTest(27L);
        when(labTests.findByPatientIdAndStatusAndBilledFalse(1L, LabTestStatus.COMPLETED)).thenReturn(List.of(t));
        service.startForLab(patient());
        OnlinePayment first = saved.getFirst();
        when(repo.findByPatientIdAndPurposeAndStatus(1L, Purpose.LAB, Status.PENDING)).thenReturn(List.of(first));
        assertThat(service.startForLab(patient()).id()).isEqualTo(first.getId());
        assertThat(saved).hasSize(1);
        assertThat(first.getStatus()).isEqualTo(Status.PENDING);
    }

    /** PayHere's notification never arrived, but PayHere itself says the order was paid. */
    @Test
    void payHereLookupOpensTheReportsEvenAfterThePaymentExpired() {
        LabTest t = labTest(27L);
        when(labTests.findAllById(List.of(27L))).thenReturn(List.of(t));
        OnlinePayment p = payment(Purpose.LAB, Status.EXPIRED);
        p.setLabTestIds("27");
        p.setAmount(new BigDecimal("600.00"));
        when(repo.findByOrderIdForUpdate("ORD")).thenReturn(Optional.of(p));

        assertThat(service.confirmFromPayHere("ORD", new PayHereRetrieval.Received("320", new BigDecimal("6"), "LKR", "VISA"))).isFalse();
        assertThat(t.isPaidOnline()).isFalse();
        assertThat(service.confirmFromPayHere("ORD", new PayHereRetrieval.Received("320", new BigDecimal("600"), "LKR", "VISA"))).isTrue();
        assertThat(p.getStatus()).isEqualTo(Status.SUCCESS);
        assertThat(t.isPaidOnline()).isTrue();
        assertThat(t.isBilled()).isTrue();

        // A second payment for the same report is refunded, never billed twice.
        OnlinePayment twice = payment(Purpose.LAB, Status.CANCELED);
        twice.setLabTestIds("27");
        twice.setAmount(new BigDecimal("600.00"));
        when(repo.findByOrderIdForUpdate("ORD2")).thenReturn(Optional.of(twice));
        service.confirmFromPayHere("ORD2", new PayHereRetrieval.Received("321", new BigDecimal("600"), "LKR", "VISA"));
        assertThat(twice.getStatus()).isEqualTo(Status.REFUND_DUE);
        verify(billing, times(1)).recordOnlinePayment(any(), anyList(), any(), any(), anyString(), anyString(), anyString());
    }

    @Test
    void readsPayHereLookupAnswers() {
        var json = new ObjectMapper();
        var paid = json.readTree("""
                {"status":1,"msg":"Payments found","data":[
                {"payment_id":1,"order_id":"OTHER","status":"RECEIVED","currency":"LKR","amount":600},
                {"payment_id":320025,"order_id":"ORD","status":"RECEIVED","currency":"LKR","amount":600.00,
                 "payment_method":{"method":"VISA"}}]}""");
        var r = PayHereRetrieval.parse(paid, "ORD").orElseThrow();
        assertThat(r.paymentId()).isEqualTo("320025");
        assertThat(r.amount()).isEqualByComparingTo("600");
        assertThat(PayHereRetrieval.parse(json.readTree("{\"status\":-1,\"msg\":\"No payments found\",\"data\":null}"), "ORD")).isEmpty();
        assertThat(PayHereRetrieval.parse(json.readTree("""
                {"status":1,"data":[{"order_id":"ORD","status":"REFUNDED","amount":600}]}"""), "ORD")).isEmpty();
    }

    @Test
    void cashThatNeverArrivesGivesTheSlotBackButSlipsWait() {
        OnlinePayment cash = payment(Purpose.APPOINTMENT, Status.PENDING_VERIFICATION);
        cash.setMethod(Method.CASH);
        cash.setExpiresAt(Instant.now().minusSeconds(1));
        OnlinePayment slip = payment(Purpose.APPOINTMENT, Status.PENDING_VERIFICATION);
        slip.setMethod(Method.BANK_SLIP);
        slip.setAppointmentId(56L);
        slip.setExpiresAt(Instant.now().minusSeconds(1));
        when(repo.findByStatusOrderByCreatedAtAsc(Status.PENDING_VERIFICATION)).thenReturn(List.of(cash, slip));
        service.expireUnpaid();
        assertThat(cash.getStatus()).isEqualTo(Status.EXPIRED);
        assertThat(slip.getStatus()).isEqualTo(Status.PENDING_VERIFICATION);
        verify(appointments).releaseUnpaid(55L, AppointmentService.PAYMENT_EXPIRED);
        verify(appointments).releaseStaleHolds(any(), argThat(keep -> keep.contains(56L) && !keep.contains(55L)));
    }

    @Test
    void donationsNeverTouchBilling() {
        OnlinePayment p = payment(Purpose.DONATION, Status.PENDING_VERIFICATION);
        p.setPatient(null);
        p.setAppointmentId(null);
        p.setMethod(Method.BANK_SLIP);
        when(repo.findByIdForUpdate(7L)).thenReturn(Optional.of(p));
        var r = desk.approve(7L);
        assertThat(r.status()).isEqualTo(Status.SUCCESS);
        // No admin or accountant role here: the donor stays unnamed.
        assertThat(r.payerName()).isEqualTo("Donor");
        verifyNoInteractions(billing, appointments, labTests);
    }

    @Test
    void cashDonationCountsOnlyAfterApproval() {
        OnlinePayment p = service.startDonation(new BigDecimal("2000.00"), "Equipment", Method.CASH, null, null);
        assertThat(p.getStatus()).isEqualTo(Status.PENDING_VERIFICATION);
        assertThat(p.getMethod()).isEqualTo(Method.CASH);
        assertThat(p.getOrderId()).startsWith("CASH-");
        assertThat(p.getCheckoutToken()).isNull();
        assertThat(p.getPaidAt()).isNull();

        when(repo.findByIdForUpdate(p.getId())).thenReturn(Optional.of(p));
        assertThat(desk.approve(p.getId()).status()).isEqualTo(Status.SUCCESS);
        assertThat(p.getPaidAt()).isNotNull();
        verifyNoInteractions(billing);
    }

    @Test
    void invoiceCashIsAddedToThatInvoiceOnceStaffApproveIt() {
        var r = service.payInvoiceInCash(patient(), invoice(InvoiceStatus.PARTIALLY_PAID, "750.00"));
        assertThat(r.status()).isEqualTo(Status.PENDING_VERIFICATION);
        assertThat(r.amount()).isEqualByComparingTo("750");
        assertThat(r.invoiceId()).isEqualTo(40L);
        verifyNoInteractions(billing);

        OnlinePayment p = saved.getFirst();
        when(repo.findByIdForUpdate(p.getId())).thenReturn(Optional.of(p));
        desk.approve(p.getId());
        desk.approve(p.getId());
        assertThat(p.getStatus()).isEqualTo(Status.SUCCESS);
        verify(billing, times(1)).pay(40L, new PaymentRequest(new BigDecimal("750.00"), PaymentMethod.CASH, p.getOrderId()));
        verifyNoMoreInteractions(billing);
    }

    @Test
    void invoiceCashCodeIsReusedAndReplacedWhenTheBalanceChanges() {
        service.payInvoiceInCash(patient(), invoice(InvoiceStatus.UNPAID, "750.00"));
        OnlinePayment first = saved.getFirst();
        when(repo.findByInvoiceIdAndPurposeAndStatus(40L, Purpose.INVOICE, Status.PENDING_VERIFICATION))
                .thenReturn(List.of(first));
        assertThat(service.payInvoiceInCash(patient(), invoice(InvoiceStatus.UNPAID, "750.00")).id()).isEqualTo(first.getId());
        assertThat(saved).hasSize(1);

        service.payInvoiceInCash(patient(), invoice(InvoiceStatus.PARTIALLY_PAID, "500.00"));
        assertThat(saved).hasSize(2);
        assertThat(first.getStatus()).isEqualTo(Status.CANCELED);
    }

    @Test
    void invoicePaidInBillingWithdrawsTheCashCode() {
        service.payInvoiceInCash(patient(), invoice(InvoiceStatus.UNPAID, "750.00"));
        OnlinePayment p = saved.getFirst();
        when(repo.findByInvoiceIdAndPurposeAndStatus(40L, Purpose.INVOICE, Status.PENDING_VERIFICATION))
                .thenReturn(List.of(p));
        service.onInvoiceSettled(new InvoiceSettledEvent(40L, "The invoice was paid in Billing"));
        assertThat(p.getStatus()).isEqualTo(Status.CANCELED);

        when(repo.findByIdForUpdate(p.getId())).thenReturn(Optional.of(p));
        assertThatThrownBy(() -> desk.approve(p.getId())).isInstanceOf(BusinessException.class);
        verifyNoInteractions(billing);
    }

    @Test
    void onlyTheOwnerPaysAnInvoiceAndOnlyWhileMoneyIsOwed() {
        Patient other = patient();
        other.setId(2L);
        assertThatThrownBy(() -> service.payInvoiceInCash(other, invoice(InvoiceStatus.UNPAID, "750.00")))
                .isInstanceOf(ResourceNotFoundException.class);
        assertThatThrownBy(() -> service.payInvoiceInCash(patient(), invoice(InvoiceStatus.PAID, "0.00")))
                .isInstanceOf(BusinessException.class);
        assertThatThrownBy(() -> service.payInvoiceInCash(patient(), invoice(InvoiceStatus.CANCELLED, "750.00")))
                .isInstanceOf(BusinessException.class);
        assertThat(saved).isEmpty();
    }

    // ------------------------------------------------------------------ helpers

    private static InvoiceResponse invoice(InvoiceStatus status, String balance) {
        BigDecimal b = new BigDecimal(balance);
        return new InvoiceResponse(40L, "INV-2026-ABC123", 1L, "P-1", "Test Patient", null, status, b, BigDecimal.ZERO,
                BigDecimal.ZERO, BigDecimal.ZERO, b, BigDecimal.ZERO, b, null, "admin", Instant.now(), List.of(), List.of());
    }

    private static Patient patient() {
        Patient pt = new Patient();
        pt.setId(1L);
        pt.setFirstName("Test");
        pt.setLastName("Patient");
        return pt;
    }

    private static OnlinePayment payment(Purpose purpose, Status status) {
        OnlinePayment p = new OnlinePayment();
        p.setId(7L);
        p.setOrderId("ORD");
        p.setPatient(patient());
        p.setPurpose(purpose);
        p.setStatus(status);
        p.setAppointmentId(55L);
        p.setAmount(new BigDecimal("1500.00"));
        p.setDescription("x");
        p.setExpiresAt(Instant.now().plusSeconds(600));
        return p;
    }

    private static Appointment appointment(AppointmentStatus status) {
        Doctor d = new Doctor();
        d.setFirstName("Nimal");
        d.setLastName("Perera");
        Appointment a = new Appointment();
        a.setId(55L);
        a.setDoctor(d);
        a.setPatient(patient());
        a.setAppointmentDate(LocalDate.now().plusDays(3));
        a.setStartTime(LocalTime.of(10, 0));
        a.setEndTime(LocalTime.of(10, 20));
        a.setFee(new BigDecimal("1500.00"));
        a.setStatus(status);
        return a;
    }

    private static LabTest labTest(Long id) {
        LabTestType type = new LabTestType();
        type.setName("FBC");
        LabTest t = new LabTest();
        t.setId(id);
        t.setRequestNo("LB-" + id);
        t.setTestType(type);
        t.setPrice(new BigDecimal("600.00"));
        t.setStatus(LabTestStatus.COMPLETED);
        return t;
    }
}
