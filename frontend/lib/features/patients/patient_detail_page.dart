import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/files.dart';
import '../../widgets/form_fields.dart';
import '../emr/record_widgets.dart';
import '../lab/lab_widgets.dart';
import 'patient_form.dart';

class PatientDetailPage extends StatefulWidget {
  const PatientDetailPage({super.key, required this.id, this.tab});

  final int id;

  /// Tab to open first, e.g. 'documents' from a notification.
  final String? tab;

  @override
  State<PatientDetailPage> createState() => _PatientDetailPageState();
}

class _PatientDetailPageState extends State<PatientDetailPage> {
  late Future<Patient> _patient;
  Future<Map<String, dynamic>>? _history;
  Future<List<Map<String, dynamic>>>? _documents;

  Role get _role => context.read<AuthState>().user!.role;

  bool get _clinical => {Role.admin, Role.doctor, Role.nurse}.contains(_role);

  bool get _docs => {Role.admin, Role.doctor, Role.nurse, Role.receptionist, Role.labStaff}.contains(_role);

  bool get _billing => {Role.admin, Role.accountant, Role.receptionist}.contains(_role);

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Opening another patient (e.g. from the global search) reuses this page: load the new patient.
  @override
  void didUpdateWidget(PatientDetailPage old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _load();
  }

  void _load() {
    final s = context.read<Services>().patients;
    setState(() {
      _patient = s.get(widget.id);
      if (_clinical) _history = s.history(widget.id);
      if (_docs) _documents = s.documents(widget.id);
    });
  }

  Future<void> _edit(Patient p) async {
    final saved = await showPatientForm(context, patient: p);
    if (saved != null && mounted) {
      showSuccess(context, 'Patient details updated');
      _load();
    }
  }

  Future<void> _upload() async {
    final category = TextEditingController(text: 'Report');
    final description = TextEditingController();
    PickedUpload? file;
    final ok = await showFormDialog(
      context: context,
      title: 'Upload document',
      icon: Icons.upload_file_rounded,
      submitLabel: 'Upload',
      onSubmit: () async {
        if (file == null) throw const UserMessage('Choose a file first');
        if (file!.tooLarge) throw const UserMessage('The file is larger than 10 MB');
        await context.read<Services>().patients.upload(widget.id, file!.bytes, file!.name, category.text.trim(), description.text.trim());
      },
      builder: (context, setState) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        UploadField(file: file, onPicked: (f) => setState(() { file = f; })),
        const SizedBox(height: 14),
        AppTextField(controller: category, label: 'Category (e.g. Report, Scan, Referral)'),
        const SizedBox(height: 14),
        AppTextField(controller: description, label: 'Description', maxLines: 2),
        const SizedBox(height: 8),
        const Text('Files are encrypted before they are stored on the server.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ]),
    );
    if (ok && mounted) {
      showSuccess(context, 'Document uploaded');
      _load();
    }
  }

  Future<void> _orderLab(Patient p) async {
    if (await showOrderLabDialog(context, patientId: p.id, patientName: p.fullName) && mounted) _load();
  }

  Future<void> _view(Map<String, dynamic> d) async {
    await previewFile(context,
        name: d['originalName'] as String,
        contentType: d['contentType'] as String,
        load: () => context.read<Services>().patients.download(widget.id, d['id'] as int));
    // Opening a new upload as its doctor clears the "New" mark.
    if (mounted && d['isNew'] == true) _loadDocuments();
  }

  Future<void> _download(Map<String, dynamic> d) async {
    try {
      final bytes = await context.read<Services>().patients.download(widget.id, d['id'] as int);
      await saveBytes(d['originalName'] as String, bytes, d['contentType'] as String);
      if (mounted && d['isNew'] == true) _loadDocuments();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _loadDocuments() => setState(() { _documents = context.read<Services>().patients.documents(widget.id); });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Patient>(
      future: _patient,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _load);
        final p = snap.data!;
        final tabs = <(String, Widget)>[
          ('Overview', _overview(p)),
          if (_clinical) ('Medical history', _historyTab()),
          if (_clinical) ('Lab results', _labsTab()),
          if (_docs) ('Documents', _documentsTab()),
          if (_billing) ('Billing', _billingTab(p)),
        ];
        return DefaultTabController(
          key: ValueKey('tabs-${p.id}-${tabs.length}-${widget.tab}'),
          length: tabs.length,
          initialIndex: widget.tab == 'documents' && _docs ? tabs.indexWhere((t) => t.$1 == 'Documents') : 0,
          child: PageBody(children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  onPressed: () => context.go('/app/patients'),
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('All patients')),
            ),
            const SizedBox(height: 8),
            _header(p),
            const SizedBox(height: 18),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final t in tabs) Tab(text: t.$1)],
            ),
            const SizedBox(height: 18),
            Builder(builder: (context) {
              final controller = DefaultTabController.of(context);
              return AnimatedBuilder(
                animation: controller,
                builder: (_, _) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: KeyedSubtree(key: ValueKey(controller.index), child: tabs[controller.index].$2),
                ),
              );
            }),
          ]),
        );
      },
    );
  }

  Widget _header(Patient p) {
    final role = _role;
    return Card(
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(colors: [AppColors.primaryLight, Colors.white.withValues(alpha: 0)]),
        ),
        child: Wrap(spacing: 20, runSpacing: 16, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Avatar(p.fullName, size: 64),
                const SizedBox(width: 16),
                Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.fullName, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('${p.patientNo} · ${p.age} yrs · ${Fmt.enumLabel(p.gender)}${p.bloodGroup != null ? ' · ${p.bloodGroup}' : ''}',
                      style: const TextStyle(color: AppColors.textSecondary)),
                  if ((p.allergies ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.danger.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                      child: Text('Allergies: ${p.allergies}',
                          style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700, fontSize: 12)),
                    ),
                  ],
                ])),
              ]),
              Wrap(spacing: 10, runSpacing: 10, children: [
                if ({Role.admin, Role.receptionist, Role.nurse, Role.doctor}.contains(role))
                  OutlinedButton.icon(onPressed: () => _edit(p), icon: const Icon(Icons.edit_rounded, size: 18), label: const Text('Edit')),
                if ({Role.admin, Role.receptionist, Role.nurse}.contains(role))
                  FilledButton.icon(
                      onPressed: () => context.go('/app/appointments?book=1&patientId=${p.id}'),
                      icon: const Icon(Icons.event_rounded, size: 18),
                      label: const Text('Book appointment')),
                if ({Role.admin, Role.doctor, Role.nurse, Role.receptionist}.contains(role))
                  OutlinedButton.icon(
                      onPressed: () => context.go('/app/admissions?admit=1&patientId=${p.id}'),
                      icon: const Icon(Icons.bed_rounded, size: 18),
                      label: const Text('Admit')),
                if ({Role.admin, Role.doctor}.contains(role))
                  OutlinedButton.icon(
                      onPressed: () => _orderLab(p),
                      icon: const Icon(Icons.biotech_rounded, size: 18),
                      label: const Text('Order lab test')),
                if (role == Role.doctor)
                  FilledButton.icon(
                      onPressed: () => context.go('/app/consultation?patientId=${p.id}'),
                      icon: const Icon(Icons.medical_information_rounded, size: 18),
                      label: const Text('New consultation')),
                if ({Role.admin, Role.accountant}.contains(role))
                  FilledButton.icon(
                      onPressed: () => context.go('/app/billing/new?patientId=${p.id}'),
                      icon: const Icon(Icons.receipt_rounded, size: 18),
                      label: const Text('Generate bill')),
              ]),
            ]),
      ),
    ).entrance();
  }

  Widget _overview(Patient p) => TwoPane(
        leftFlex: 1,
        rightFlex: 1,
        left: SectionCard(
          title: 'Personal information',
          child: Column(children: [
            InfoRow('Full name', p.fullName),
            InfoRow('Date of birth', Fmt.date(p.dateOfBirth)),
            InfoRow('National ID', p.nationalId),
            InfoRow('Phone', p.phone),
            InfoRow('Email', p.email),
            InfoRow('Address', p.address),
            InfoRow('Registered on', Fmt.date(p.createdAt)),
          ]),
        ),
        right: SectionCard(
          title: 'Medical & emergency',
          child: Column(children: [
            InfoRow('Blood group', p.bloodGroup),
            InfoRow('Allergies', p.allergies),
            InfoRow('Chronic conditions', p.chronicConditions),
            InfoRow('Emergency contact', p.emergencyContactName),
            InfoRow('Emergency phone', p.emergencyContactPhone),
          ]),
        ),
      );

  Widget _historyTab() => AsyncView<Map<String, dynamic>>(
        future: _history,
        onRetry: _load,
        builder: (context, h) {
          final records = (h['records'] as List).map((e) => MedicalRecord(e)).toList();
          final admissions = (h['admissions'] as List).map((e) => Admission(e)).toList();
          final appts = (h['appointments'] as List).map((e) => Appointment(e)).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionCard(
              title: 'Treatment history (${records.length})',
              child: records.isEmpty
                  ? const EmptyState(message: 'No consultations recorded yet', icon: Icons.medical_information_outlined)
                  : Column(children: [for (final (i, r) in records.indexed) RecordCard(record: r, onEdited: _load).entrance(index: i)]),
            ),
            const SizedBox(height: 16),
            TwoPane(
              leftFlex: 1,
              rightFlex: 1,
              left: SectionCard(
                title: 'Admissions',
                child: admissions.isEmpty
                    ? const Text('No admissions', style: TextStyle(color: AppColors.textSecondary))
                    : Column(children: [
                        for (final a in admissions)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.bed_rounded, color: AppColors.accent),
                            title: Text('${a.ward} · Bed ${a.bedNo}'),
                            subtitle: Text('${Fmt.date(a.admittedAt)} → ${a.dischargedAt == null ? 'present' : Fmt.date(a.dischargedAt)}'
                                '${a.dischargeSummary != null ? '\n${a.dischargeSummary}' : ''}'),
                            trailing: StatusChip(a.status),
                          ),
                      ]),
              ),
              right: SectionCard(
                title: 'Appointments',
                child: appts.isEmpty
                    ? const Text('No appointments', style: TextStyle(color: AppColors.textSecondary))
                    : Column(children: [
                        for (final a in appts.take(10))
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.event_rounded, color: AppColors.primary),
                            title: Text('${Fmt.date(a.date)} · ${Fmt.time(a.startTime)}'),
                            subtitle: Text(a.doctorName),
                            trailing: _role == Role.doctor && (a.status == 'SCHEDULED' || a.status == 'CHECKED_IN')
                                ? TextButton(
                                    onPressed: () =>
                                        context.go('/app/consultation?appointmentId=${a.id}&patientId=${a.patientId}'),
                                    child: const Text('Start'))
                                : StatusChip(a.status),
                          ),
                      ]),
              ),
            ),
          ]);
        },
      );

  Widget _labsTab() => AsyncView<Map<String, dynamic>>(
        future: _history,
        builder: (context, h) {
          final labs = (h['labTests'] as List).map((e) => LabTest(e)).toList();
          if (labs.isEmpty) return const EmptyState(message: 'No laboratory tests yet', icon: Icons.biotech_outlined);
          return Column(children: [
            for (final (i, t) in labs.indexed)
              LabResultCard(
                test: t,
                onTap: () async {
                  if (await showLabTestDetails(context, t) && mounted) _load();
                },
              ).entrance(index: i),
          ]);
        },
      );

  Widget _documentsTab() => SectionCard(
        title: 'Documents',
        trailing: FilledButton.icon(onPressed: _upload, icon: const Icon(Icons.upload_rounded, size: 18), label: const Text('Upload')),
        child: AsyncView<List<Map<String, dynamic>>>(
          future: _documents,
          onRetry: _load,
          builder: (context, docs) => docs.isEmpty
              ? const EmptyState(message: 'No documents yet. Files the patient uploads in the portal appear here.', icon: Icons.folder_open_rounded)
              : Column(children: [
                  for (final d in docs)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => _view(d),
                      leading: Icon(
                          (d['contentType'] as String).contains('pdf') ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                          color: AppColors.danger),
                      title: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(d['originalName'] as String),
                        if (d['uploadedByPatient'] == true)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                                color: AppColors.info.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                            child: const Text('Uploaded by patient',
                                style: TextStyle(color: AppColors.info, fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                        if (d['isNew'] == true) const StatusChip('NEW'),
                      ]),
                      subtitle: Text('${d['category'] ?? ''} · ${(asInt(d['sizeBytes'])! / 1024).round()} KB · '
                          '${Fmt.dateTime(asDate(d['uploadedAt']))}${d['uploadedByPatient'] == true ? '' : ' by ${d['uploadedBy'] ?? ''}'}'
                          '${(d['description'] as String? ?? '').isEmpty ? '' : '\n${d['description']}'}'),
                      trailing: IconButton(
                          tooltip: 'Download', onPressed: () => _download(d), icon: const Icon(Icons.download_rounded)),
                    ),
                ]),
        ),
      );

  /// Charges not yet invoiced and the patient's invoices, so reception and accounts see the whole picture.
  Widget _billingTab(Patient p) {
    final canCreate = {Role.admin, Role.accountant}.contains(_role);
    final billing = context.read<Services>().billing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(
        title: 'Not yet invoiced',
        trailing: canCreate
            ? FilledButton.icon(
                onPressed: () => context.go('/app/billing/new?patientId=${p.id}'),
                icon: const Icon(Icons.receipt_rounded, size: 18),
                label: const Text('Create invoice'))
            : null,
        child: AsyncView<List<ChargeLine>>(
          load: () => billing.unbilled(p.id),
          builder: (context, lines) => lines.isEmpty
              ? const Text('No completed services waiting to be billed.', style: TextStyle(color: AppColors.textSecondary))
              : Column(children: [
                  for (final l in lines)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(l.description),
                      subtitle: Text('${Fmt.enumLabel(l.category)} · ${Fmt.date(l.date)}'),
                      trailing: Text(Fmt.money(l.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                ]),
        ),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Invoices',
        child: AsyncView<PageResult<Invoice>>(
          load: () => billing.invoices(patientId: p.id, size: 20),
          builder: (context, r) => r.content.isEmpty
              ? const Text('No invoices yet.', style: TextStyle(color: AppColors.textSecondary))
              : Column(children: [
                  for (final inv in r.content)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => context.go('/app/billing/${inv.id}'),
                      leading: const Icon(Icons.receipt_long_rounded, color: AppColors.primary),
                      title: Text('${inv.invoiceNo} · ${Fmt.money(inv.total)}'),
                      subtitle: Text('${Fmt.date(inv.createdAt)} · balance ${Fmt.money(inv.balance)}'),
                      trailing: StatusChip(inv.status),
                    ),
                ]),
        ),
      ),
    ]);
  }
}
