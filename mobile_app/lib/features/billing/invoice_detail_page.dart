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

class InvoiceDetailPage extends StatefulWidget {
  const InvoiceDetailPage({super.key, required this.id});

  final int id;

  @override
  State<InvoiceDetailPage> createState() => _InvoiceDetailPageState();
}

class _InvoiceDetailPageState extends State<InvoiceDetailPage> {
  late Future<Invoice> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => setState(() { _future = context.read<Services>().billing.get(widget.id); });

  Future<void> _pay(Invoice inv) async {
    final form = GlobalKey<FormState>();
    final amount = TextEditingController(text: inv.balance.toStringAsFixed(2));
    final reference = TextEditingController();
    String method = 'CASH';
    Invoice? updated;
    final ok = await showFormDialog(
      context: context,
      title: 'Receive payment',
      icon: Icons.payments_rounded,
      formKey: form,
      submitLabel: 'Record payment',
      onSubmit: () async {
        updated = await context.read<Services>().billing.pay(inv.id, {
          'amount': double.parse(amount.text.trim()),
          'method': method,
          'reference': reference.text.trim(),
        });
      },
      builder: (context, setState) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Balance due ${Fmt.money(inv.balance)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 14),
          AppTextField(
            controller: amount,
            label: 'Amount *',
            keyboardType: TextInputType.number,
            validator: (v) {
              final err = Validators.money(v);
              if (err != null) return err;
              final d = double.parse(v!.trim());
              if (d <= 0) return 'Must be greater than zero';
              if (d > inv.balance + 0.001) return 'Cannot exceed the balance';
              return null;
            },
          ),
          const SizedBox(height: 14),
          AppDropdown<String>(
            label: 'Method',
            value: method,
            items: const ['CASH', 'CARD', 'BANK_TRANSFER', 'INSURANCE', 'MOBILE'],
            onChanged: (v) => setState(() { method = v ?? 'CASH'; }),
          ),
          const SizedBox(height: 14),
          AppTextField(controller: reference, label: 'Reference (card slip, transfer ID...)'),
        ]),
      ),
    );
    if (ok && mounted && updated != null) {
      showSuccess(context, 'Payment recorded');
      _load();
      if (await confirm(context, title: 'Print receipt?', message: 'Print the updated invoice and receipt now?', action: 'Print')) {
        PdfDocuments.printDoc('receipt-${updated!.invoiceNo}', (f) => PdfDocuments.receipt(updated!, f));
      }
    }
  }

  Future<void> _cancel(Invoice inv) async {
    if (!await confirm(context,
        title: 'Cancel invoice?',
        message: 'The charges will be released so they can be billed again.',
        action: 'Cancel invoice',
        danger: true)) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<Services>().billing.cancel(inv.id);
      if (mounted) showSuccess(context, 'Invoice cancelled');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = context.read<AuthState>().user!.role;
    return AsyncView<Invoice>(
      future: _future,
      onRetry: _load,
      builder: (context, inv) => PageBody(children: [
        TextButton.icon(
            onPressed: () => context.go('/app/billing'),
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('All invoices')),
        PageHeader(
          title: inv.invoiceNo,
          subtitle: '${inv.patientName} · ${inv.patientNo} · ${Fmt.dateTime(inv.createdAt)}',
          actions: [
            StatusChip(inv.status),
            TextButton.icon(
              onPressed: () => context.go('/app/patients/${inv.patientId}'),
              icon: const Icon(Icons.person_rounded, size: 18),
              label: const Text('Patient record'),
            ),
            OutlinedButton.icon(
              onPressed: () => PdfDocuments.printDoc('invoice-${inv.invoiceNo}', (f) => PdfDocuments.receipt(inv, f)),
              icon: const Icon(Icons.print_rounded, size: 18),
              label: Text(inv.paidAmount > 0 ? 'Print receipt' : 'Print invoice'),
            ),
            if (inv.status == 'UNPAID' && {Role.admin, Role.accountant}.contains(role))
              OutlinedButton.icon(
                onPressed: () => _cancel(inv),
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                icon: const Icon(Icons.block_rounded, size: 18),
                label: const Text('Cancel'),
              ),
            if (inv.status == 'UNPAID' || inv.status == 'PARTIALLY_PAID')
              FilledButton.icon(onPressed: () => _pay(inv), icon: const Icon(Icons.payments_rounded, size: 18), label: const Text('Receive payment')),
          ],
        ),
        TwoPane(
          left: SectionCard(
            title: 'Items',
            child: Column(children: [
              for (final it in inv.items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(it['description'] as String),
                  subtitle: Text('${Fmt.enumLabel(it['category'] as String)} · ${it['quantity']} × ${Fmt.money(asDouble(it['unitPrice']))}'),
                  trailing: Text(Fmt.money(asDouble(it['amount'])), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
            ]),
          ).entrance(),
          right: Column(children: [
            SectionCard(
              title: 'Totals',
              child: Column(children: [
                _row('Subtotal', inv.subtotal),
                _row('Discount', -inv.discount),
                _row('Tax (${inv.taxPercent.toStringAsFixed(1)}%)', inv.taxAmount),
                const Divider(height: 20),
                _row('Total', inv.total, bold: true),
                _row('Paid', inv.paidAmount, color: AppColors.success),
                _row('Balance', inv.balance, bold: true, color: inv.balance > 0 ? AppColors.danger : AppColors.success),
              ]),
            ).entrance(index: 1),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Payments',
              child: inv.payments.isEmpty
                  ? const Text('No payments yet', style: TextStyle(color: AppColors.textSecondary))
                  : Column(children: [
                      for (final p in inv.payments)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.check_circle_rounded, color: AppColors.success),
                          title: Text('${Fmt.money(asDouble(p['amount']))} · ${Fmt.paymentMethod(p['method'] as String)}'),
                          subtitle: Text('${p['receiptNo']} · ${Fmt.dateTime(asDate(p['paidAt']))} · ${p['receivedBy']}'
                              '${p['reference'] == null ? '' : ' · Ref ${p['reference']}'}'),
                        ),
                    ]),
            ).entrance(index: 2),
          ]),
        ),
      ]),
    );
  }

  Widget _row(String k, double v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(k, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
          Text(Fmt.money(v), style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color)),
        ]),
      );
}
