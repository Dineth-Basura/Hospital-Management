import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/pickers.dart';
import 'record_widgets.dart';

class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key});

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  Patient? _patient;
  bool _mine = false;
  int _page = 0;
  late Future<PageResult<MedicalRecord>> _future;

  @override
  void initState() {
    super.initState();
    _mine = context.read<AuthState>().user!.role == Role.doctor;
    _load();
  }

  void _load() => setState(() {
        _future = context.read<Services>().emr.records(patientId: _patient?.id, mine: _mine, page: _page, size: 10);
      });

  @override
  Widget build(BuildContext context) {
    final doctor = context.read<AuthState>().user!.role == Role.doctor;
    return PageBody(children: [
      PageHeader(
        title: 'Medical Records',
        subtitle: 'Diagnoses, prescriptions and treatment history (encrypted at rest)',
        actions: [
          if (doctor)
            FilledButton.icon(
                onPressed: () => context.go('/app/consultation'),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New consultation')),
        ],
      ),
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(width: 380, child: PatientPicker(label: 'Filter by patient', onSelected: (p) {
          _patient = p;
          _page = 0;
          _load();
        })),
        if (doctor)
          FilterChip(
            label: const Text('Only my consultations'),
            selected: _mine,
            onSelected: (v) {
              _mine = v;
              _page = 0;
              _load();
            },
          ),
      ]),
      const SizedBox(height: 16),
      AsyncView<PageResult<MedicalRecord>>(
        future: _future,
        onRetry: _load,
        builder: (context, res) => res.content.isEmpty
            ? const EmptyState(message: 'No medical records found', icon: Icons.medical_information_outlined)
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, r) in res.content.indexed) RecordCard(record: r, showPatient: true, onEdited: _load).entrance(index: i),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  IconButton(
                      onPressed: _page > 0
                          ? () {
                              _page--;
                              _load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded)),
                  Text('Page ${res.page + 1} of ${res.totalPages}'),
                  IconButton(
                      onPressed: _page + 1 < res.totalPages
                          ? () {
                              _page++;
                              _load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded)),
                ]),
              ]),
      ),
    ]);
  }
}
