import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pdf_documents.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/files.dart';
import '../../widgets/form_fields.dart';
import '../lab/lab_widgets.dart';
import 'portal_payments.dart';

// ---------------------------------------------------------------- My lab tests

/// Every lab test of the patient with its progress; completed ones can be viewed and downloaded as PDF.
class PortalLabTestsPage extends StatefulWidget {
  const PortalLabTestsPage({super.key, this.testId});

  /// The report to show first (after paying for it).
  final int? testId;

  @override
  State<PortalLabTestsPage> createState() => _PortalLabTestsPageState();
}

class _PortalLabTestsPageState extends State<PortalLabTestsPage> {
  late Future<(List<LabTest>, Map<String, dynamic>, OnlinePayment?)> _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final p = context.read<Services>().portal;
    setState(() {
      _data = () async {
        final (tests, info, due) = await (p.labTests(), p.labInfo(), p.labDue()).wait;
        final id = widget.testId;
        if (id != null) tests.sort((a, b) => (a.id == id ? 0 : 1).compareTo(b.id == id ? 0 : 1));
        final waiting = due['waiting'];
        return (tests, info, waiting == null ? null : OnlinePayment(waiting as Map<String, dynamic>));
      }();
    });
  }

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 1200, onRefresh: _load, children: [
        const PageHeader(title: 'My lab tests', subtitle: 'Tests your doctor ordered, their progress and your reports'),
        FutureBuilder<(List<LabTest>, Map<String, dynamic>, OnlinePayment?)>(
          future: _data,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Card(child: SkeletonList(rows: 4));
            if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _load);
            final (tests, info, payment) = snap.data!;
            final waiting = tests.where((t) => t.status == 'REQUESTED').toList();
            final locked = tests.where((t) => t.reportLocked).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (locked.isNotEmpty) _PayReportsCard(tests: locked, waiting: payment),
              if (waiting.isNotEmpty) _CollectionCard(info: info, count: waiting.length),
              if (tests.isEmpty)
                const Card(child: EmptyState(message: 'No lab tests yet. When a doctor orders a test, you can follow it here.', icon: Icons.science_outlined))
              else
                for (final t in tests) _LabTestCard(t: t, highlight: t.id == widget.testId),
            ]);
          },
        ),
      ]);
}

/// Completed reports waiting for payment: one payment opens them all.
class _PayReportsCard extends StatefulWidget {
  const _PayReportsCard({required this.tests, this.waiting});

  final List<LabTest> tests;

  /// A payment that PayHere or reception still has to confirm.
  final OnlinePayment? waiting;

  @override
  State<_PayReportsCard> createState() => _PayReportsCardState();
}

class _PayReportsCardState extends State<_PayReportsCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final unpaid = widget.tests.where((t) => !t.billed).toList();
    final total = unpaid.fold<double>(0, (s, t) => s + t.price);
    final atCounter = widget.tests.length - unpaid.length;
    final waiting = widget.waiting;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.lock_rounded, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text('${widget.tests.length} report(s) ready',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(unpaid.isEmpty
            ? 'These reports are on a hospital invoice. They open when the invoice is paid at the hospital.'
            : waiting != null
                ? switch (waiting.method) {
                    'CASH' => 'Pay ${Fmt.money(waiting.amount)} at reception with the code ${waiting.orderId}. Your reports open at once.',
                    'BANK_SLIP' => 'Reception is checking your bank slip. Your reports open as soon as it is approved.',
                    _ => 'We are checking your payment with PayHere. If you already paid, do not pay again.',
                  }
                : 'Pay once to see the results and download the PDF.'
                    '${atCounter > 0 ? ' $atCounter report(s) on a hospital invoice open when it is paid.' : ''}'),
        if (waiting != null) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: () => context.go('/portal/payments/${waiting.id}'),
              icon: const Icon(Icons.receipt_rounded, size: 18),
              label: const Text('See payment'),
            ),
          ),
        ] else if (unpaid.isNotEmpty) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      await payForLabReports(context);
                      if (mounted) setState(() => _busy = false);
                    },
              icon: const Icon(Icons.lock_open_rounded, size: 18),
              label: Text('Pay ${Fmt.money(total)} to view'),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Where and when to give the sample, from the hospital's settings.
class _CollectionCard extends StatelessWidget {
  const _CollectionCard({required this.info, required this.count});

  final Map<String, dynamic> info;
  final int count;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.accentLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.bloodtype_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text('$count test(s) waiting for your sample',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ]),
          const SizedBox(height: 10),
          if (info['location'] != null) _line(Icons.place_rounded, info['location'] as String),
          if (info['hours'] != null) _line(Icons.schedule_rounded, info['hours'] as String),
          if (info['instructions'] != null) _line(Icons.info_outline_rounded, info['instructions'] as String),
        ]),
      );

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}

class _LabTestCard extends StatelessWidget {
  const _LabTestCard({required this.t, this.highlight = false});

  final LabTest t;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 14),
        shape: highlight
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppColors.primary, width: 2))
            : null,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.testName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  Text('${t.requestNo} · ordered by ${t.orderedBy}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ]),
              ),
              StatusChip(t.status),
            ]),
            const SizedBox(height: 12),
            LabTimeline(test: t, showPeople: false),
            if (t.status == 'COMPLETED' && t.reportLocked)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.warning.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.lock_rounded, color: AppColors.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(t.billed
                        ? 'Your report is ready. It opens when the hospital invoice is paid.'
                        : 'Your report is ready. Pay ${Fmt.money(t.price)} to see the result and download the PDF.'),
                  ),
                ]),
              )
            else if (t.status == 'COMPLETED') ...[
              const SizedBox(height: 12),
              LabResultBox(test: t),
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.end, children: [
                OutlinedButton.icon(
                  onPressed: () => PdfDocuments.printDoc('lab-${t.requestNo}', (f) => PdfDocuments.labReport(t, f)),
                  icon: const Icon(Icons.visibility_rounded, size: 18),
                  label: const Text('View / print'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    try {
                      await PdfDocuments.download('lab-report-${t.requestNo}', (f) => PdfDocuments.labReport(t, f));
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    }
                  },
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Download PDF'),
                ),
              ]),
            ] else if (t.status == 'REQUESTED')
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Please visit the laboratory to give your sample.', style: TextStyle(color: AppColors.textSecondary)),
              )
            else if (t.status == 'SAMPLE_COLLECTED')
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Your sample is being tested. The report will appear here when it is ready.',
                    style: TextStyle(color: AppColors.textSecondary)),
              ),
          ]),
        ),
      );
}

// ---------------------------------------------------------------- My documents

/// Documents the patient uploads (referrals, old reports, scans) plus those the hospital added to their record.
class PortalDocumentsPage extends StatefulWidget {
  const PortalDocumentsPage({super.key});

  @override
  State<PortalDocumentsPage> createState() => _PortalDocumentsPageState();
}

class _PortalDocumentsPageState extends State<PortalDocumentsPage> {
  late Future<List<Map<String, dynamic>>> _docs;

  static const _types = ['Medical report', 'Lab report', 'Prescription', 'Referral letter', 'Scan / X-ray', 'Insurance', 'Other'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => setState(() { _docs = context.read<Services>().portal.documents(); });

  Future<void> _upload() async {
    final services = context.read<Services>();
    final note = TextEditingController();
    String type = _types.first;
    PickedUpload? file;
    final ok = await showFormDialog(
      context: context,
      title: 'Upload a document',
      icon: Icons.upload_file_rounded,
      submitLabel: 'Upload',
      onSubmit: () async {
        if (file == null) throw const UserMessage('Choose a file first');
        if (file!.tooLarge) throw const UserMessage('The file is larger than 10 MB');
        if (note.text.length > 255) throw const UserMessage('The note can be at most 255 characters');
        await services.portal.uploadDocument(file!.bytes, file!.name, type, note.text.trim());
      },
      builder: (context, setState) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        UploadField(file: file, onPicked: (f) => setState(() { file = f; })),
        const SizedBox(height: 14),
        AppDropdown<String>(label: 'Document type', value: type, items: _types, onChanged: (v) => setState(() { type = v ?? type; })),
        const SizedBox(height: 14),
        AppTextField(controller: note, label: 'Note for your doctor (optional)', maxLines: 2),
        const SizedBox(height: 8),
        const Text('Your file is stored encrypted. Doctors you have an appointment with are told about it and can open it.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ]),
    );
    if (ok && mounted) {
      showSuccess(context, 'Uploaded. Your doctor can see it now.');
      _load();
    }
  }

  Future<void> _view(Map<String, dynamic> d) => previewFile(context,
      name: d['originalName'] as String,
      contentType: d['contentType'] as String,
      load: () => context.read<Services>().portal.downloadDocument(d['id'] as int));

  Future<void> _download(Map<String, dynamic> d) async {
    try {
      final bytes = await context.read<Services>().portal.downloadDocument(d['id'] as int);
      await saveBytes(d['originalName'] as String, bytes, d['contentType'] as String);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete(Map<String, dynamic> d) async {
    if (!await confirm(context, title: 'Delete document?', message: d['originalName'] as String, action: 'Delete', danger: true)) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<Services>().portal.deleteDocument(d['id'] as int);
      if (mounted) showSuccess(context, 'Document deleted');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 1200, onRefresh: _load, children: [
        PageHeader(
          title: 'My documents',
          subtitle: 'Share reports, referrals and scans with your care team',
          actions: [FilledButton.icon(onPressed: _upload, icon: const Icon(Icons.upload_rounded, size: 18), label: const Text('Upload'))],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: AsyncView<List<Map<String, dynamic>>>(
              future: _docs,
              onRetry: _load,
              builder: (context, docs) => docs.isEmpty
                  ? const EmptyState(message: 'No documents yet. Upload old reports, referrals or scans so your doctor can read them before your visit.', icon: Icons.folder_open_rounded)
                  : Column(children: [
                      for (final d in docs)
                        ListTile(
                          onTap: () => _view(d),
                          leading: Icon(
                              (d['contentType'] as String).contains('pdf') ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                              color: AppColors.danger),
                          title: Text(d['originalName'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text([
                            d['category'] ?? '',
                            '${(asInt(d['sizeBytes'])! / 1024).round()} KB',
                            Fmt.date(asDate(d['uploadedAt'])),
                            d['uploadedByPatient'] == true ? 'uploaded by you' : 'added by the hospital',
                            if (d['description'] != null) d['description'],
                          ].where((x) => '$x'.isNotEmpty).join(' · ')),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(tooltip: 'Download', onPressed: () => _download(d), icon: const Icon(Icons.download_rounded)),
                            if (d['uploadedByPatient'] == true)
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => _delete(d),
                                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                              ),
                          ]),
                        ),
                    ]),
            ),
          ),
        ),
      ]);
}
