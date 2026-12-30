import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pdf_documents.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import 'dispensed_report.dart';

const _reports = [
  ('patients', 'Patients', Icons.people_alt_rounded, {Role.admin, Role.receptionist}),
  ('appointments', 'Appointments', Icons.event_rounded, {Role.admin, Role.receptionist}),
  ('revenue', 'Revenue', Icons.payments_rounded, {Role.admin, Role.accountant}),
  ('pharmacy', 'Pharmacy', Icons.medication_rounded, {Role.admin, Role.pharmacist}),
  ('laboratory', 'Laboratory', Icons.biotech_rounded, {Role.admin, Role.labStaff}),
  ('staff', 'Staff', Icons.badge_rounded, {Role.admin}),
  ('dispensed', 'Illness & medicines', Icons.vaccines_rounded, {Role.admin}),
];

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, this.type});

  /// Report to open first, e.g. from a dashboard shortcut.
  final String? type;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late String _type;
  DateTimeRange _range = DateTimeRange(start: DateTime.now().subtract(const Duration(days: 29)), end: DateTime.now());
  Future<ReportData>? _future;

  List<(String, String, IconData, Set<Role>)> get _available {
    final role = context.read<AuthState>().user!.role;
    return _reports.where((r) => r.$4.contains(role)).toList();
  }

  @override
  void initState() {
    super.initState();
    _type = _pick(widget.type);
    _load();
  }

  @override
  void didUpdateWidget(ReportsPage old) {
    super.didUpdateWidget(old);
    if (old.type != widget.type) {
      _type = _pick(widget.type);
      _load();
    }
  }

  String _pick(String? type) => _available.any((r) => r.$1 == type) ? type! : _available.first.$1;

  bool get _dispensed => _type == 'dispensed';

  // The illness report loads itself: it has its own filters and is audited.
  void _load() => setState(() {
        _future = _dispensed ? null : context.read<Services>().reports.load(_type, _range.start, _range.end);
      });

  bool get _money => _type == 'revenue' || _type == 'pharmacy';

  @override
  Widget build(BuildContext context) {
    final period = '${Fmt.date(_range.start)} – ${Fmt.date(_range.end)}';
    return PageBody(children: [
      PageHeader(
        title: 'Reports & Analytics',
        subtitle: 'Operational reports for decision making',
        actions: [
          OutlinedButton.icon(
            onPressed: () async {
              final r = await showDateRangePicker(
                  context: context, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)), initialDateRange: _range);
              if (r != null) {
                _range = r;
                _load();
              }
            },
            icon: const Icon(Icons.date_range_rounded, size: 18),
            label: Text(period),
          ),
          if (!_dispensed) FutureBuilder<ReportData>(
            future: _future,
            builder: (context, snap) => FilledButton.icon(
              onPressed: snap.hasData
                  ? () => PdfDocuments.printDoc('$_type-report', (f) => PdfDocuments.report(snap.data!, period, f))
                  : null,
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: const Text('Export PDF'),
            ),
          ),
        ],
      ),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final r in _available)
          ChoiceChip(
            avatar: Icon(r.$3, size: 18, color: _type == r.$1 ? Colors.white : AppColors.primary),
            label: Text(r.$2),
            selected: _type == r.$1,
            selectedColor: AppColors.primary,
            labelStyle: TextStyle(color: _type == r.$1 ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600),
            onSelected: (_) {
              _type = r.$1;
              _load();
            },
          ),
      ]).entrance(),
      const SizedBox(height: 20),
      if (_dispensed) DispensedReportView(range: _range) else AsyncView<ReportData>(
        future: _future,
        onRetry: _load,
        builder: (context, r) => Column(key: ValueKey('$_type$period'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardGrid(minItemWidth: 220, children: [
            for (final (i, m) in r.metrics.indexed)
              StatCard(
                label: m.key,
                value: m.value,
                icon: Icons.analytics_rounded,
                color: AppColors.series[i % AppColors.series.length],
                isMoney: _money && m.value != m.value.roundToDouble() || (_type == 'revenue'),
              ),
          ]),
          const SizedBox(height: 16),
          SectionCard(title: r.chartTitle, child: SimpleBarChart(data: r.chart, money: _money, height: 280)).entrance(index: 2),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Details',
            child: r.rows.isEmpty
                ? const EmptyState(message: 'No detail rows for this period')
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: [for (final c in r.columns) DataColumn(label: Text(c.toUpperCase()))],
                      rows: [for (final row in r.rows) DataRow(cells: [for (final c in row) DataCell(Text(c))])],
                    ),
                  ),
          ).entrance(index: 3),
        ]),
      ),
    ]);
  }
}
