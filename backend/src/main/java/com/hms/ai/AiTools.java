package com.hms.ai;

import com.hms.admission.AdmissionController;
import com.hms.admission.AdmissionStatus;
import com.hms.ai.AiTool.Param;
import com.hms.appointment.AppointmentController;
import com.hms.appointment.AppointmentDtos.AppointmentResponse;
import com.hms.appointment.AppointmentRepository;
import com.hms.appointment.AppointmentStatus;
import com.hms.billing.BillingController;
import com.hms.billing.BillingDtos.InvoiceSummary;
import com.hms.billing.InvoiceRepository;
import com.hms.billing.InvoiceStatus;
import com.hms.billing.PaymentRepository;
import com.hms.common.dto.PageResponse;
import com.hms.department.DepartmentController;
import com.hms.doctor.DoctorDtos.AvailableSlot;
import com.hms.doctor.DoctorDtos.PublicDoctor;
import com.hms.doctor.DoctorPatients;
import com.hms.doctor.DoctorService;
import com.hms.donation.DonationRepository;
import com.hms.emr.EmrController;
import com.hms.emr.EmrDtos.PrescriptionResponse;
import com.hms.emr.EmrDtos.RecordResponse;
import com.hms.emr.PatientHistoryController;
import com.hms.emr.PrescriptionStatus;
import com.hms.lab.LabController;
import com.hms.lab.LabDtos.LabTestResponse;
import com.hms.lab.LabTestStatus;
import com.hms.patient.PatientController;
import com.hms.patient.PatientDtos.PatientSummary;
import com.hms.patient.PatientRepository;
import com.hms.payment.PaymentDeskController;
import com.hms.pharmacy.PharmacyController;
import com.hms.pharmacy.PharmacyDtos.BatchResponse;
import com.hms.security.CurrentUser;
import com.hms.user.RoleName;
import lombok.RequiredArgsConstructor;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.temporal.Temporal;
import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.function.Function;

import static com.hms.user.RoleName.*;

/**
 * Everything the assistant can look up. Staff tools call the same controllers the app uses, as the signed-in person,
 * so the access rules on those endpoints apply here too and cannot drift apart. The few counts that have no endpoint
 * are limited by the tool's own role list, which {@link AiAssistantService} checks before running anything.
 */
@Component
@RequiredArgsConstructor
public class AiTools {

    private static final Param PERIOD = Param.choice("period", "The period to look at", Period.NAMES).must();
    private static final Param DATE =
            Param.text("date", "Date as yyyy-MM-dd, or today / tomorrow / yesterday. Default today");
    private static final Param WHICH_PATIENT = Param.person("patient",
            "Patient number or full name. Leave empty for the patient the user has open");
    private static final Param WHICH_DOCTOR = Param.text("doctor", "Doctor's name or part of it").must();

    private final AiProperties props;
    private final AppointmentController appointments;
    private final AppointmentRepository appointmentRepository;
    private final PatientController patients;
    private final PatientRepository patientRepository;
    private final PatientHistoryController histories;
    private final EmrController records;
    private final LabController lab;
    private final PharmacyController pharmacy;
    private final BillingController billing;
    private final InvoiceRepository invoices;
    private final PaymentRepository payments;
    private final PaymentDeskController paymentDesk;
    private final AdmissionController admissions;
    private final DonationRepository donations;
    private final DoctorService doctors;
    private final DoctorPatients doctorPatients;
    private final DepartmentController departments;

    List<AiTool> forRole(RoleName role) {
        return staff().stream().filter(t -> t.roles().contains(role)).toList();
    }

    List<AiTool> forVisitors() {
        return List.of(
                tool("list_departments", "Departments of the hospital", Set.of(),
                        a -> departments.publicList().stream().map(d -> row("name", d.name(), "about", d.description(),
                                "location", d.location())).toList()),
                tool("list_doctors", "Doctors with specialty, department and consultation fee", Set.of(), a -> {
                    String q = lower(a.text("search"));
                    return rows(doctors.publicList().stream().filter(d -> q == null || lower(d.fullName() + " "
                            + d.specialization() + " " + d.departmentName()).contains(q)).toList(), AiTools::doctorRow);
                }, Param.text("search", "Optional name, specialty or department")),
                tool("doctor_availability", "The days in the next week when a doctor can be booked", Set.of(), a -> {
                    PublicDoctor d = oneDoctor(a.text("doctor"));
                    return row("doctor", d.fullName(), "consultationFeeLkr", d.consultationFee(), "days",
                            doctors.calendar(d.id(), a.today(), 7).stream().map(x -> row("date", x.date(),
                                    "day", x.date().getDayOfWeek(), "freeTimes", x.free())).toList());
                }, WHICH_DOCTOR),
                tool("hospital_info", "Opening hours, address, phone, how to book, pay and donate", Set.of(),
                        a -> row("info", props.hospitalInfo())));
    }

    private List<AiTool> staff() {
        List<AiTool> all = new ArrayList<>();
        all.addAll(managementTools());
        all.addAll(doctorTools());
        all.addAll(wardAndDeskTools());
        all.addAll(pharmacyAndFinanceTools());
        return all;
    }

    private List<AiTool> managementTools() {
        return List.of(
                tool("patients_registered", "How many patients registered in a period", Set.of(ADMIN), a -> {
                    Period p = a.period();
                    return withPeriod(p, "registered",
                            patientRepository.countByCreatedAtGreaterThanEqual(p.start(zone()))
                                    - patientRepository.countByCreatedAtGreaterThanEqual(p.end(zone())),
                            "allPatients", patientRepository.count());
                }, PERIOD),
                tool("revenue", "Money received from patients in a period by payment method, and donations separately",
                        Set.of(ADMIN, ACCOUNTANT), a -> {
                            Period p = a.period();
                            Instant from = p.start(zone());
                            Instant to = p.end(zone());
                            return withPeriod(p, "currency", "LKR",
                                    "receivedFromPatients", payments.totalReceived(from, to),
                                    "byMethod", pairs(payments.byMethod(from, to)),
                                    "billed", invoices.totalBilled(from, to),
                                    "donationsReceived", donations.received(from, to));
                        }, PERIOD),
                tool("appointments_by_department", "Number of appointments per department, busiest first", Set.of(ADMIN),
                        a -> withPeriod(a.period(), "departments", pairs(
                                appointmentRepository.countByDepartment(a.period().from(), a.period().to()))), PERIOD),
                tool("appointment_status_counts", "Number of appointments per status (confirmed, completed, cancelled...)",
                        Set.of(ADMIN), a -> withPeriod(a.period(), "statuses", pairs(
                                appointmentRepository.countByStatus(a.period().from(), a.period().to()))), PERIOD),
                tool("pending_lab_requests", "Lab tests waiting for a sample or a result", Set.of(ADMIN, LAB_STAFF),
                        a -> row("waitingForSample", labQueue(LabTestStatus.REQUESTED),
                                "waitingForResult", labQueue(LabTestStatus.SAMPLE_COLLECTED))),
                tool("low_stock_medicines", "Medicines at or below their reorder level", Set.of(ADMIN, PHARMACIST),
                        a -> rows(pharmacy.alerts().lowStock(), m -> row("medicine", m.name(), "strength", m.strength(),
                                "inStock", m.stockQuantity(), "reorderLevel", m.reorderLevel()))));
    }

    private List<AiTool> doctorTools() {
        return List.of(
                tool("my_appointments", "The doctor's own appointments on a date", Set.of(DOCTOR),
                        a -> appointmentsOn(a.date("date"), null), DATE),
                tool("my_appointment_requests", "Bookings waiting for this doctor to accept or reject", Set.of(DOCTOR),
                        a -> page(appointments.search(null, null, null, AppointmentStatus.PENDING_DOCTOR_APPROVAL, null,
                                null, 0, max()), AiTools::appointmentRow)),
                tool("search_my_patient", "Find one of the doctor's own patients by name or number", Set.of(DOCTOR),
                        a -> rows(patients.search(need(a.text("search"), "search"), null, 0, 50).content().stream()
                                .filter(p -> isMine(p.id())).toList(), AiTools::patientRow),
                        Param.person("search", "Name or patient number").must()),
                tool("patient_history_summary",
                        "A patient's allergies, conditions, visits, medicines, tests and admissions", Set.of(DOCTOR), a -> {
                            var h = histories.history(myPatient(a));
                            var p = h.patient();
                            return row("patientNo", p.patientNo(), "name", p.fullName(), "age", p.age(),
                                    "gender", p.gender(), "bloodGroup", p.bloodGroup(), "allergies", p.allergies(),
                                    "chronicConditions", p.chronicConditions(),
                                    "consultations", few(h.records(), 8, AiTools::recordRow),
                                    "labTests", few(h.labTests(), 8, AiTools::resultRow),
                                    "admissions", few(h.admissions(), 5, x -> row("admitted", day(x.admittedAt()),
                                            "discharged", day(x.dischargedAt()), "reason", x.reason(),
                                            "summary", x.dischargeSummary())));
                        }, WHICH_PATIENT),
                tool("patient_latest_lab_results", "A patient's newest laboratory results", Set.of(DOCTOR),
                        a -> page(lab.search(null, LabTestStatus.COMPLETED, myPatient(a), false, false, 0, 10),
                                AiTools::resultRow), WHICH_PATIENT),
                tool("patient_previous_consultations", "A patient's previous consultations, newest first", Set.of(DOCTOR),
                        a -> page(records.search(myPatient(a), false, 0, 10), AiTools::recordRow), WHICH_PATIENT),
                tool("my_pending_lab_results",
                        "Finished lab results the doctor has not reviewed, and how many tests are still in the lab",
                        Set.of(DOCTOR), a -> row(
                                "toReview", page(lab.search(null, LabTestStatus.COMPLETED, null, true, true, 0, max()),
                                        AiTools::resultRow),
                                "waitingForSample",
                                lab.search(null, LabTestStatus.REQUESTED, null, true, false, 0, 1).totalElements(),
                                "inTheLab",
                                lab.search(null, LabTestStatus.SAMPLE_COLLECTED, null, true, false, 0, 1).totalElements())));
    }

    private List<AiTool> wardAndDeskTools() {
        return List.of(
                tool("inpatients_list", "Patients who are admitted now, with ward and bed", Set.of(NURSE),
                        a -> page(admissions.search(null, AdmissionStatus.ADMITTED, false, 0, max()),
                                x -> row("patientNo", x.patientNo(), "name", x.patientName(), "ward", x.ward(),
                                        "bed", x.bedNo(), "doctor", x.doctorName(), "admitted", day(x.admittedAt()),
                                        "reason", x.reason()))),
                tool("patients_checked_in_waiting", "Patients who arrived today and wait for the doctor",
                        Set.of(NURSE, RECEPTIONIST), a -> appointmentsOn(a.today(), AppointmentStatus.CHECKED_IN)),
                tool("lab_samples_to_collect", "Lab requests that still need a sample", Set.of(NURSE),
                        a -> labQueue(LabTestStatus.REQUESTED)),
                tool("patient_basic_info", "A patient's age, blood group, allergies and conditions", Set.of(NURSE), a -> {
                    var p = patients.get(patientId(a));
                    return row("patientNo", p.patientNo(), "name", p.fullName(), "age", p.age(), "gender", p.gender(),
                            "bloodGroup", p.bloodGroup(), "allergies", p.allergies(),
                            "chronicConditions", p.chronicConditions());
                }, WHICH_PATIENT),
                tool("find_patient", "Find a patient by patient number, name or phone", Set.of(RECEPTIONIST, NURSE),
                        a -> page(patients.search(need(a.text("search"), "search"), null, 0, 10), AiTools::patientRow),
                        Param.person("search", "Patient number, name or phone").must()),
                tool("available_slots", "Free appointment times of a doctor on a date", Set.of(RECEPTIONIST, ADMIN, NURSE),
                        a -> {
                            PublicDoctor d = oneDoctor(a.text("doctor"));
                            var day = doctors.availability(d.id(), a.date("date"));
                            return row("doctor", d.fullName(), "date", day.date(), "note", day.message(), "freeTimes",
                                    day.slots().stream().filter(AvailableSlot::available)
                                            .map(s -> s.start().toString()).toList(),
                                    "nextFreeDate", day.nextAvailable());
                        }, WHICH_DOCTOR, DATE),
                tool("cancelled_appointments", "Appointments cancelled on a date", Set.of(RECEPTIONIST, ADMIN),
                        a -> appointmentsOn(a.date("date"), AppointmentStatus.CANCELLED), DATE),
                tool("appointments_on_date", "All appointments on a date", Set.of(RECEPTIONIST, ADMIN, NURSE),
                        a -> appointmentsOn(a.date("date"), null), DATE),
                tool("payments_to_approve", "Cash and bank slip payments waiting for approval",
                        Set.of(ADMIN, RECEPTIONIST, ACCOUNTANT), a -> rows(paymentDesk.toApprove(),
                                p -> row("reference", p.orderId(), "payer", p.payerName(), "for", p.purpose(),
                                        "amountLkr", p.amount(), "method", p.method(), "since", day(p.createdAt())))));
    }

    private List<AiTool> pharmacyAndFinanceTools() {
        return List.of(
                tool("batches_expiring", "Medicine batches that expired or expire in the next 60 days", Set.of(PHARMACIST),
                        a -> {
                            var alerts = pharmacy.alerts();
                            return row("expired", rows(alerts.expired(), AiTools::batchRow),
                                    "expiringSoon", rows(alerts.expiringSoon(), AiTools::batchRow));
                        }),
                tool("pending_prescriptions_summary", "Prescriptions that still have to be dispensed", Set.of(PHARMACIST),
                        a -> row("new", page(records.prescriptions(null, PrescriptionStatus.PENDING, null, 0, max()),
                                        AiTools::prescriptionRow),
                                "partlyDispensed", page(records.prescriptions(null,
                                        PrescriptionStatus.PARTIALLY_DISPENSED, null, 0, max()), AiTools::prescriptionRow))),
                tool("unpaid_invoices", "Invoices that are unpaid or partly paid, and the total still owed",
                        Set.of(ACCOUNTANT, ADMIN), a -> row("totalOwedLkr", invoices.totalOutstanding(),
                                "unpaid", page(billing.search(null, InvoiceStatus.UNPAID, null, null, null, 0, max()),
                                        AiTools::invoiceRow),
                                "partlyPaid", page(billing.search(null, InvoiceStatus.PARTIALLY_PAID, null, null, null, 0,
                                        max()), AiTools::invoiceRow))),
                tool("payments_needing_action", "Refunds that are due and PayHere payments without confirmation",
                        Set.of(ACCOUNTANT, ADMIN), a -> row(
                                "refundsDue", rows(paymentDesk.refundsDue(), p -> row("reference", p.orderId(),
                                        "payer", p.payerName(), "amountLkr", p.amount(), "why", p.statusMessage())),
                                "payHereNotConfirmed", rows(paymentDesk.unconfirmed(), p -> row("reference", p.orderId(),
                                        "payer", p.payerName(), "amountLkr", p.amount(), "since", day(p.createdAt()))))),
                tool("donations_summary", "Donations received in a period, by purpose", Set.of(ACCOUNTANT, ADMIN), a -> {
                    Period p = a.period();
                    return withPeriod(p, "receivedLkr", donations.received(p.start(zone()), p.end(zone())),
                            "byPurpose", pairs(donations.receivedByPurpose(p.start(zone()), p.end(zone()))));
                }, PERIOD));
    }

    // ---------------------------------------------------------------- access helpers

    private boolean isMine(Long patientId) {
        try {
            doctorPatients.requireMineIfDoctor(patientId);
            return true;
        } catch (AccessDeniedException e) {
            return false;
        }
    }

    /** Doctors only get answers about patients they have an appointment, record, test or admission with. */
    private Long myPatient(ToolArgs a) {
        Long id = patientId(a);
        doctorPatients.requireMineIfDoctor(id);
        return id;
    }

    private Long patientId(ToolArgs a) {
        String who = a.text("patient");
        if (who == null) {
            if (a.openPatientId() == null) {
                throw new IllegalArgumentException("Which patient? Ask the user for the patient number.");
            }
            return a.openPatientId();
        }
        var found = patients.search(who, null, 0, 5).content().stream()
                .filter(p -> p.patientNo().equalsIgnoreCase(who) || p.fullName().equalsIgnoreCase(who)).toList();
        if (found.size() != 1) {
            throw new IllegalArgumentException("No single patient matches. Ask the user for the patient number.");
        }
        return found.get(0).id();
    }

    private PublicDoctor oneDoctor(String name) {
        String q = lower(need(name, "doctor")).replaceFirst("^dr\\.?\\s*", "");
        var found = doctors.publicList().stream().filter(d -> lower(d.fullName()).contains(q)).toList();
        if (found.size() != 1) {
            throw new IllegalArgumentException(found.isEmpty() ? "No doctor with that name"
                    : "Several doctors match: " + String.join(", ", found.stream().map(PublicDoctor::fullName).toList()));
        }
        return found.get(0);
    }

    // ------------------------------------------------- shaping: few rows, and only the fields an answer needs

    private Map<String, Object> appointmentsOn(LocalDate date, AppointmentStatus status) {
        return row("date", date, "appointments",
                page(appointments.search(null, null, null, status, date, date, 0, max()), AiTools::appointmentRow));
    }

    private Map<String, Object> labQueue(LabTestStatus status) {
        return page(lab.search(null, status, null, false, false, 0, max()),
                t -> row("request", t.requestNo(), "patientNo", t.patientNo(), "patient", t.patientName(),
                        "test", t.testName(), "priority", t.priority(), "requested", day(t.requestedAt())));
    }

    private static Map<String, Object> doctorRow(PublicDoctor d) {
        return row("name", d.fullName(), "specialty", d.specialization(), "department", d.departmentName(),
                "consultationFeeLkr", d.consultationFee());
    }

    private static Map<String, Object> patientRow(PatientSummary p) {
        // Reception looks people up by phone; nobody else needs it in an answer.
        return row("patientNo", p.patientNo(), "name", p.fullName(), "age", p.age(), "gender", p.gender(),
                "phone", CurrentUser.hasRole("RECEPTIONIST") ? p.phone() : null);
    }

    private static Map<String, Object> appointmentRow(AppointmentResponse a) {
        return row("date", a.date(), "time", a.startTime(), "patient", a.patientName(), "patientNo", a.patientNo(),
                "doctor", a.doctorName(), "status", a.status(), "whyCancelled", a.cancelReason());
    }

    private static Map<String, Object> resultRow(LabTestResponse t) {
        boolean done = t.status() == LabTestStatus.COMPLETED;
        return row("patientNo", t.patientNo(), "test", t.testName(), "status", t.status(), "result", t.resultValue(),
                "unit", t.unit(), "normalRange", t.normalRange(), "outsideRange", done ? t.abnormal() : null,
                "notes", t.resultNotes(), "date", day(done ? t.completedAt() : t.requestedAt()));
    }

    private static Map<String, Object> recordRow(RecordResponse r) {
        return row("date", r.visitDate(), "doctor", r.doctorName(), "complaint", r.chiefComplaint(),
                "symptoms", r.symptoms(), "diagnosis", r.diagnosis(), "treatment", r.treatment(), "notes", r.notes(),
                "followUp", r.followUpDate(), "medicines", r.prescriptions().stream().flatMap(p -> p.items().stream())
                        .map(i -> i.medicineName() + " " + i.dosage() + " " + i.frequency()).toList());
    }

    private static Map<String, Object> prescriptionRow(PrescriptionResponse p) {
        return row("prescription", p.prescriptionNo(), "patientNo", p.patientNo(), "patient", p.patientName(),
                "medicines", p.items().stream()
                        .map(i -> i.medicineName() + " x" + (i.quantity() - i.dispensedQuantity())).toList(),
                "notEnoughStock", p.items().stream()
                        .anyMatch(i -> i.stockQuantity() < i.quantity() - i.dispensedQuantity()));
    }

    private static Map<String, Object> batchRow(BatchResponse b) {
        return row("medicine", b.medicineName(), "batch", b.batchNo(), "expires", b.expiryDate(),
                "daysLeft", b.daysToExpiry(), "quantity", b.quantity());
    }

    private static Map<String, Object> invoiceRow(InvoiceSummary i) {
        return row("invoice", i.invoiceNo(), "patient", i.patientName(), "patientNo", i.patientNo(),
                "total", i.total(), "owed", i.balance(), "date", day(i.createdAt()));
    }

    private static AiTool tool(String name, String description, Set<RoleName> roles,
                               Function<ToolArgs, Object> handler, Param... params) {
        return new AiTool(name, description, roles, List.of(params), handler);
    }

    private int max() {
        return props.maxRows();
    }

    private ZoneId zone() {
        return ZoneId.of(props.timeZone());
    }

    private static LocalDate day(Instant at) {
        return at == null ? null : at.atZone(ZoneId.systemDefault()).toLocalDate();
    }

    private <T> Map<String, Object> page(PageResponse<T> p, Function<T, Object> map) {
        List<Object> list = few(p.content(), max(), map);
        return row("total", p.totalElements(), "shown", list.size(), "rows", list);
    }

    private <T> Map<String, Object> rows(List<T> all, Function<T, Object> map) {
        List<Object> list = few(all, max(), map);
        return row("total", all.size(), "shown", list.size(), "rows", list);
    }

    private static <T> List<Object> few(List<T> list, int max, Function<T, Object> map) {
        return list.stream().limit(max).map(map).toList();
    }

    private static List<Object> pairs(Collection<Object[]> rows) {
        List<Object> out = new ArrayList<>();
        for (Object[] r : rows) {
            out.add(row("name", r[0] == null ? "None" : r[0], "value", r[1]));
        }
        return out;
    }

    private static Map<String, Object> withPeriod(Period p, Object... kv) {
        Map<String, Object> m = row("from", p.from(), "to", p.to());
        m.putAll(row(kv));
        return m;
    }

    /** Leaves out empty values; dates, times and enums become text. */
    private static Map<String, Object> row(Object... kv) {
        Map<String, Object> m = new LinkedHashMap<>();
        for (int i = 0; i < kv.length; i += 2) {
            Object v = kv[i + 1];
            if (v != null && !"".equals(v)) {
                m.put((String) kv[i], v instanceof Enum<?> || v instanceof Temporal ? v.toString() : v);
            }
        }
        return m;
    }

    private static String need(String v, String name) {
        if (v == null) {
            throw new IllegalArgumentException(name + " is needed");
        }
        return v;
    }

    private static String lower(String s) {
        return s == null ? null : s.toLowerCase(Locale.ROOT);
    }
}
