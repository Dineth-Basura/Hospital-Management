import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/back_history.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/pickers.dart';

class _ExtraItem {
  final description = TextEditingController();
  final qty = TextEditingController(text: '1');
  final price = TextEditingController();
  String category = 'OTHER';
}

/// Generate a bill from a patient's completed, unbilled services plus optional manual items.
class NewInvoicePage extends StatefulWidget {
  const NewInvoicePage({super.key, this.patientId});

  final int? patientId;

  @override
  State<NewInvoicePage> createState() => _NewInvoicePageState();
}

class _NewInvoicePageState extends State<NewInvoicePage> {
  Patient? _patient;
  Future<List<ChargeLine>>? _charges;
  final Set<String> _selected = {};
  List<ChargeLine> _loaded = [];
  final List<_ExtraItem> _extras = [];
  final _discount = TextEditingController(text: '0');
  final _tax = TextEditingController(text: '0');
  final _notes = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    LeaveGuard.ask = _mayLeave;
    if (widget.patientId != null) {
      context.read<Services>().patients.get(widget.patientId!).then((p) {
        if (mounted) _selectPatient(p);
      }).catchError((Object e) {
        if (mounted) showError(context, e);
      });
    }
  }

  @override
  void dispose() {
    if (LeaveGuard.ask == _mayLeave) LeaveGuard.ask = null;
    super.dispose();
  }

  Future<bool> _mayLeave() async =>
      !_saving &&
      ((_extras.isEmpty && _notes.text.trim().isEmpty) ||
          await confirm(context,
              title: 'Discard this invoice?',
              message: 'The items and notes you entered will not be saved.',
              action: 'Discard',
              danger: true));

  void _selectPatient(Patient? p) {
    setState(() {
      _patient = p;
      _selected.clear();
      _charges = p == null
          ? null
          : context.read<Services>().billing.unbilled(p.id).then((list) {
              _loaded = list;
              setState(() => _selected.addAll(list.map((c) => c.key)));
              return list;
            });
    });
  }

  double get _subtotal {
    var s = _loaded.where((c) => _selected.contains(c.key)).fold<double>(0, (a, c) => a + c.amount);
    for (final e in _extras) {
      s += (double.tryParse(e.price.text) ?? 0) * (int.tryParse(e.qty.text) ?? 0);
    }
    return s;
  }

  double get _discountValue => double.tryParse(_discount.text) ?? 0;

  double get _taxValue => ((_subtotal - _discountValue) * (double.tryParse(_tax.text) ?? 0) / 100);

  double get _total => _subtotal - _discountValue + _taxValue;

  Future<void> _create() async {
    if (_patient == null) return;
    setState(() { _saving = true; });
    try {
      final inv = await context.read<Services>().billing.create({
        'patientId': _patient!.id,
        'charges': [
          for (final c in _loaded.where((c) => _selected.contains(c.key))) {'sourceType': c.sourceType, 'sourceId': c.sourceId},
        ],
        'extraItems': [
          for (final e in _extras)
            if (e.description.text.trim().isNotEmpty)
              {
                'description': e.description.text.trim(),
                'category': e.category,
                'quantity': int.tryParse(e.qty.text) ?? 1,
                'unitPrice': double.tryParse(e.price.text) ?? 0,
              },
        ],
        'discount': _discountValue,
        'taxPercent': double.tryParse(_tax.text) ?? 0,
        'notes': _notes.text.trim(),
      });
      if (!mounted) return;
      showSuccess(context, 'Invoice ${inv.invoiceNo} generated');
      context.go('/app/billing/${inv.id}');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() { _saving = false; });
    }
  }

  static const _icons = {
    'CONSULTATION': Icons.medical_services_rounded,
    'LABORATORY': Icons.biotech_rounded,
    'PHARMACY': Icons.medication_rounded,
    'ADMISSION': Icons.bed_rounded,
    'OTHER': Icons.receipt_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return PageBody(children: [
      PageHeader(
        title: 'Generate bill',
        subtitle: 'Select completed services to include on the invoice',
        actions: [OutlinedButton(onPressed: () => context.go('/app/billing'), child: const Text('Back to billing'))],
      ),
      TwoPane(
        leftFlex: 3,
        rightFlex: 2,
        left: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionCard(
            title: 'Patient',
            child: widget.patientId != null && _patient != null
                ? ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Avatar(_patient!.fullName),
                    title: Text(_patient!.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${_patient!.patientNo} · ${_patient!.phone}'),
                  )
                : PatientPicker(onSelected: _selectPatient),
          ).entrance(),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Billable services',
            child: _charges == null
                ? const Text('Select a patient to load their unbilled services.', style: TextStyle(color: AppColors.textSecondary))
                : AsyncView<List<ChargeLine>>(
                    future: _charges,
                    builder: (context, list) => list.isEmpty
                        ? const EmptyState(
                            message: 'No unbilled services. Completed consultations, lab tests, dispensed medicines and '
                                'discharged admissions appear here.',
                            icon: Icons.task_alt_rounded)
                        : Column(children: [
                            for (final c in list)
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: _selected.contains(c.key),
                                onChanged: (v) => setState(() => v! ? _selected.add(c.key) : _selected.remove(c.key)),
                                secondary: CircleAvatar(
                                  backgroundColor: AppColors.primaryLight,
                                  child: Icon(_icons[c.category], color: AppColors.primary, size: 20),
                                ),
                                title: Text(c.description),
                                subtitle: Text('${Fmt.enumLabel(c.category)} · ${c.quantity} × ${Fmt.money(c.unitPrice)}'),
                                controlAffinity: ListTileControlAffinity.trailing,
                              ),
                          ]),
                  ),
          ).entrance(index: 1),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Other charges',
            trailing: TextButton.icon(
                onPressed: () => setState(() => _extras.add(_ExtraItem())),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add item')),
            child: Column(children: [
              if (_extras.isEmpty) const Text('Optional: add items such as dressings or ambulance service.',
                  style: TextStyle(color: AppColors.textSecondary)),
              for (final e in _extras)
                Padding(
                  key: ObjectKey(e),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Expanded(flex: 4, child: AppTextField(controller: e.description, label: 'Description', onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 8),
                    Expanded(flex: 1, child: AppTextField(controller: e.qty, label: 'Qty', keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 8),
                    Expanded(flex: 2, child: AppTextField(controller: e.price, label: 'Unit price', keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}))),
                    IconButton(onPressed: () => setState(() => _extras.remove(e)), icon: const Icon(Icons.delete_outline, color: AppColors.danger)),
                  ]),
                ),
            ]),
          ).entrance(index: 2),
        ]),
        right: SectionCard(
          title: 'Summary',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _row('Subtotal', _subtotal),
            const SizedBox(height: 10),
            AppTextField(controller: _discount, label: 'Discount (${'LKR'})', keyboardType: TextInputType.number, onChanged: (_) => setState(() {})),
            const SizedBox(height: 10),
            AppTextField(controller: _tax, label: 'Tax %', keyboardType: TextInputType.number, onChanged: (_) => setState(() {})),
            const SizedBox(height: 10),
            _row('Tax', _taxValue),
            const Divider(height: 24),
            TweenAnimationBuilder<double>(
              tween: Tween(end: _total),
              duration: const Duration(milliseconds: 300),
              builder: (_, v, _) => _row('Total', v, big: true),
            ),
            const SizedBox(height: 14),
            AppTextField(controller: _notes, label: 'Notes', maxLines: 2),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _patient == null || _saving || _subtotal <= 0 ? null : _create,
              icon: _saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.receipt_long_rounded),
              label: const Text('Generate invoice'),
            ),
          ]),
        ).entrance(index: 3),
      ),
    ]);
  }

  Widget _row(String label, double v, {bool big = false}) => Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: big ? 18 : 14, fontWeight: big ? FontWeight.w800 : FontWeight.w500))),
        Text(Fmt.money(v), style: TextStyle(fontSize: big ? 20 : 14, fontWeight: big ? FontWeight.w800 : FontWeight.w600,
            color: big ? AppColors.primary : null)),
      ]);
}
