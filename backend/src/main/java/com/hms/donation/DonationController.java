package com.hms.donation;

import com.hms.common.RateLimiter;
import com.hms.common.storage.SecureFileStore;
import com.hms.donation.DonationDtos.*;
import com.hms.payment.OnlinePayment;
import com.hms.payment.PaymentDtos.SlipDetails;
import com.hms.payment.PaymentVerifier;
import com.hms.security.ClientIp;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import java.time.Duration;
import java.time.LocalDate;

@RestController
@RequiredArgsConstructor
public class DonationController {

    private final DonationService service;
    private final PaymentVerifier verifier;
    private final RateLimiter starts = new RateLimiter(10, Duration.ofMinutes(15));
    private final RateLimiter reads = new RateLimiter(300, Duration.ofMinutes(5));

    @GetMapping("/api/public/donations/settings")
    public DonationSettings settings() {
        return service.settings();
    }

    @PostMapping("/api/public/donations")
    @ResponseStatus(HttpStatus.CREATED)
    public PublicDonation donate(@Valid @RequestBody DonationRequest req, HttpServletRequest http) {
        limit(starts, http);
        return service.start(req, null, null);
    }

    @PostMapping(path = "/api/public/donations/slip", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public PublicDonation donateWithSlip(@Valid @ModelAttribute DonationRequest req, @Valid @ModelAttribute SlipDetails slip,
                                         @RequestPart("file") MultipartFile file, HttpServletRequest http) {
        limit(starts, http);
        return service.start(req, SecureFileStore.check(file), slip);
    }

    /** The thank-you page; also asks PayHere when the notification has not arrived yet. */
    @GetMapping("/api/public/donations/{token}")
    public PublicDonation get(@PathVariable String token, HttpServletRequest http) {
        limit(reads, http);
        verifier.check(service.paymentId(token));
        return service.get(token);
    }

    /** Sandbox testing only (hms.payments.dev-simulate=true). */
    @PostMapping("/api/public/donations/{token}/simulate")
    public PublicDonation simulate(@PathVariable String token, HttpServletRequest http) {
        limit(starts, http);
        return service.simulate(token);
    }

    @GetMapping("/api/donations")
    @PreAuthorize("hasAnyRole('ADMIN','ACCOUNTANT')")
    public DonationReport list(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                               @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                               @RequestParam(required = false) String purpose,
                               @RequestParam(required = false) OnlinePayment.Status status,
                               @RequestParam(required = false) OnlinePayment.Method method,
                               @RequestParam(defaultValue = "false") boolean export) {
        if (to.isBefore(from)) {
            throw new IllegalArgumentException("'to' must be on or after 'from'");
        }
        return service.report(from, to, purpose, status, method, export);
    }

    private static void limit(RateLimiter limiter, HttpServletRequest http) {
        if (!limiter.tryAcquire(ClientIp.of(http))) {
            throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS,
                    "Too many requests from this device. Please wait a few minutes and try again.");
        }
    }
}
