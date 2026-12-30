package com.hms.payment;

import com.hms.appointment.Appointment;
import com.hms.appointment.AppointmentService;
import com.hms.appointment.AppointmentStatus;
import com.hms.audit.AuditService;
import com.hms.common.storage.SecureFileStore;
import com.hms.donation.DonationRepository;
import com.hms.billing.BillingService;
import com.hms.billing.InvoiceItemRepository;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.doctor.Doctor;
import com.hms.lab.LabDtos.LabTestResponse;
import com.hms.lab.LabTestRepository;
import com.hms.lab.LabTestStatus;
import com.hms.patient.Patient;
import com.hms.payment.OnlinePaymentService.NotifyResult;
import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

/** PayHere signing and notification checks, and the rules for unlocking bookings and lab reports. */
class OnlinePaymentTest {

    private static final String SECRET = "TestSecret123";
    private static final String ORDER = "HMSA000000000001";

    private final PayHereGateway gateway = new PayHereGateway(new PayHereProperties("1239920", SECRET, true, null, null));
    private final OnlinePaymentRepository repo = mock(OnlinePaymentRepository.class);
    private final AppointmentService appointments = mock(AppointmentService.class);
    private final LabTestRepository labTests = mock(LabTestRepository.class);
    private final InvoiceItemRepository invoiceItems = mock(InvoiceItemRepository.class);
    private final BillingService billing = mock(BillingService.class);
    private final AuditService audit = mock(AuditService.class);
    private final SecureFileStore files = mock(SecureFileStore.class);
    private final DonationRepository donations = mock(DonationRepository.class);

    private OnlinePaymentService service(boolean enabled, boolean simulate) {
        return new OnlinePaymentService(repo, gateway,
                new PaymentProperties(enabled, 15, simulate, "http://localhost:8080", null, 24, "Bank"),
                appointments, labTests, invoiceItems, billing, audit, files, donations);
    }

    // Reference values computed independently (Python hashlib) for merchant 1239920 and secret TestSecret123.
    @Test
    void checkoutHashMatchesPayHereFormula() {
        assertThat(gateway.checkoutHash(ORDER, new BigDecimal("1500"), "LKR"))
                .isEqualTo("1BB401ED946623516C06309BAFCED21D");
        assertThat(PayHereGateway.formatAmount(new BigDecimal("1500"))).isEqualTo("1500.00");
        assertThat(PayHereGateway.formatAmount(new BigDecimal("12345.678"))).isEqualTo("12345.68");
    }

    @Test
    void validNotificationSignatureIsAccepted() {
        assertThat(gateway.validNotification(notice("1500.00", "2", "7F84B198AE33AC245C37D70DA7F05539"))).isTrue();
        // lower-case signatures are fine too
        assertThat(gateway.validNotification(notice("1500.00", "2", "7f84b198ae33ac245c37d70da7f05539"))).isTrue();
    }

    @Test
    void tamperedNotificationIsRejected() {
        assertThat(gateway.validNotification(notice("1500.00", "2", "0000000000000000000000000000000"))).isFalse();
        // amount changed after signing
        assertThat(gateway.validNotification(notice("15.00", "2", "7F84B198AE33AC245C37D70DA7F05539"))).isFalse();
        Map<String, String> otherMerchant = notice("1500.00", "2", "7F84B198AE33AC245C37D70DA7F05539");
        otherMerchant.put("merchant_id", "999");
        assertThat(gateway.validNotification(otherMerchant)).isFalse();
    }

    @Test
    void missingSecretMeansNotConfigured() {
        assertThat(new PayHereProperties("1239920", "PASTE_SANDBOX_SECRET_HERE", true, null, null).configured()).isFalse();
        assertThat(new PayHereProperties("1239920", "", true, null, null).configured()).isFalse();
        assertThat(new PayHereProperties("1239920", SECRET, true, null, null).toString()).doesNotContain(SECRET);
        OnlinePaymentService s = new OnlinePaymentService(repo,
                new PayHereGateway(new PayHereProperties("1239920", "", true, null, null)),
                new PaymentProperties(true, 15, false, null, null, 24, null), appointments, labTests, invoiceItems, billing, audit, files, donations);
        assertThatThrownBy(s::requireConfigured).isInstanceOf(ResponseStatusException.class)
                .hasMessageContaining("not configured");
    }

    @Test
    void successfulNotificationConfirmsTheBookingOnce() {
        OnlinePayment p = appointmentPayment();
        when(repo.findByOrderIdForUpdate(ORDER)).thenReturn(Optional.of(p));
        Appointment a = appointment();
        when(appointments.find(55L)).thenReturn(a);
        when(appointments.confirmPaid(55L)).thenReturn(true);
        when(billing.recordOnlinePayment(any(), anyList(), any(), any(), anyString(), anyString(), anyString())).thenReturn(900L);

        OnlinePaymentService s = service(true, false);
        assertThat(s.handleNotification(signed("1500.00", "2"))).isEqualTo(NotifyResult.ACCEPTED);
        assertThat(p.getStatus()).isEqualTo(OnlinePayment.Status.SUCCESS);
        assertThat(p.getInvoiceId()).isEqualTo(900L);
        assertThat(p.getCheckoutToken()).isNull();
        verify(appointments).confirmPaid(55L);

        // PayHere may send the same notification again: nothing is billed twice.
        assertThat(s.handleNotification(signed("1500.00", "2"))).isEqualTo(NotifyResult.DUPLICATE);
        verify(billing, times(1)).recordOnlinePayment(any(), anyList(), any(), any(), anyString(), anyString(), anyString());
    }

    @Test
    void wrongAmountOrBadSignatureChangesNothing() {
        OnlinePayment p = appointmentPayment();
        when(repo.findByOrderIdForUpdate(ORDER)).thenReturn(Optional.of(p));
        OnlinePaymentService s = service(true, false);

        assertThat(s.handleNotification(signed("10.00", "2"))).isEqualTo(NotifyResult.MISMATCH);
        Map<String, String> forged = signed("1500.00", "2");
        forged.put("md5sig", "ABCDEF");
        assertThat(s.handleNotification(forged)).isEqualTo(NotifyResult.INVALID_SIGNATURE);
        assertThat(p.getStatus()).isEqualTo(OnlinePayment.Status.PENDING);
        verifyNoInteractions(billing);
        verify(appointments, never()).confirmPaid(anyLong());
    }

    @Test
    void cancelledPaymentKeepsTheHoldUntilItExpires() {
        OnlinePayment p = appointmentPayment();
        when(repo.findByOrderIdForUpdate(ORDER)).thenReturn(Optional.of(p));
        assertThat(service(true, false).handleNotification(signed("1500.00", "-1"))).isEqualTo(NotifyResult.ACCEPTED);
        assertThat(p.getStatus()).isEqualTo(OnlinePayment.Status.CANCELED);
        verify(appointments, never()).releaseUnpaid(anyLong(), anyString());
    }

    @Test
    void expiredHoldReleasesTheSlot() {
        OnlinePayment p = appointmentPayment();
        p.setExpiresAt(Instant.now().minusSeconds(5));
        when(repo.findByStatusAndExpiresAtBefore(eq(OnlinePayment.Status.PENDING), any())).thenReturn(List.of(p));
        service(true, false).expireUnpaid();
        assertThat(p.getStatus()).isEqualTo(OnlinePayment.Status.EXPIRED);
        verify(appointments).releaseUnpaid(55L, AppointmentService.PAYMENT_EXPIRED);
        verify(appointments).releaseStaleHolds(any(), anyCollection());
    }

    @Test
    void labResultsStayHiddenUntilPaid() {
        LabTestResponse unpaid = lab(1L, false, false);
        LabTestResponse paidOnline = lab(2L, true, true);
        LabTestResponse paidAtCounter = lab(3L, true, false);
        when(invoiceItems.findPaidSourceIds(eq(BillingService.LAB_TEST), anyCollection())).thenReturn(List.of(3L));

        List<LabTestResponse> seen = service(true, false).forPatient(List.of(unpaid, paidOnline, paidAtCounter));
        assertThat(seen.get(0).reportLocked()).isTrue();
        assertThat(seen.get(0).resultValue()).isNull();
        assertThat(seen.get(0).doctorComment()).isNull();
        assertThat(seen.get(1).resultValue()).isEqualTo("5.4");
        assertThat(seen.get(2).resultValue()).isEqualTo("5.4");

        // With online payment switched off, nothing is hidden.
        assertThat(service(false, false).forPatient(List.of(unpaid)).getFirst().resultValue()).isEqualTo("5.4");
    }

    @Test
    void patientsCannotOpenSomeoneElsesPayment() {
        OnlinePayment p = appointmentPayment();
        p.setId(77L);
        when(repo.findById(77L)).thenReturn(Optional.of(p));
        assertThatThrownBy(() -> service(true, false).get(999L, 77L)).isInstanceOf(ResourceNotFoundException.class);
        assertThat(service(true, false).get(1L, 77L).orderId()).isEqualTo(ORDER);
    }

    @Test
    void simulatorOnlyWorksWhenTurnedOnInSandbox() {
        assertThatThrownBy(() -> service(true, false).simulate(1L, 77L)).isInstanceOf(ResponseStatusException.class);
        OnlinePayment p = appointmentPayment();
        p.setId(77L);
        when(repo.findById(77L)).thenReturn(Optional.of(p));
        when(repo.findByOrderIdForUpdate(ORDER)).thenReturn(Optional.of(p));
        when(appointments.find(55L)).thenReturn(appointment());
        when(appointments.confirmPaid(55L)).thenReturn(true);
        assertThat(service(true, true).simulate(1L, 77L)).isEqualTo(NotifyResult.ACCEPTED);
        assertThat(p.getStatus()).isEqualTo(OnlinePayment.Status.SUCCESS);
    }

    // ------------------------------------------------------------------ helpers

    private Map<String, String> notice(String amount, String status, String sig) {
        Map<String, String> n = new HashMap<>();
        n.put("merchant_id", "1239920");
        n.put("order_id", ORDER);
        n.put("payment_id", "320025071278");
        n.put("payhere_amount", amount);
        n.put("payhere_currency", "LKR");
        n.put("status_code", status);
        n.put("md5sig", sig);
        return n;
    }

    private Map<String, String> signed(String amount, String status) {
        return notice(amount, status, gateway.notificationSignature("1239920", ORDER, amount, "LKR", status));
    }

    private static Patient patient() {
        Patient pt = new Patient();
        pt.setId(1L);
        pt.setFirstName("Test");
        pt.setLastName("Patient");
        return pt;
    }

    private static OnlinePayment appointmentPayment() {
        OnlinePayment p = new OnlinePayment();
        p.setOrderId(ORDER);
        p.setPatient(patient());
        p.setPurpose(OnlinePayment.Purpose.APPOINTMENT);
        p.setAppointmentId(55L);
        p.setAmount(new BigDecimal("1500.00"));
        p.setDescription("Consultation");
        p.setCheckoutToken("T".repeat(40));
        p.setExpiresAt(Instant.now().plusSeconds(600));
        return p;
    }

    private static Appointment appointment() {
        Doctor d = new Doctor();
        d.setFirstName("Nimal");
        d.setLastName("Perera");
        Appointment a = new Appointment();
        a.setId(55L);
        a.setDoctor(d);
        a.setPatient(patient());
        a.setAppointmentDate(LocalDate.now().plusDays(1));
        a.setStartTime(LocalTime.of(10, 0));
        a.setFee(new BigDecimal("1500.00"));
        a.setStatus(AppointmentStatus.PENDING_PAYMENT);
        return a;
    }

    private static LabTestResponse lab(Long id, boolean billed, boolean paidOnline) {
        return new LabTestResponse(id, "LB-" + id, 1L, "PT-1", "Test Patient", 40, "MALE", 2L, "Dr. Nimal Perera", 3L,
                "HbA1c", "Biochemistry", "Blood", "4 - 5.6", "%", null, LabTestStatus.COMPLETED, null, "S-1",
                Instant.now(), "Lab", "5.4", "ok", false, Instant.now(), "Lab", new BigDecimal("2500.00"), billed,
                Instant.now(), "General", null, null, null, null, null, "Fine", paidOnline, false);
    }

    @Test
    void pastedSettingsAreCleanedUp() {
        assertEquals("https://goliath-x.ngrok-free.dev",
                PaymentProperties.siteAddress(" https://goliath-x.ngrok-free.dev -> http://localhost:8080"));
        assertEquals("https://a.ngrok-free.app", PaymentProperties.siteAddress("\"https://a.ngrok-free.app/\""));
        assertEquals("https://a.ngrok-free.app", PaymentProperties.siteAddress("https://a.ngrok-free.app/api/x"));
        PayHereProperties quoted = new PayHereProperties(" 1239920 ", " \"Secret123\" ", true, null, null);
        assertEquals("1239920", quoted.merchantId());
        assertEquals("Secret123", quoted.merchantSecret());
        assertTrue(quoted.configured());
        assertFalse(new PayHereProperties("1239920", "PASTE_SANDBOX_SECRET_HERE", true, null, null).configured());
        assertFalse(new PayHereProperties("1239920", "abc def", true, null, null).configured());
        assertFalse(new PayHereProperties("1239920", "", true, null, null).configured());
        assertFalse(quoted.toString().contains("Secret123"));
    }
}
