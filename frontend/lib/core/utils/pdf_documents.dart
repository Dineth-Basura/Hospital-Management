import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../models/models.dart';
import '../config.dart';
import 'formatters.dart';

/// Printable documents (lab reports, receipts, medical reports, management reports).
class PdfDocuments {
  PdfDocuments._();

  static const _primary = PdfColor.fromInt(0xFF0E7490);
  static const _dark = PdfColor.fromInt(0xFF0B3B4F);
  static const _muted = PdfColor.fromInt(0xFF64748B);
  static const _light = PdfColor.fromInt(0xFFE0F2F7);

  static Future<void> printDoc(String name, Future<Uint8List> Function(PdfPageFormat) build) =>
      Printing.layoutPdf(name: name, onLayout: build);

  /// Saves the PDF as a file (a browser download on the web) instead of opening the print dialog.
  static Future<void> download(String name, Future<Uint8List> Function(PdfPageFormat) build) async {
    final bytes = await build(PdfPageFormat.a4);
    await Printing.sharePdf(bytes: bytes, filename: name.endsWith('.pdf') ? name : '$name.pdf');
  }

  static pw.Widget _header(String title, String subtitle) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 12),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _primary, width: 2))),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(AppConfig.hospitalName, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _dark)),
            pw.Text('123 Hospital Road, Colombo · +94 11 234 5678', style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ]),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _primary)),
            pw.Text(subtitle, style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ]),
        ]),
      );

  static pw.Widget _kv(String k, String? v) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 110, child: pw.Text(k, style: const pw.TextStyle(color: _muted, fontSize: 10))),
          pw.Expanded(child: pw.Text(v == null || v.isEmpty ? '-' : v, style: const pw.TextStyle(fontSize: 10))),
        ]),
      );

  static pw.Widget _footer() => pw.Column(children: [
        pw.SizedBox(height: 30),
        pw.Divider(color: _light),
        pw.Text('Generated ${Fmt.dateTime(DateTime.now())} · ${AppConfig.appName} · Confidential medical information',
            style: const pw.TextStyle(fontSize: 8, color: _muted)),
      ]);

  static Future<Uint8List> labReport(LabTest t, PdfPageFormat format) {
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _header('LABORATORY REPORT', t.requestNo),
        pw.SizedBox(height: 16),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
              child: pw.Column(children: [
            _kv('Patient', t.patientName),
            _kv('Patient No', t.patientNo),
            _kv('Age / Gender', '${t.patientAge ?? '-'} / ${Fmt.enumLabel(t.patientGender)}'),
          ])),
          pw.Expanded(
              child: pw.Column(children: [
            _kv('Ordered by', t.orderedBy),
            _kv('Requested', Fmt.dateTime(t.requestedAt)),
            _kv('Sample', '${t.sampleType ?? '-'} · ${t.sampleId ?? '-'}'),
            _kv('Collected', Fmt.dateTime(t.sampleCollectedAt)),
            _kv('Reported', Fmt.dateTime(t.completedAt)),
          ])),
        ]),
        pw.SizedBox(height: 20),
        pw.TableHelper.fromTextArray(
          headerDecoration: const pw.BoxDecoration(color: _primary),
          headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 10),
          cellStyle: const pw.TextStyle(fontSize: 10),
          headers: ['Test', 'Result', 'Unit', 'Reference range', 'Flag'],
          data: [
            [t.testName, t.resultValue ?? '-', t.unit ?? '', t.normalRange ?? '', t.abnormal ? 'ABNORMAL' : 'Normal'],
          ],
        ),
        if ((t.resultNotes ?? '').isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text('Laboratory comments', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(t.resultNotes!, style: const pw.TextStyle(fontSize: 10)),
        ],
        if ((t.doctorComment ?? '').isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text("Doctor's comment", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(t.doctorComment!, style: const pw.TextStyle(fontSize: 10)),
        ],
        if ((t.clinicalNotes ?? '').isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text('Clinical note', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(t.clinicalNotes!, style: const pw.TextStyle(fontSize: 10)),
        ],
        pw.SizedBox(height: 30),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Reported by (laboratory): ${t.performedBy ?? '-'}', style: const pw.TextStyle(fontSize: 10)),
          pw.Text(t.reviewed ? 'Reviewed by ${t.reviewedBy ?? t.doctorName}' : '', style: const pw.TextStyle(fontSize: 10)),
        ]),
        _footer(),
      ]),
    ));
    return doc.save();
  }

  static Future<Uint8List> receipt(Invoice inv, PdfPageFormat format) {
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _header(inv.paidAmount > 0 ? 'INVOICE / RECEIPT' : 'INVOICE', inv.invoiceNo),
        pw.SizedBox(height: 16),
        pw.Row(children: [
          pw.Expanded(
              child: pw.Column(children: [
            _kv('Patient', inv.patientName),
            _kv('Patient No', inv.patientNo),
            _kv('Phone', inv.patientPhone),
          ])),
          pw.Expanded(
              child: pw.Column(children: [
            _kv('Invoice date', Fmt.dateTime(inv.createdAt)),
            _kv('Status', Fmt.enumLabel(inv.status)),
            _kv('Prepared by', inv.createdBy),
          ])),
        ]),
        pw.SizedBox(height: 18),
        pw.TableHelper.fromTextArray(
          headerDecoration: const pw.BoxDecoration(color: _primary),
          headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 10),
          cellStyle: const pw.TextStyle(fontSize: 10),
          cellAlignments: {2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight},
          headers: ['Category', 'Description', 'Qty', 'Unit price', 'Amount'],
          data: [
            for (final it in inv.items)
              [
                Fmt.enumLabel(it['category'] as String),
                it['description'],
                '${it['quantity']}',
                Fmt.money(asDouble(it['unitPrice'])),
                Fmt.money(asDouble(it['amount'])),
              ],
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 240,
            child: pw.Column(children: [
              _total('Subtotal', inv.subtotal),
              _total('Discount', -inv.discount),
              _total('Tax (${inv.taxPercent.toStringAsFixed(1)}%)', inv.taxAmount),
              pw.Divider(),
              _total('Total', inv.total, bold: true),
              _total('Paid', inv.paidAmount),
              _total('Balance due', inv.balance, bold: true),
            ]),
          ),
        ),
        if (inv.payments.isNotEmpty) ...[
          pw.SizedBox(height: 18),
          pw.Text('Payments received', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headers: ['Receipt', 'Date', 'Method', 'Reference', 'Amount'],
            data: [
              for (final p in inv.payments)
                [
                  p['receiptNo'],
                  Fmt.dateTime(asDate(p['paidAt'])),
                  Fmt.paymentMethod(p['method'] as String),
                  p['reference'] ?? '',
                  Fmt.money(asDouble(p['amount'])),
                ],
            ],
          ),
        ],
        pw.SizedBox(height: 24),
        pw.Text('Thank you. Get well soon!', style: pw.TextStyle(color: _primary, fontWeight: pw.FontWeight.bold)),
        _footer(),
      ]),
    ));
    return doc.save();
  }

  static Future<Uint8List> donationReceipt(PublicDonation d, PdfPageFormat format) {
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _header('DONATION RECEIPT', d.reference),
        pw.SizedBox(height: 24),
        _kv('Received from', d.donorName ?? 'Anonymous donor'),
        _kv('Purpose', d.purpose),
        _kv('Paid by', Fmt.paymentMethod(d.method)),
        _kv('Date', Fmt.dateTime(d.paidAt)),
        _kv('Reference', d.reference),
        pw.SizedBox(height: 18),
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(color: _light, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('Amount received', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.Text(Fmt.money(d.amount), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _dark)),
          ]),
        ),
        pw.SizedBox(height: 28),
        pw.Text('Thank you for supporting our patients.', style: pw.TextStyle(color: _primary, fontWeight: pw.FontWeight.bold)),
      ]),
    ));
    return doc.save();
  }

  static pw.Widget _total(String k, double v, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text(k, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : null)),
          pw.Text(Fmt.money(v), style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : null)),
        ]),
      );

  static Future<Uint8List> medicalReport(MedicalRecord r, PdfPageFormat format) {
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _header('MEDICAL REPORT', Fmt.date(r.visitDate)),
        pw.SizedBox(height: 16),
        _kv('Patient', '${r.patientName} (${r.patientNo})'),
        _kv('Consultant', r.doctorName),
        _kv('Visit date', Fmt.date(r.visitDate)),
        _kv('Vitals',
            'BP ${r.bloodPressure ?? '-'} · Pulse ${r.pulseRate ?? '-'} · Temp ${r.temperature ?? '-'} °C · Weight ${r.weightKg ?? '-'} kg'),
        pw.SizedBox(height: 12),
        _kv('Chief complaint', r.chiefComplaint),
        _kv('Symptoms', r.symptoms),
        _kv('Diagnosis', r.diagnosis),
        _kv('Treatment', r.treatment),
        _kv('Notes', r.notes),
        _kv('Follow-up', r.followUpDate),
        for (final rx in r.prescriptions) ...[
          pw.SizedBox(height: 14),
          pw.Text('Prescription ${rx.prescriptionNo}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _primary)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headers: ['Medicine', 'Dosage', 'Frequency', 'Days', 'Qty', 'Instructions'],
            data: [
              for (final i in rx.items)
                [
                  '${i.medicineName} ${i.strength ?? ''}',
                  i.dosage,
                  i.frequency,
                  '${i.durationDays}',
                  '${i.quantity}',
                  i.instructions ?? '',
                ],
            ],
          ),
        ],
        pw.SizedBox(height: 40),
        pw.Text('..............................', style: const pw.TextStyle(color: _muted)),
        pw.Text(r.doctorName, style: const pw.TextStyle(fontSize: 10)),
        _footer(),
      ]),
    ));
    return doc.save();
  }

  static Future<Uint8List> report(ReportData r, String period, PdfPageFormat format) {
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(32),
      header: (_) => _header(r.title.toUpperCase(), period),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: _muted)),
      ),
      build: (_) => [
        pw.SizedBox(height: 12),
        pw.Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in r.metrics)
            pw.Container(
              width: 160,
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(color: _light, borderRadius: pw.BorderRadius.circular(4)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(m.key, style: const pw.TextStyle(fontSize: 8, color: _muted)),
                pw.Text(_num(m.value), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
              ]),
            ),
        ]),
        pw.SizedBox(height: 14),
        pw.Text(r.chartTitle, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headers: ['Item', 'Value'],
          data: [for (final c in r.chart) [c.key, _num(c.value)]],
        ),
        pw.SizedBox(height: 14),
        if (r.rows.isNotEmpty)
          pw.TableHelper.fromTextArray(
            headerDecoration: const pw.BoxDecoration(color: _primary),
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headers: r.columns,
            data: r.rows,
          ),
      ],
    ));
    return doc.save();
  }

  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}
