package com.hms.portal;

import com.hms.appointment.AppointmentDtos.AppointmentResponse;
import com.hms.appointment.AppointmentStatus;
import com.hms.billing.BillingDtos.InvoiceResponse;
import com.hms.billing.BillingDtos.InvoiceSummary;
import com.hms.common.dto.PageResponse;
import com.hms.doctor.DoctorDtos.AvailableSlot;
import com.hms.emr.EmrDtos.PrescriptionResponse;
import com.hms.lab.LabDtos.LabTestResponse;
import com.hms.patient.PatientDtos.PatientResponse;
import com.hms.portal.PortalDtos.*;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;

@RestController
@RequestMapping("/api/portal")
@RequiredArgsConstructor
@PreAuthorize("hasRole('PATIENT')")
public class PortalController {

    private final PortalService service;
    private final com.hms.payment.PaymentVerifier verifier;

    @GetMapping("/notifications")
    public List<PortalNotice> notifications() {
        return service.notices();
    }

    @GetMapping("/me")
    public PatientResponse me() {
        return service.profile();
    }

    @PutMapping("/me")
    public PatientResponse updateMe(@Valid @RequestBody ContactUpdateRequest req) {
        return service.updateContact(req);
    }

    @GetMapping("/appointments")
    public PageResponse<AppointmentResponse> appointments(
            @RequestParam(required = false) AppointmentStatus status,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "50") int size) {
        return service.appointments(status, from, to, page, size);
    }

    @PostMapping("/appointments")
    @ResponseStatus(HttpStatus.CREATED)
    public AppointmentResponse book(@Valid @RequestBody PortalBookRequest req) {
        return service.book(req);
    }

    @PatchMapping("/appointments/{id}/cancel")
    public AppointmentResponse cancel(@PathVariable Long id) {
        return service.cancel(id);
    }

    @GetMapping("/doctors/{id}/slots")
    public List<AvailableSlot> slots(@PathVariable Long id,
                                     @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        return service.slots(id, date);
    }

    @GetMapping("/prescriptions")
    public PageResponse<PrescriptionResponse> prescriptions(@RequestParam(defaultValue = "0") int page,
                                                            @RequestParam(defaultValue = "50") int size) {
        return service.prescriptions(page, size);
    }

    @GetMapping("/lab-results")
    public PageResponse<LabTestResponse> labResults(@RequestParam(defaultValue = "0") int page,
                                                    @RequestParam(defaultValue = "50") int size) {
        return service.labResults(page, size);
    }

    @GetMapping("/doctors/{id}/availability")
    public com.hms.doctor.DoctorDtos.DayAvailability availability(@PathVariable Long id,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        return service.availability(id, date);
    }

    @GetMapping("/doctors/{id}/calendar")
    public List<com.hms.doctor.DoctorDtos.DayStatus> calendar(@PathVariable Long id,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(defaultValue = "14") int days) {
        return service.calendar(id, from, days);
    }

    @GetMapping("/lab-tests")
    public PageResponse<LabTestResponse> labTests(@RequestParam(defaultValue = "0") int page,
                                                  @RequestParam(defaultValue = "50") int size) {
        return service.labTests(page, size);
    }

    @GetMapping("/lab-tests/{id}")
    public LabTestResponse labTest(@PathVariable Long id) {
        return service.labTest(id);
    }

    @GetMapping("/lab-tests/due")
    public com.hms.payment.PaymentDtos.LabDue labDue() {
        return service.labDue();
    }

    /** Pays for all completed lab reports that are not paid yet: on PayHere, or CASH at reception. */
    @PostMapping("/lab-tests/pay")
    @ResponseStatus(HttpStatus.CREATED)
    public com.hms.payment.PaymentDtos.PaymentResponse payLab(
            @RequestParam(defaultValue = "PAYHERE") com.hms.payment.OnlinePayment.Method method) {
        noSlip(method);
        return service.payLab(method, null, null);
    }

    @PostMapping(path = "/lab-tests/pay-slip", consumes = org.springframework.http.MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public com.hms.payment.PaymentDtos.PaymentResponse payLabSlip(
            @RequestPart("file") org.springframework.web.multipart.MultipartFile file,
            @Valid @ModelAttribute com.hms.payment.PaymentDtos.SlipDetails details) {
        return service.payLab(com.hms.payment.OnlinePayment.Method.BANK_SLIP,
                com.hms.common.storage.SecureFileStore.check(file), details);
    }

    @PostMapping(path = "/appointments/{id}/pay-slip", consumes = org.springframework.http.MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public com.hms.payment.PaymentDtos.PaymentResponse payAppointmentSlip(@PathVariable Long id,
            @RequestPart("file") org.springframework.web.multipart.MultipartFile file,
            @Valid @ModelAttribute com.hms.payment.PaymentDtos.SlipDetails details) {
        return service.payAppointment(id, com.hms.payment.OnlinePayment.Method.BANK_SLIP,
                com.hms.common.storage.SecureFileStore.check(file), details);
    }

    private static void noSlip(com.hms.payment.OnlinePayment.Method method) {
        if (method == com.hms.payment.OnlinePayment.Method.BANK_SLIP) {
            throw new IllegalArgumentException("Please attach the bank slip");
        }
    }

    @PostMapping("/appointments/{id}/pay")
    @ResponseStatus(HttpStatus.CREATED)
    public com.hms.payment.PaymentDtos.PaymentResponse payAppointment(@PathVariable Long id,
            @RequestParam(defaultValue = "PAYHERE") com.hms.payment.OnlinePayment.Method method) {
        noSlip(method);
        return service.payAppointment(id, method, null, null);
    }

    @GetMapping("/payments")
    public List<com.hms.payment.PaymentDtos.PaymentResponse> payments() {
        return service.payments();
    }

    @GetMapping("/payments/settings")
    public com.hms.payment.PaymentDtos.PaymentSettings paymentSettings() {
        return service.paymentSettings();
    }

    /** Also asks PayHere about the payment when its notification has not arrived (needs a PayHere API key). */
    @GetMapping("/payments/{id}")
    public com.hms.payment.PaymentDtos.PaymentResponse payment(@PathVariable Long id) {
        service.payment(id); // refuses someone else's payment before PayHere is asked
        verifier.check(id);
        return service.payment(id);
    }

    /** Sandbox testing only (hms.payments.dev-simulate=true): confirms the payment without PayHere. */
    @PostMapping("/payments/{id}/simulate")
    public com.hms.payment.PaymentDtos.PaymentResponse simulate(@PathVariable Long id) {
        return service.simulatePayment(id);
    }

    @GetMapping("/lab-info")
    public LabInfo labInfo() {
        return service.labInfo();
    }

    @GetMapping("/documents")
    public List<com.hms.patient.PatientDtos.DocumentResponse> documents() {
        return service.documents();
    }

    @PostMapping(path = "/documents", consumes = org.springframework.http.MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public com.hms.patient.PatientDtos.DocumentResponse upload(
            @RequestPart("file") org.springframework.web.multipart.MultipartFile file,
            @RequestParam(required = false) @jakarta.validation.constraints.Size(max = 40) String category,
            @RequestParam(required = false) @jakarta.validation.constraints.Size(max = 255) String description) {
        return service.upload(file, category, description);
    }

    @GetMapping("/documents/{documentId}")
    public org.springframework.http.ResponseEntity<byte[]> download(@PathVariable Long documentId) {
        var c = service.download(documentId);
        return org.springframework.http.ResponseEntity.ok()
                .contentType(org.springframework.http.MediaType.parseMediaType(c.contentType()))
                .header(org.springframework.http.HttpHeaders.CONTENT_DISPOSITION,
                        org.springframework.http.ContentDisposition.attachment()
                                .filename(c.name(), java.nio.charset.StandardCharsets.UTF_8).build().toString())
                .header("X-Content-Type-Options", "nosniff")
                .body(c.data());
    }

    @DeleteMapping("/documents/{documentId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteDocument(@PathVariable Long documentId) {
        service.deleteDocument(documentId);
    }

    @GetMapping("/invoices")
    public PageResponse<InvoiceSummary> invoices(@RequestParam(defaultValue = "0") int page,
                                                 @RequestParam(defaultValue = "50") int size) {
        return service.invoices(page, size);
    }

    /** Cash at reception for an unpaid invoice; it counts once staff approve it. */
    @PostMapping("/invoices/{id}/pay-cash")
    @ResponseStatus(HttpStatus.CREATED)
    public com.hms.payment.PaymentDtos.PaymentResponse payInvoice(@PathVariable Long id) {
        return service.payInvoice(id);
    }

    @GetMapping("/invoices/{id}")
    public InvoiceResponse invoice(@PathVariable Long id) {
        return service.invoice(id);
    }
}
