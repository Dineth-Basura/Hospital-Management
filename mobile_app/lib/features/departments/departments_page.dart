import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';

class DepartmentsPage extends StatefulWidget {
  const DepartmentsPage({super.key});

  @override
  State<DepartmentsPage> createState() => _DepartmentsPageState();
}

class _DepartmentsPageState extends State<DepartmentsPage> {
  late Future<List<Department>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => setState(() { _future = context.read<Services>().departments.list(); });

  Future<void> _edit([Department? d]) async {
    final form = GlobalKey<FormState>();
    final name = TextEditingController(text: d?.name);
    final code = TextEditingController(text: d?.code);
    final desc = TextEditingController(text: d?.description);
    final loc = TextEditingController(text: d?.location);
    var active = d?.active ?? true;
    final ok = await showFormDialog(
      context: context,
      title: d == null ? 'New department' : 'Edit ${d.name}',
      icon: Icons.apartment_rounded,
      formKey: form,
      onSubmit: () => context.read<Services>().departments.save(d?.id, {
        'name': name.text.trim(),
        'code': code.text.trim(),
        'description': desc.text.trim(),
        'location': loc.text.trim(),
        'active': active,
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          AppTextField(controller: name, label: 'Name *', validator: (v) => Validators.required(v, 'Name')),
          AppTextField(controller: code, label: 'Code *', validator: (v) => Validators.required(v, 'Code')),
          FullWidth(AppTextField(controller: loc, label: 'Location')),
          FullWidth(AppTextField(controller: desc, label: 'Description', maxLines: 3)),
          FullWidth(SwitchListTile(
              contentPadding: EdgeInsets.zero, title: const Text('Active'), value: active, onChanged: (v) => setState(() { active = v; }))),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Department saved');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(children: [
        PageHeader(
          title: 'Departments',
          subtitle: 'Clinical and administrative departments',
          actions: [FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('New department'))],
        ),
        AsyncView<List<Department>>(
          future: _future,
          onRetry: _load,
          builder: (context, list) => list.isEmpty
              ? const EmptyState(message: 'No departments yet', icon: Icons.apartment_rounded)
              : CardGrid(minItemWidth: 300, children: [
                  for (final (i, d) in list.indexed)
                    Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _edit(d),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              CircleAvatar(
                                backgroundColor: AppColors.series[i % AppColors.series.length].withValues(alpha: 0.12),
                                child: Text(d.code,
                                    style: TextStyle(
                                        fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.series[i % AppColors.series.length])),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                              StatusChip(d.active ? 'ACTIVE' : 'DISABLED'),
                            ]),
                            const SizedBox(height: 12),
                            Text(d.description ?? '', style: const TextStyle(color: AppColors.textSecondary)),
                            const SizedBox(height: 8),
                            Row(children: [
                              const Icon(Icons.place_rounded, size: 16, color: AppColors.textMuted),
                              const SizedBox(width: 4),
                              Text(d.location ?? '-', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                            ]),
                          ]),
                        ),
                      ),
                    ),
                ]),
        ),
      ]);
}
