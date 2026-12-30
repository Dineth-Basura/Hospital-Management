import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pdf_documents.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/paged_table.dart';
import 'lab_widgets.dart';

/// Laboratory: work queue (sample collection, result entry, reports) and the test catalogue.
class LabPage extends StatefulWidget {
  const LabPage({super.key});

  @override
  State<LabPage> createState() => _LabPageState();
}

class _LabPageState extends State<LabPage> {
  String _q = '';
  String? _status;
  int _reload = 0;
  bool _mine = false;
  bool _toReview = false;

  Role get _role => context.read<AuthState>().user!.role;

  @override
  void initState() {
    super.initState();
    final role = context.read<AuthState>().user!.role;
    _mine = role == Role.doctor;
    _status = role == Role.labStaff ? 'REQUESTED' : null;
    // Dashboard cards and notifications open the queue pre-filtered, e.g. /app/lab?status=COMPLETED.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final st = queryParam(context, 'status');
      if (st != null) setState(() { _status = st == 'ALL' ? null : st; });
      // Doctor's "results to review" (dashboard card, bell): completed tests they ordered and have not reviewed.
      if (queryParam(context, 'review') == '1') {
        setState(() {
          _toReview = true;
          _mine = _role == Role.doctor;
          _status = null;
        });
      }
    });
  }

  void _refresh() => setState(() => _reload++);

  Future<void> _details(LabTest t) async {
    if (await showLabTestDetails(context, t)) _refresh();
  }

  Future<void> _review(LabTest t) async {
    if (await showReviewDialog(context, t) != null) _refresh();
  }

  Future<void> _collect(LabTest t) async {
    final sample = TextEditingController();
    final ok = await showFormDialog(
      context: context,
      title: 'Collect sample',
      icon: Icons.bloodtype_rounded,
      submitLabel: 'Mark collected',
      onSubmit: () => context.read<Services>().lab.collect(t.id, sample.text.trim().isEmpty ? null : sample.text.trim()),
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${t.testName} for ${t.patientName} (${t.patientNo})', style: const TextStyle(fontWeight: FontWeight.w700)),
        Text('Sample type: ${t.sampleType ?? '-'}${t.clinicalNotes != null ? '\nNotes: ${t.clinicalNotes}' : ''}',
            style: const TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        AppTextField(controller: sample, label: 'Sample / tube ID (optional, generated if empty)'),
      ]),
    );
    if (ok && mounted) {
      showSuccess(context, 'Sample collected');
      _refresh();
    }
  }

  Future<void> _result(LabTest t) async {
    final form = GlobalKey<FormState>();
    final value = TextEditingController(text: t.resultValue);
    final notes = TextEditingController(text: t.resultNotes);
    var abnormal = t.abnormal;
    final ok = await showFormDialog(
      context: context,
      title: 'Enter result',
      icon: Icons.science_rounded,
      formKey: form,
      submitLabel: 'Save result',
      onSubmit: () => context.read<Services>().lab.result(t.id, {
        'resultValue': value.text.trim(),
        'resultNotes': notes.text.trim(),
        'abnormal': abnormal,
      }),
      builder: (context, setState) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${t.testName} · ${t.patientName}', style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('Reference range: ${t.normalRange ?? '-'} ${t.unit ?? ''}', style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 14),
          AppTextField(
              controller: value,
              label: 'Result value${t.unit != null && t.unit!.isNotEmpty ? ' (${t.unit})' : ''} *',
              maxLines: 3,
              validator: (v) => Validators.required(v, 'Result')),
          const SizedBox(height: 14),
          AppTextField(controller: notes, label: 'Comments', maxLines: 3),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: abnormal,
            activeThumbColor: AppColors.danger,
            title: const Text('Flag as abnormal'),
            onChanged: (v) => setState(() { abnormal = v; }),
          ),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Result saved. The ordering doctor has been notified and the patient can see it in the portal.');
      _refresh();
    }
  }

  Future<void> _cancel(LabTest t) async {
    if (!await confirm(context, title: 'Cancel test?', message: '${t.testName} for ${t.patientName}', action: 'Cancel test', danger: true)) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<Services>().lab.cancel(t.id);
      if (mounted) showSuccess(context, 'Test cancelled');
      _refresh();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = {Role.admin, Role.labStaff}.contains(_role);
    return DefaultTabController(
      length: canManage ? 2 : 1,
      initialIndex: queryTab(context, canManage ? 2 : 1),
      child: PageBody(children: [
        const PageHeader(title: 'Laboratory', subtitle: 'Test requests, sample collection, results and reports'),
        if (canManage) ...[
          const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [Tab(text: 'Work queue'), Tab(text: 'Test catalogue')]),
          const SizedBox(height: 16),
          Builder(builder: (context) {
            final c = DefaultTabController.of(context);
            return AnimatedBuilder(
              animation: c,
              builder: (_, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: c.index == 0 ? _queue() : const _Catalogue(),
              ),
            );
          }),
        ] else
          _queue(),
      ]),
    );
  }

  Widget _queue() {
    final service = context.read<Services>().lab;
    final role = _role;
    return Column(key: const ValueKey('queue'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SearchField(hint: 'Search patient, test or request no', onChanged: (v) => setState(() { _q = v; })),
        SegmentedButton<String?>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'REQUESTED', label: Text('Requested')),
            ButtonSegment(value: 'SAMPLE_COLLECTED', label: Text('Collected')),
            ButtonSegment(value: 'COMPLETED', label: Text('Completed')),
            ButtonSegment(value: null, label: Text('All')),
          ],
          selected: {_status},
          onSelectionChanged: (s) => setState(() {
            _status = s.first;
            _toReview = false;
          }),
        ),
        if (role == Role.doctor)
          FilterChip(label: const Text('My requests'), selected: _mine, onSelected: (v) => setState(() { _mine = v; })),
        if (role == Role.doctor || role == Role.admin)
          FilterChip(
            avatar: const Icon(Icons.fact_check_rounded, size: 16),
            label: const Text('To review'),
            selected: _toReview,
            onSelected: (v) => setState(() {
              _toReview = v;
              if (v) _status = null;
            }),
          ),
      ]),
      const SizedBox(height: 16),
      PagedTable<LabTest>(
        reloadKey: '$_q|$_status|$_mine|$_toReview|$_reload',
        loader: (page, size) =>
            service.tests(q: _q, status: _status, mine: _mine, unreviewed: _toReview, page: page, size: size),
        emptyMessage: _toReview ? 'No results waiting for your review' : 'No laboratory requests',
        emptyIcon: Icons.biotech_outlined,
        columns: [
          TableCol('Request', (t) => InkWell(
                onTap: () => _details(t),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.testName, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
                  Text('${t.requestNo} · ${Fmt.dateTime(t.requestedAt)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ]),
              )),
          TableCol('Patient', (t) => InkWell(
                onTap: () => context.go('/app/patients/${t.patientId}'),
                child: Text('${t.patientName}\n${t.patientNo}',
                    style: const TextStyle(fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w600)),
              )),
          TableCol('Ordered by', (t) => Text(
                t.doctorSpecialization == null ? t.doctorName : '${t.doctorName}\n${t.doctorSpecialization}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )),
          TableCol('Priority', (t) => t.priority == 'URGENT' ? const StatusChip('URGENT') : const Text('Routine')),
          // Completed tests show whether the ordering doctor has reviewed them (one chip keeps rows compact).
          TableCol('Status', (t) => Tooltip(
                message: t.status == 'COMPLETED' ? 'Completed ${Fmt.dateTime(t.completedAt)}' : '',
                child: StatusChip(t.status == 'COMPLETED' ? (t.reviewed ? 'REVIEWED' : 'TO_REVIEW') : t.status),
              )),
          TableCol('Result', (t) => t.status == 'COMPLETED'
              ? Text('${t.resultValue} ${t.unit ?? ''}${t.abnormal ? '  ⚠' : ''}',
                  style: TextStyle(color: t.abnormal ? AppColors.danger : AppColors.textPrimary, fontWeight: FontWeight.w600))
              : const Text('-')),
          TableCol('', (t) => Row(mainAxisSize: MainAxisSize.min, children: [
                if (t.status == 'REQUESTED' && {Role.admin, Role.labStaff, Role.nurse}.contains(role))
                  TextButton(onPressed: () => _collect(t), child: const Text('Collect')),
                if ((t.status == 'SAMPLE_COLLECTED' || t.status == 'COMPLETED') && {Role.admin, Role.labStaff}.contains(role))
                  TextButton(onPressed: () => _result(t), child: Text(t.status == 'COMPLETED' ? 'Edit result' : 'Enter result')),
                if (t.status == 'COMPLETED' && !t.reviewed &&
                    (role == Role.admin || (role == Role.doctor && context.read<AuthState>().user!.doctorId == t.doctorId)))
                  TextButton(onPressed: () => _review(t), child: const Text('Review')),
                IconButton(tooltip: 'Details', onPressed: () => _details(t), icon: const Icon(Icons.info_outline_rounded)),
                if (t.status == 'COMPLETED')
                  IconButton(
                    tooltip: 'Print report',
                    icon: const Icon(Icons.print_rounded),
                    onPressed: () => PdfDocuments.printDoc('lab-${t.requestNo}', (f) => PdfDocuments.labReport(t, f)),
                  ),
                if ((t.status == 'REQUESTED' || t.status == 'SAMPLE_COLLECTED') && role != Role.nurse)
                  IconButton(
                      tooltip: 'Cancel', onPressed: () => _cancel(t), icon: const Icon(Icons.close_rounded, color: AppColors.danger)),
              ])),
        ],
      ),
    ]);
  }
}

class _Catalogue extends StatefulWidget {
  const _Catalogue();

  @override
  State<_Catalogue> createState() => _CatalogueState();
}

class _CatalogueState extends State<_Catalogue> {
  late Future<List<LabTestType>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<Services>().lab.types();
  }

  Future<void> _edit([LabTestType? t]) async {
    final form = GlobalKey<FormState>();
    final code = TextEditingController(text: t?.code);
    final name = TextEditingController(text: t?.name);
    final category = TextEditingController(text: t?.category);
    final sample = TextEditingController(text: t?.sampleType);
    final range = TextEditingController(text: t?.normalRange);
    final unit = TextEditingController(text: t?.unit);
    final price = TextEditingController(text: t?.price.toStringAsFixed(2));
    final tat = TextEditingController(text: t?.turnaroundHours?.toString());
    var active = t?.active ?? true;
    final ok = await showFormDialog(
      context: context,
      title: t == null ? 'New lab test' : 'Edit ${t.name}',
      icon: Icons.science_rounded,
      formKey: form,
      onSubmit: () => context.read<Services>().lab.saveType(t?.id, {
        'code': code.text.trim(),
        'name': name.text.trim(),
        'category': category.text.trim(),
        'sampleType': sample.text.trim(),
        'normalRange': range.text.trim(),
        'unit': unit.text.trim(),
        'price': double.parse(price.text.trim()),
        'turnaroundHours': int.tryParse(tat.text.trim()),
        'active': active,
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          AppTextField(controller: code, label: 'Code *', validator: (v) => Validators.required(v, 'Code')),
          AppTextField(controller: name, label: 'Name *', validator: (v) => Validators.required(v, 'Name')),
          AppTextField(controller: category, label: 'Category'),
          AppTextField(controller: sample, label: 'Sample type'),
          AppTextField(controller: range, label: 'Normal range'),
          AppTextField(controller: unit, label: 'Unit'),
          AppTextField(controller: price, label: 'Price *', keyboardType: TextInputType.number, validator: (v) => Validators.money(v)),
          AppTextField(controller: tat, label: 'Turnaround (hours)', keyboardType: TextInputType.number),
          FullWidth(SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              value: active,
              onChanged: (v) => setState(() { active = v; }))),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Test catalogue updated');
      setState(() { _future = context.read<Services>().lab.types(); });
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
        key: const ValueKey('catalogue'),
        title: 'Test catalogue',
        trailing: FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add test')),
        child: AsyncView<List<LabTestType>>(
          future: _future,
          builder: (context, list) => Column(children: [
            for (final t in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                    backgroundColor: AppColors.primaryLight,
                    child: Text(t.code.substring(0, t.code.length.clamp(0, 3)),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary))),
                title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${t.category ?? ''} · ${t.sampleType ?? ''} · ref ${t.normalRange ?? '-'} ${t.unit ?? ''}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(Fmt.money(t.price), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  if (!t.active) const StatusChip('DISABLED'),
                  IconButton(onPressed: () => _edit(t), icon: const Icon(Icons.edit_rounded)),
                ]),
              ),
          ]),
        ),
      );
}
