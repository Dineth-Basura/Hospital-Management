import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pdf_documents.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';

/// Which illness patients had and which medicines they were given for it. Administrators only; the server writes every
/// view and export to the audit log and the page says so.
class DispensedReportView extends StatefulWidget {
  const DispensedReportView({super.key, required this.range});

  final DateTimeRange range;

  @override
  State<DispensedReportView> createState() => _DispensedReportViewState();
}

class _DispensedReportViewState extends State<DispensedReportView> {
  String _diagnosis = '';
  String _medicine = '';
  int? _doctorId;
  int? _departmentId;
  List<Doctor> _doctors = const [];
  List<Department> _departments = const [];
  late Future<Map<String, dynamic>> _data;

  static const _columns = ['Patient', 'Illness (diagnosis)', 'Medicine', 'Qty', 'Doctor', 'Given on', 'Pharmacist'];

  @override
  void initState() {
    super.initState();
    _load();
    final s = context.read<Services>();
    (s.doctors.search(size: 100), s.departments.list()).wait.then((r) {
      if (mounted) {
        setState(() {
          _doctors = r.$1.content;
          _departments = r.$2;
        });
      }
    }).catchError((_) {});
  }

  @override
  void didUpdateWidget(DispensedReportView old) {
    super.didUpdateWidget(old);
    if (old.range != widget.range) _load();
  }

  Future<Map<String, dynamic>> _fetch({bool export = false}) => context.read<Services>().reports.dispensed(
      widget.range.start, widget.range.end,
      diagnosis: _diagnosis, medicine: _medicine, doctorId: _doctorId, departmentId: _departmentId, export: export);

  void _load() {
    final data = _fetch();
    setState(() { _data = data; });
  }

  static List<String> _cells(Map<String, dynamic> r) => [
        '${r['patientName']} (${r['patientNo']})',
        '${r['diagnosis'] ?? '-'}',
        '${r['medicine']}',
        '${r['quantity']}',
        '${r['doctorName']}',
        Fmt.dateTime(asDate(r['dispensedAt'])),
        '${r['pharmacist'] ?? '-'}',
      ];

  Future<void> _export() async {
    try {
      final r = await _fetch(export: true);
      final data = ReportData({
        'title': 'Illness and medicines',
        'metrics': [
          {'label': 'Patients', 'value': r['patients']},
          {'label': 'Medicines given', 'value': r['items']},
          {'label': 'Units given', 'value': r['quantity']},
        ],
        'chartTitle': 'Most common illnesses',
        'chart': r['topDiagnoses'],
        'columns': _columns,
        'rows': (r['rows'] as List).cast<Map<String, dynamic>>().map(_cells).toList(),
      });
      final period = '${Fmt.date(widget.range.start)} – ${Fmt.date(widget.range.end)} · confidential';
      await PdfDocuments.download('illness-medicines', (f) => PdfDocuments.report(data, period, f.landscape));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
          ),
          child: const Row(children: [
            Icon(Icons.policy_rounded, color: AppColors.warning),
            SizedBox(width: 12),
            Expanded(
              child: Text('Confidential medical information. Each time this report is opened or exported, it is written to the '
                  'audit log with your name.'),
            ),
          ]),
        ),
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SearchField(
              hint: 'Illness, e.g. fever',
              width: 220,
              onChanged: (v) {
                _diagnosis = v.trim();
                _load();
              }),
          SearchField(
              hint: 'Medicine',
              width: 220,
              onChanged: (v) {
                _medicine = v.trim();
                _load();
              }),
          SizedBox(
            width: 220,
            child: AppDropdown<int?>(
                label: 'Doctor',
                value: _doctorId,
                items: [null, for (final d in _doctors) d.id],
                itemLabel: (id) => _doctors.where((d) => d.id == id).firstOrNull?.fullName ?? 'All doctors',
                onChanged: (v) {
                  _doctorId = v;
                  _load();
                }),
          ),
          SizedBox(
            width: 220,
            child: AppDropdown<int?>(
                label: 'Department',
                value: _departmentId,
                items: [null, for (final d in _departments) d.id],
                itemLabel: (id) => _departments.where((d) => d.id == id).firstOrNull?.name ?? 'All departments',
                onChanged: (v) {
                  _departmentId = v;
                  _load();
                }),
          ),
          FilledButton.icon(
              onPressed: _export, icon: const Icon(Icons.picture_as_pdf_rounded, size: 18), label: const Text('Export PDF')),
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
                StatCard(label: 'Patients', value: asDouble(r['patients']), icon: Icons.people_alt_rounded),
                StatCard(
                    label: 'Medicines given', value: asDouble(r['items']), icon: Icons.medication_rounded, color: AppColors.success),
                StatCard(label: 'Units given', value: asDouble(r['quantity']), icon: Icons.inventory_2_rounded, color: AppColors.info),
              ]),
              const SizedBox(height: 16),
              TwoPane(
                leftFlex: 1,
                rightFlex: 1,
                left: SectionCard(title: 'Most common illnesses', child: _Ranking(series('topDiagnoses'), 'times')),
                right: SectionCard(
                    title: 'Most given medicines', child: _Ranking(series('topMedicines'), 'units', color: AppColors.success)),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Details',
                child: rows.isEmpty
                    ? const EmptyState(message: 'No medicines were given in this period with these filters')
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            dataRowMaxHeight: 64,
                            columns: [for (final c in _columns) DataColumn(label: Text(c.toUpperCase()))],
                            rows: [
                              for (final row in rows)
                                DataRow(cells: [
                                  for (final (i, c) in _cells(row).indexed)
                                    DataCell(
                                      ConstrainedBox(
                                        constraints: BoxConstraints(maxWidth: i == 1 ? 260 : 220),
                                        child: Text(c,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: i == 0
                                                ? const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)
                                                : null),
                                      ),
                                      onTap: i == 0 ? () => context.go('/app/patients/${row['patientId']}') : null,
                                    ),
                                ]),
                            ],
                          ),
                        ),
                        if (r['truncated'] == true)
                          const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: Text('Only the newest rows are shown. Choose a shorter period to see the rest.',
                                style: TextStyle(color: AppColors.textSecondary)),
                          ),
                      ]),
              ),
            ]);
          },
        ),
      ]);
}

/// Horizontal bars: diagnoses are long words, so the label gets its own line.
class _Ranking extends StatelessWidget {
  const _Ranking(this.data, this.unit, {this.color = AppColors.primary});

  final List<MapEntry<String, double>> data;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const EmptyState(message: 'Nothing in this period', icon: Icons.bar_chart_rounded);
    final top = data.map((e) => e.value).reduce((a, b) => a > b ? a : b);
    return Column(children: [
      for (final e in data)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
              const SizedBox(width: 8),
              Text('${e.value.round()} $unit', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            ]),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                  value: top == 0 ? 0 : e.value / top, minHeight: 8, color: color, backgroundColor: AppColors.background),
            ),
          ]),
        ),
    ]);
  }
}
