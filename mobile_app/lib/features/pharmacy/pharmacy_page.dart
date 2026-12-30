import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/paged_table.dart';

/// Pharmacy: prescription processing, medicine inventory, stock control and expiry monitoring.
class PharmacyPage extends StatefulWidget {
  const PharmacyPage({super.key});

  @override
  State<PharmacyPage> createState() => _PharmacyPageState();
}

class _PharmacyPageState extends State<PharmacyPage> {
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        initialIndex: queryTab(context, 4),
        child: PageBody(children: [
          const PageHeader(title: 'Pharmacy', subtitle: 'Dispense prescriptions and manage medicine stock'),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(icon: Icon(Icons.receipt_long_rounded, size: 18), text: 'Prescriptions'),
              Tab(icon: Icon(Icons.inventory_2_rounded, size: 18), text: 'Inventory'),
              Tab(icon: Icon(Icons.warning_amber_rounded, size: 18), text: 'Alerts'),
              Tab(icon: Icon(Icons.swap_vert_rounded, size: 18), text: 'Stock movements'),
            ],
          ),
          const SizedBox(height: 16),
          Builder(builder: (context) {
            final c = DefaultTabController.of(context);
            return AnimatedBuilder(
              animation: c,
              builder: (_, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: switch (c.index) {
                  0 => const _Prescriptions(key: ValueKey(0)),
                  1 => const _Inventory(key: ValueKey(1)),
                  2 => const _Alerts(key: ValueKey(2)),
                  _ => const _Movements(key: ValueKey(3)),
                },
              ),
            );
          }),
        ]),
      );
}

class _Prescriptions extends StatefulWidget {
  const _Prescriptions({super.key});

  @override
  State<_Prescriptions> createState() => _PrescriptionsState();
}

class _PrescriptionsState extends State<_Prescriptions> {
  String _q = '';
  String? _status = 'PENDING';
  int _reload = 0;

  Future<void> _dispense(Prescription rx) async {
    final ctrls = {for (final i in rx.items) i.id: TextEditingController(text: '${i.remaining}')};
    final ok = await showFormDialog(
      context: context,
      title: 'Dispense ${rx.prescriptionNo}',
      icon: Icons.medication_rounded,
      width: 720,
      submitLabel: 'Dispense',
      onSubmit: () => context.read<Services>().emr.dispense(rx.id, [
        for (final i in rx.items)
          if (i.remaining > 0) {'itemId': i.id, 'quantity': int.tryParse(ctrls[i.id]!.text.trim()) ?? 0},
      ]),
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${rx.patientName} (${rx.patientNo}) · prescribed by ${rx.doctorName}', style: const TextStyle(fontWeight: FontWeight.w700)),
        if ((rx.notes ?? '').isNotEmpty) Text('Note: ${rx.notes}', style: const TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        for (final i in rx.items)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${i.medicineName} ${i.strength ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${i.dosage} · ${i.frequency} · ${i.durationDays} days${i.instructions != null ? ' · ${i.instructions}' : ''}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  Text('Prescribed ${i.quantity} · dispensed ${i.dispensedQuantity} · in stock ${i.stockQuantity} · ${Fmt.money(i.unitPrice)}/unit',
                      style: TextStyle(fontSize: 12, color: i.stockQuantity < i.remaining ? AppColors.danger : AppColors.textSecondary)),
                ]),
              ),
              SizedBox(
                width: 110,
                child: i.remaining == 0
                    ? const StatusChip('DISPENSED')
                    : AppTextField(controller: ctrls[i.id]!, label: 'Qty now', keyboardType: TextInputType.number),
              ),
            ]),
          ),
        const Text('Stock is taken from the batch that expires first. Expired batches are never dispensed.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ]),
    );
    if (ok && mounted) {
      showSuccess(context, 'Dispensed. Pharmacy charges were added to the patient\'s billable items.');
      setState(() => _reload++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<Services>().emr;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        SearchField(hint: 'Search patient or prescription no', onChanged: (v) => setState(() { _q = v; })),
        SegmentedButton<String?>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'PENDING', label: Text('Pending')),
            ButtonSegment(value: 'PARTIALLY_DISPENSED', label: Text('Partial')),
            ButtonSegment(value: 'DISPENSED', label: Text('Dispensed')),
            ButtonSegment(value: null, label: Text('All')),
          ],
          selected: {_status},
          onSelectionChanged: (s) => setState(() { _status = s.first; }),
        ),
      ]),
      const SizedBox(height: 16),
      PagedTable<Prescription>(
        reloadKey: '$_q|$_status|$_reload',
        loader: (p, s) => service.prescriptions(q: _q, status: _status, page: p, size: s),
        emptyMessage: 'No prescriptions waiting',
        emptyIcon: Icons.receipt_long_outlined,
        columns: [
          TableCol('Prescription', (r) => Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.prescriptionNo, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(Fmt.dateTime(r.createdAt), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ])),
          TableCol('Patient', (r) => InkWell(
                onTap: () => context.go('/app/patients/${r.patientId}'),
                child: Text('${r.patientName}\n${r.patientNo}',
                    style: const TextStyle(fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w600)),
              )),
          TableCol('Doctor', (r) => Text(r.doctorName)),
          TableCol('Items', (r) => Text(r.items.map((i) => i.medicineName).join(', '), overflow: TextOverflow.ellipsis)),
          TableCol('Status', (r) => StatusChip(r.status)),
          TableCol('', (r) => r.status == 'PENDING' || r.status == 'PARTIALLY_DISPENSED'
              ? FilledButton(onPressed: () => _dispense(r), child: const Text('Dispense'))
              : const SizedBox.shrink()),
        ],
      ),
    ]);
  }
}

class _Inventory extends StatefulWidget {
  const _Inventory({super.key});

  @override
  State<_Inventory> createState() => _InventoryState();
}

class _InventoryState extends State<_Inventory> {
  String _q = '';
  bool _low = false;
  int _reload = 0;

  void _refresh() => setState(() => _reload++);

  Future<void> _edit([Medicine? m]) async {
    final form = GlobalKey<FormState>();
    final code = TextEditingController(text: m?.code);
    final name = TextEditingController(text: m?.name);
    final generic = TextEditingController(text: m?.genericName);
    final category = TextEditingController(text: m?.category);
    final formC = TextEditingController(text: m?.form);
    final strength = TextEditingController(text: m?.strength);
    final maker = TextEditingController(text: m?.manufacturer);
    final price = TextEditingController(text: m?.unitPrice.toStringAsFixed(2));
    final reorder = TextEditingController(text: '${m?.reorderLevel ?? 50}');
    var active = m?.active ?? true;
    final ok = await showFormDialog(
      context: context,
      title: m == null ? 'Add medicine' : 'Edit ${m.name}',
      icon: Icons.medication_rounded,
      formKey: form,
      width: 640,
      onSubmit: () => context.read<Services>().pharmacy.saveMedicine(m?.id, {
        'code': code.text.trim(),
        'name': name.text.trim(),
        'genericName': generic.text.trim(),
        'category': category.text.trim(),
        'form': formC.text.trim(),
        'strength': strength.text.trim(),
        'manufacturer': maker.text.trim(),
        'unitPrice': double.parse(price.text.trim()),
        'reorderLevel': int.parse(reorder.text.trim()),
        'active': active,
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          AppTextField(controller: code, label: 'Code *', validator: (v) => Validators.required(v, 'Code')),
          AppTextField(controller: name, label: 'Brand / name *', validator: (v) => Validators.required(v, 'Name')),
          AppTextField(controller: generic, label: 'Generic name'),
          AppTextField(controller: category, label: 'Category'),
          AppTextField(controller: formC, label: 'Form (tablet, syrup...)'),
          AppTextField(controller: strength, label: 'Strength (e.g. 500 mg)'),
          AppTextField(controller: maker, label: 'Manufacturer'),
          AppTextField(controller: price, label: 'Selling price per unit *', keyboardType: TextInputType.number,
              validator: (v) => Validators.money(v)),
          AppTextField(controller: reorder, label: 'Reorder level *', keyboardType: TextInputType.number,
              validator: (v) => Validators.positiveInt(v, min: 0)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active'), value: active, onChanged: (v) => setState(() { active = v; })),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Medicine saved');
      _refresh();
    }
  }

  Future<void> _receive(Medicine m) async {
    final form = GlobalKey<FormState>();
    final batch = TextEditingController();
    final qty = TextEditingController();
    final cost = TextEditingController();
    final supplier = TextEditingController();
    DateTime? expiry;
    final ok = await showFormDialog(
      context: context,
      title: 'Receive stock · ${m.display}',
      icon: Icons.add_box_rounded,
      formKey: form,
      submitLabel: 'Add to stock',
      onSubmit: () => context.read<Services>().pharmacy.receive(m.id, {
        'batchNo': batch.text.trim(),
        'expiryDate': isoDate(expiry!),
        'quantity': int.parse(qty.text.trim()),
        'costPrice': double.tryParse(cost.text.trim()),
        'supplier': supplier.text.trim(),
      }),
      builder: (context, setState) => Form(
        key: form,
        child: FormGrid(children: [
          AppTextField(controller: batch, label: 'Batch no *', validator: (v) => Validators.required(v, 'Batch no')),
          DateField(
              label: 'Expiry date *',
              value: expiry,
              firstDate: DateTime.now().add(const Duration(days: 1)),
              lastDate: DateTime(DateTime.now().year + 10),
              onChanged: (d) => setState(() { expiry = d; })),
          AppTextField(controller: qty, label: 'Quantity *', keyboardType: TextInputType.number, validator: Validators.positiveInt),
          AppTextField(controller: cost, label: 'Cost per unit', keyboardType: TextInputType.number,
              validator: (v) => Validators.money(v, required: false)),
          FullWidth(AppTextField(controller: supplier, label: 'Supplier')),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Stock received');
      _refresh();
    }
  }

  Future<void> _batches(Medicine m) async {
    final service = context.read<Services>().pharmacy;
    final batches = await service.batches(m.id);
    if (!mounted) return;
    MedicineBatch? selected;
    final change = TextEditingController();
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final ok = await showFormDialog(
      context: context,
      title: 'Batches · ${m.display}',
      icon: Icons.inventory_rounded,
      width: 720,
      formKey: form,
      submitLabel: 'Apply adjustment',
      onSubmit: () => service.adjust(m.id, {
        'batchId': selected!.id,
        'quantityChange': int.parse(change.text.trim()),
        'reason': reason.text.trim(),
      }),
      builder: (context, setState) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (batches.isEmpty) const Text('No batches received yet.'),
          for (final b in batches)
            RadioListTile<int>(
              value: b.id,
              groupValue: selected?.id,
              onChanged: (_) => setState(() { selected = b; }),
              title: Text('Batch ${b.batchNo} · ${b.quantity} of ${b.initialQuantity} left'),
              subtitle: Text('Expires ${Fmt.date(b.expiryDate)}${b.supplier != null ? ' · ${b.supplier}' : ''}'),
              secondary: b.expired
                  ? (b.quantity > 0
                      ? TextButton(
                          onPressed: () async {
                            try {
                              await service.writeOff(m.id, b.id);
                              if (context.mounted) Navigator.pop(context, true);
                            } catch (e) {
                              if (context.mounted) showError(context, e);
                            }
                          },
                          child: const Text('Write off'))
                      : const StatusChip('EXPIRED'))
                  : b.daysToExpiry <= 60
                      ? const StatusChip('EXPIRING')
                      : null,
            ),
          const Divider(),
          const SizedBox(height: 10),
          const Text('Stock adjustment (damage, count correction)', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          FormGrid(children: [
            AppTextField(
              controller: change,
              label: 'Change (+/-) *',
              keyboardType: TextInputType.number,
              validator: (v) {
                if (selected == null) return 'Select a batch above';
                final i = int.tryParse(v?.trim() ?? '');
                return i == null || i == 0 ? 'Enter a non-zero number' : null;
              },
            ),
            AppTextField(controller: reason, label: 'Reason *', validator: (v) => Validators.required(v, 'Reason')),
          ]),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, 'Stock updated');
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<Services>().pharmacy;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SearchField(hint: 'Search code, name or generic', onChanged: (v) => setState(() { _q = v; })),
          FilterChip(label: const Text('Low stock only'), selected: _low, onSelected: (v) => setState(() { _low = v; })),
        ]),
        FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add medicine')),
      ]),
      const SizedBox(height: 16),
      PagedTable<Medicine>(
        reloadKey: '$_q|$_low|$_reload',
        loader: (p, s) => service.medicines(q: _q, lowStock: _low, page: p, size: s),
        emptyMessage: 'No medicines found',
        columns: [
          TableCol('Medicine', (m) => Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.display, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('${m.code} · ${m.genericName ?? ''}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ])),
          TableCol('Category', (m) => Text(m.category ?? '-')),
          TableCol('Price', (m) => Text(Fmt.money(m.unitPrice)), numeric: true),
          TableCol('Stock', (m) => Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${m.stockQuantity}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: m.lowStock ? AppColors.danger : AppColors.textPrimary)),
                if (m.lowStock) ...[const SizedBox(width: 6), const StatusChip('LOW_STOCK')],
              ])),
          TableCol('Reorder at', (m) => Text('${m.reorderLevel}')),
          TableCol('', (m) => Row(mainAxisSize: MainAxisSize.min, children: [
                TextButton(onPressed: () => _receive(m), child: const Text('Receive')),
                IconButton(tooltip: 'Batches & adjust', onPressed: () => _batches(m), icon: const Icon(Icons.inventory_rounded)),
                IconButton(tooltip: 'Edit', onPressed: () => _edit(m), icon: const Icon(Icons.edit_rounded)),
              ])),
        ],
      ),
    ]);
  }
}

class _Alerts extends StatelessWidget {
  const _Alerts({super.key});

  @override
  Widget build(BuildContext context) => AsyncView<Map<String, dynamic>>(
        load: () => context.read<Services>().pharmacy.alerts(),
        builder: (context, a) {
          final low = (a['lowStock'] as List).map((e) => Medicine(e)).toList();
          final soon = (a['expiringSoon'] as List).map((e) => MedicineBatch(e)).toList();
          final expired = (a['expired'] as List).map((e) => MedicineBatch(e)).toList();
          Widget batchList(List<MedicineBatch> list, String empty, Color c) => list.isEmpty
              ? Text(empty, style: const TextStyle(color: AppColors.textSecondary))
              : Column(children: [
                  for (final b in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.event_busy_rounded, color: c),
                      title: Text('${b.medicineName} · batch ${b.batchNo}'),
                      subtitle: Text('${b.quantity} units · expiry ${Fmt.date(b.expiryDate)}'
                          '${b.daysToExpiry > 0 ? ' (${b.daysToExpiry} days)' : ''}'),
                    ),
                ]);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CardGrid(children: [
              StatCard(label: 'Low stock items', value: low.length, icon: Icons.inventory_2_rounded, color: AppColors.warning),
              StatCard(label: 'Expiring in 60 days', value: soon.length, icon: Icons.schedule_rounded, color: AppColors.info),
              StatCard(label: 'Expired with stock', value: expired.length, icon: Icons.dangerous_rounded, color: AppColors.danger),
            ]),
            const SizedBox(height: 16),
            TwoPane(
              leftFlex: 1,
              rightFlex: 1,
              left: SectionCard(
                title: 'Low stock',
                child: low.isEmpty
                    ? const Text('All medicines are above reorder level', style: TextStyle(color: AppColors.textSecondary))
                    : Column(children: [
                        for (final m in low)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.inventory_2_rounded, color: AppColors.warning),
                            title: Text(m.display),
                            subtitle: Text('${m.stockQuantity} left · reorder at ${m.reorderLevel}'),
                          ),
                      ]),
              ).entrance(index: 1),
              right: Column(children: [
                SectionCard(title: 'Expired (write off from Inventory → batches)', child: batchList(expired, 'No expired stock', AppColors.danger)),
                const SizedBox(height: 16),
                SectionCard(title: 'Expiring soon', child: batchList(soon, 'Nothing expiring in the next 60 days', AppColors.info)),
              ]).entrance(index: 2),
            ),
          ]);
        },
      );
}

class _Movements extends StatefulWidget {
  const _Movements({super.key});

  @override
  State<_Movements> createState() => _MovementsState();
}

class _MovementsState extends State<_Movements> {
  @override
  Widget build(BuildContext context) => PagedTable<Map<String, dynamic>>(
        loader: (p, s) => context.read<Services>().pharmacy.transactions(page: p, size: s),
        emptyMessage: 'No stock movements yet',
        columns: [
          TableCol('When', (t) => Text(Fmt.dateTime(asDate(t['at'])))),
          TableCol('Medicine', (t) => Text(t['medicineName'] as String)),
          TableCol('Batch', (t) => Text(t['batchNo'] as String? ?? '-')),
          TableCol('Type', (t) => Text(Fmt.enumLabel(t['type'] as String))),
          TableCol('Qty', (t) {
            final q = t['quantity'] as int;
            return Text(q > 0 ? '+$q' : '$q',
                style: TextStyle(fontWeight: FontWeight.w700, color: q > 0 ? AppColors.success : AppColors.danger));
          }, numeric: true),
          TableCol('Reference', (t) => Text('${t['reference'] ?? ''} ${t['note'] ?? ''}')),
          TableCol('By', (t) => Text(t['performedBy'] as String? ?? '-')),
        ],
      );
}
