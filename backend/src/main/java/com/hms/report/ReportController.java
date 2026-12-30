package com.hms.report;

import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;

@RestController
@RequestMapping("/api/reports")
@RequiredArgsConstructor
public class ReportController {

    private final ReportService service;
    private final DispensedReportService dispensed;

    /** Illnesses and the medicines given for them; every view and export is written to the audit log. */
    @GetMapping("/dispensed-medicines")
    @PreAuthorize("hasRole('ADMIN')")
    public DispensedReport dispensedMedicines(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                              @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                                              @RequestParam(required = false) String medicine,
                                              @RequestParam(required = false) String diagnosis,
                                              @RequestParam(required = false) Long doctorId,
                                              @RequestParam(required = false) Long departmentId,
                                              @RequestParam(defaultValue = "false") boolean export,
                                              jakarta.servlet.http.HttpServletRequest http) {
        return dispensed.report(check(from, to), to, medicine, diagnosis, doctorId, departmentId, export,
                com.hms.security.ClientIp.of(http));
    }

    @GetMapping("/patients")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST')")
    public ReportResponse patients(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                   @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return service.patients(check(from, to), to);
    }

    @GetMapping("/appointments")
    @PreAuthorize("hasAnyRole('ADMIN','RECEPTIONIST')")
    public ReportResponse appointments(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                       @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return service.appointments(check(from, to), to);
    }

    @GetMapping("/revenue")
    @PreAuthorize("hasAnyRole('ADMIN','ACCOUNTANT')")
    public ReportResponse revenue(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                  @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return service.revenue(check(from, to), to);
    }

    @GetMapping("/pharmacy")
    @PreAuthorize("hasAnyRole('ADMIN','PHARMACIST')")
    public ReportResponse pharmacy(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                   @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return service.pharmacy(check(from, to), to);
    }

    @GetMapping("/laboratory")
    @PreAuthorize("hasAnyRole('ADMIN','LAB_STAFF')")
    public ReportResponse laboratory(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                     @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return service.laboratory(check(from, to), to);
    }

    @GetMapping("/staff")
    @PreAuthorize("hasRole('ADMIN')")
    public ReportResponse staff(@RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return service.staff(check(from, to), to);
    }

    private static LocalDate check(LocalDate from, LocalDate to) {
        if (to.isBefore(from)) {
            throw new IllegalArgumentException("'to' must be on or after 'from'");
        }
        if (from.plusYears(2).isBefore(to)) {
            throw new IllegalArgumentException("Report period cannot exceed 2 years");
        }
        return from;
    }
}
