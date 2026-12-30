import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/csv.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pdf_documents.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/files.dart';
import '../../widgets/form_fields.dart';

/// What people gave to the hospital. Only administrators and accountants can open it.
class DonationsPage extends StatefulWidget {
  const DonationsPage({super.key});

  @override
  State<DonationsPage> createState() => _DonationsPageState();
}

class _DonationsPageState extends State<DonationsPage> {
  DateTimeRange _range = DateTimeRange(start: DateTime.now().subtract(const Duration(days: 29)), end: DateTime.now());
  String? _purpose;
  String? _status = 'SUCCESS';
  String? _method;
  List<String> _purposes = const [];
  late Future<Map<String, dynamic>> _data;

  static const _columns = ['Date', 'Donor', 'Purpose', 'Amount (LKR)', 'Method', 'Status', 'Reference', 'Approved by'];

  @override
  void initState() {
    super.initState();
    _load();
    context.read<Services>().public.donationSettings().then((s) {
      if (mounted) setState(() { _purposes = (s['purposes'] as List).cast<String>(); });
    }).catchError((_) {});
  }

  Future<Map<String, dynamic>> _fetch({bool export = false}) => context.read<Services>().donations
      .report(_range.start, _range.end, purpose: _purpose, status: _status, method: _method, export: export);

  void _load() {
    final data = _fetch();
    setState(() { _data = data; });
  }

  String get _period => '${Fmt.date(_range.start)} – ${Fmt.date(_range.end)}';

  static String _donor(Map<String, dynamic> r) =>
      r['anonymous'] == true ? 'Anonymous' : (r['donorName'] as String? ?? 'Not given');

  static List<String> _cells(Map<String, dynamic> r) => [
        Fmt.dateTime(asDate(r['paidAt'] ?? r['createdAt'])),
        _donor(r),
        '${r['purpose']}',
        asDouble(r['amount']).toStringAsFixed(2),
        Fmt.paymentMethod(r['method'] as String),
        Fmt.enumLabel(r['status'] as String),
        '${r['reference']}',
        '${r['approvedBy'] ?? ''}',
      ];

  /// Asks the server again with the export flag, so the export is written to the audit log.
  Future<void> _export(bool pdf) async {
    try {
      final r = await _fetch(export: true);
      final rows = (r['rows'] as List).cast<Map<String, dynamic>>();
      if (pdf) {
        final data = ReportData({
          'title': 'Donations',
          'metrics': [
            {'label': 'Received (LKR)', 'value': r['received']},
            {'label': 'Number of donations', 'value': r['receivedCount']},
          ],
          'chartTitle': 'By purpose (LKR)',
          'chart': r['byPurpose'],
          'columns': _columns,
          'rows': rows.map(_cells).toList(),
        });
        await PdfDocuments.download('donations', (f) => PdfDocuments.report(data, _period, f.landscape));
      } else {
        final csv = toCsv([
          [..._columns, 'Email', 'Phone', 'Message'],
          for (final x in rows) [..._cells(x), '${x['email'] ?? ''}', '${x['phone'] ?? ''}', '${x['message'] ?? ''}'],
        ]);
        await saveBytes('donations.csv', [0xEF, 0xBB, 0xBF, ...utf8.encode(csv)], 'text/csv');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(children: [
        PageHeader(title: 'Donations', subtitle: 'Gifts from the public donation page. Views and exports are logged.', actions: [
          OutlinedButton.icon(
            onPressed: () async {
              final r = await showDateRangePicker(
                  context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDateRange: _range);
              if (r != null) {
                _range = r;
                _load();
              }
            },
            icon: const Icon(Icons.date_range_rounded, size: 18),
            label: Text(_period),
          ),
          OutlinedButton.icon(
              onPressed: () => _export(false), icon: const Icon(Icons.table_view_rounded, size: 18), label: const Text('CSV')),
          FilledButton.icon(
              onPressed: () => _export(true), icon: const Icon(Icons.picture_as_pdf_rounded, size: 18), label: const Text('PDF')),
        ]),
        Wrap(spacing: 12, runSpacing: 12, children: [
          SizedBox(
            width: 210,
            child: AppDropdown<String?>(
                label: 'Purpose',
                value: _purpose,
                items: [null, ..._purposes],
                itemLabel: (v) => v ?? 'All purposes',
                onChanged: (v) {
                  _purpose = v;
                  _load();
                }),
          ),
          SizedBox(
            width: 210,
            child: AppDropdown<String?>(
                label: 'Status',
                value: _status,
                items: const [null, 'SUCCESS', 'PENDING_VERIFICATION', 'REJECTED', 'PENDING'],
                itemLabel: (v) => switch (v) { null => 'All', 'SUCCESS' => 'Received', _ => Fmt.enumLabel(v) },
                onChanged: (v) {
                  _status = v;
                  _load();
                }),
          ),
          SizedBox(
            width: 210,
            child: AppDropdown<String?>(
                label: 'Paid by',
                value: _method,
                items: const [null, 'PAYHERE', 'CASH', 'BANK_SLIP'],
                itemLabel: (v) => v == null ? 'Any method' : Fmt.paymentMethod(v),
                onChanged: (v) {
                  _method = v;
                  _load();
                }),
          ),
        ]),
        const SizedBox(height: 18),
        AsyncView<Map<String, dynamic>>(
          future: _data,
          onRetry: _load,
          builder: (context, r) {
            final rows = (r['rows'] as List).cast<Map<String, dynamic>>();
            List<MapEntry<String, double>> series(String k) =>
                (r[k] as List).map((e) => MapEntry('${e['label']}', asDouble(e['value']))).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CardGrid(minItemWidth: 220, maxColumns: 3, children: [
                StatCard(
                    label: 'Received', value: asDouble(r['received']), isMoney: true, icon: Icons.volunteer_activism_rounded,
                    color: AppColors.success, caption: '${r['receivedCount']} donation(s)'),
                StatCard(label: 'Average gift', value: asDouble(r['average']), isMoney: true, icon: Icons.functions_rounded),
                StatCard(
                    label: 'Slips to check', value: asDouble(r['waiting']), isMoney: true, icon: Icons.fact_check_rounded,
                    color: AppColors.warning, caption: '${r['waitingCount']} waiting in Payments'),
              ]),
              const SizedBox(height: 16),
              TwoPane(
                leftFlex: 1,
                rightFlex: 1,
                left: SectionCard(
                    title: 'Received per day',
                    child: SimpleBarChart(
                        data: series('byDay'),
                        money: true,
                        height: 240,
                        labelFormatter: (d) => DateTime.tryParse(d) == null ? d : Fmt.dayShort(DateTime.parse(d)))),
                right: SectionCard(title: 'By purpose', child: SimpleBarChart(data: series('byPurpose'), money: true, height: 240)),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Donations (${rows.length})',
                child: rows.isEmpty
                    ? const EmptyState(message: 'No donations match these filters', icon: Icons.volunteer_activism_outlined)
                    : Column(children: [for (final x in rows) _DonationTile(x: x, donor: _donor(x))]),
              ),
            ]);
          },
        ),
      ]);
}

class _DonationTile extends StatelessWidget {
  const _DonationTile({required this.x, required this.donor});

  final Map<String, dynamic> x;
  final String donor;

  @override
  Widget build(BuildContext context) {
    final contact = [x['email'], x['phone']].whereType<String>().where((v) => v.isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$donor · ${x['purpose']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('${Fmt.dateTime(asDate(x['paidAt'] ?? x['createdAt']))} · ${Fmt.paymentMethod(x['method'] as String)} · ${x['reference']}',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            if (contact.isNotEmpty) SelectableText(contact, style: const TextStyle(fontSize: 12.5)),
            if ((x['message'] as String? ?? '').isNotEmpty)
              Text('“${x['message']}”', style: const TextStyle(fontStyle: FontStyle.italic)),
          ]),
        ),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(Fmt.money(asDouble(x['amount'])), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          StatusChip(x['status'] as String),
        ]),
      ]),
    );
  }
}
