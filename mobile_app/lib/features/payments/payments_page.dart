import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/files.dart';
import '../../widgets/form_fields.dart';

enum _Tab { approve, refunds, unconfirmed }

/// Payments that need a person: cash and bank slips to approve, refunds to give, and PayHere payments the hospital
/// got no confirmation for. Reception approves; only accountants and administrators close refunds or confirm PayHere
/// payments by hand.
class PaymentsPage extends StatefulWidget {
  const PaymentsPage({super.key, this.tab});

  final String? tab;

  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  late _Tab _tab = _parse(widget.tab);
  late Future<(List<StaffPayment>, List<StaffPayment>, List<StaffPayment>)> _data;

  static _Tab _parse(String? t) => _Tab.values.where((x) => x.name == t).firstOrNull ?? _Tab.approve;

  bool get _finance => {Role.admin, Role.accountant}.contains(context.read<AuthState>().user!.role);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PaymentsPage old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _tab = _parse(widget.tab);
  }

  void _load() {
    final s = context.read<Services>().paymentDesk;
    setState(() { _data = (s.toApprove(), s.refundsDue(), s.unconfirmed()).wait; });
  }

  Future<void> _do(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) showSuccess(context, done);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) _load();
  }

  Future<void> _approve(StaffPayment p) async {
    final ok = await confirm(context,
        title: p.method == 'CASH' ? 'Received ${Fmt.money(p.amount)}?' : 'Approve ${Fmt.money(p.amount)}?',
        message: p.method == 'CASH'
            ? 'Confirm only when the cash from ${p.payerName} is in your hand.'
            : 'Confirm only when the slip from ${p.payerName} shows this amount paid to the hospital.',
        action: p.method == 'CASH' ? 'Cash received' : 'Approve');
    if (ok && mounted) {
      await _do(() => context.read<Services>().paymentDesk.approve(p.id), switch (p.purpose) {
        'APPOINTMENT' => 'Approved. The doctor is asked to confirm the appointment.',
        'LAB' => 'Approved. The patient can open the lab reports now.',
        'INVOICE' => 'Approved. The payment is on the invoice now.',
        'DONATION' => 'Approved. The donor can get the receipt now.',
        _ => 'Approved.',
      });
    }
  }

  /// Asks for one line of text and sends it.
  Future<void> _ask(StaffPayment p, {required String title, required String hint, required String label,
      required String submit, required Future<void> Function(String text) send, required String done, int min = 1}) async {
    final text = TextEditingController();
    final form = GlobalKey<FormState>();
    final ok = await showFormDialog(
      context: context,
      title: title,
      icon: Icons.payments_rounded,
      formKey: form,
      submitLabel: submit,
      onSubmit: () => send(text.text.trim()),
      builder: (context, _) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${p.payerName} · ${Fmt.money(p.amount)} · ${p.reference}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(hint, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 14),
          AppTextField(
              controller: text,
              label: label,
              validator: (v) => Validators.required(v, label) ?? (v!.trim().length < min ? 'Too short' : null)),
        ]),
      ),
    );
    if (ok && mounted) {
      showSuccess(context, done);
      _load();
    }
  }

  PaymentDeskService get _desk => context.read<Services>().paymentDesk;

  List<Widget> _actions(StaffPayment p) => switch (_tab) {
        _Tab.approve => [
            TextButton(
              onPressed: () => _ask(p,
                  title: 'Reject payment',
                  hint: p.purpose == 'DONATION' ? 'The donor sees this reason.' : 'The patient sees this reason and can try again.',
                  label: 'Reason',
                  submit: 'Reject',
                  send: (t) => _desk.reject(p.id, t),
                  done: 'Payment rejected'),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('Reject'),
            ),
            FilledButton.icon(
                onPressed: () => _approve(p),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(p.method == 'CASH' ? 'Cash received' : 'Approve')),
          ],
        _Tab.refunds when _finance => [
            TextButton(
              onPressed: () => _ask(p,
                  title: 'Keep this payment',
                  hint: 'Use this when the hospital does not give the money back.',
                  label: 'Why not?',
                  submit: 'Keep payment',
                  send: (t) => _desk.refund(p.id, refunded: false, note: t),
                  done: 'Closed without a refund'),
              child: const Text('No refund'),
            ),
            FilledButton.icon(
              onPressed: () => _ask(p,
                  title: 'Money given back',
                  hint: 'First give the money back (PayHere dashboard, cash or bank transfer), then record it here.',
                  label: 'How / reference',
                  submit: 'Record refund',
                  send: (t) => _desk.refund(p.id, refunded: true, note: t),
                  done: 'Refund recorded'),
              icon: const Icon(Icons.undo_rounded, size: 18),
              label: const Text('Refunded'),
            ),
          ],
        _Tab.unconfirmed => [
            OutlinedButton.icon(
              onPressed: () => _do(() async {
                final r = await _desk.check(p.id);
                if (r.status != 'SUCCESS' && r.status != 'REFUND_DUE') {
                  throw const UserMessage('PayHere has not confirmed this payment.');
                }
              }, 'PayHere confirmed the payment'),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Ask PayHere'),
            ),
            if (_finance)
              FilledButton(
                onPressed: () => _ask(p,
                    title: 'Confirm with the PayHere number',
                    hint: 'Open the payment in the PayHere dashboard, check the order ${p.reference} and the amount, then type '
                        'the PayHere payment number.',
                    label: 'PayHere payment number',
                    submit: 'Confirm payment',
                    min: 4,
                    send: (t) => _desk.confirmPayHere(p.id, t),
                    done: 'Payment confirmed'),
                child: const Text('Confirm by hand'),
              ),
          ],
        _ => const [],
      };

  static const _help = {
    _Tab.approve: 'Cash: find the code the patient shows you. Bank slips: open the slip and compare the amount.',
    _Tab.refunds: 'Paid bookings that did not happen, and double payments. An accountant or administrator closes them.',
    _Tab.unconfirmed: 'These people went to PayHere but the hospital got no confirmation. Check before asking them to pay again.',
  };

  static const _empty = {
    _Tab.approve: 'Nothing to approve. Cash and bank slip payments appear here.',
    _Tab.refunds: 'No refunds are due.',
    _Tab.unconfirmed: 'Every PayHere payment has been confirmed.',
  };

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 1200, children: [
        const PageHeader(title: 'Payments', subtitle: 'Approve cash and bank slips, give refunds, check PayHere'),
        FutureBuilder<(List<StaffPayment>, List<StaffPayment>, List<StaffPayment>)>(
          future: _data,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Card(child: SkeletonList(rows: 4));
            if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _load);
            final lists = {_Tab.approve: snap.data!.$1, _Tab.refunds: snap.data!.$2, _Tab.unconfirmed: snap.data!.$3};
            const labels = {_Tab.approve: 'To approve', _Tab.refunds: 'Refunds due', _Tab.unconfirmed: 'PayHere not confirmed'};
            final list = lists[_tab]!;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final t in _Tab.values)
                  ChoiceChip(
                    label: Text('${labels[t]}${lists[t]!.isEmpty ? '' : ' (${lists[t]!.length})'}'),
                    selected: _tab == t,
                    selectedColor: AppColors.primary,
                    labelStyle:
                        TextStyle(color: _tab == t ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600),
                    onSelected: (_) => setState(() { _tab = t; }),
                  ),
              ]),
              const SizedBox(height: 12),
              Text(_help[_tab]!, style: const TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              if (list.isEmpty)
                Card(child: EmptyState(message: _empty[_tab]!, icon: Icons.verified_rounded))
              else
                for (final (i, p) in list.indexed)
                  _PaymentRow(p: p, actions: _actions(p), onSlip: () => previewFile(context,
                      name: p.slipName ?? 'bank-slip',
                      contentType: p.slipType ?? 'application/pdf',
                      load: () => _desk.slip(p.id))).entrance(index: i),
            ]);
          },
        ),
      ]);
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.p, required this.actions, required this.onSlip});

  final StaffPayment p;
  final List<Widget> actions;
  final VoidCallback onSlip;

  @override
  Widget build(BuildContext context) {
    final slip = [
      if (p.slipBank != null) p.slipBank!,
      if (p.slipReference != null) 'ref ${p.slipReference}',
      if (p.slipDate != null) 'paid ${Fmt.date(DateTime.parse(p.slipDate!))}',
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              backgroundColor: AppColors.primaryLight,
              child: Icon(
                  switch (p.method) {
                    'CASH' => Icons.payments_rounded,
                    'BANK_SLIP' => Icons.receipt_long_rounded,
                    _ => Icons.credit_card_rounded,
                  },
                  color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                InkWell(
                  onTap: p.patientId == null ? null : () => context.go('/app/patients/${p.patientId}'),
                  child: Text(p.patientNo == null ? p.payerName : '${p.payerName} · ${p.patientNo}',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: p.patientId == null ? AppColors.textPrimary : AppColors.primary)),
                ),
                const SizedBox(height: 2),
                Text(p.description),
                const SizedBox(height: 2),
                Text('${Fmt.paymentMethod(p.method)} · ${Fmt.dateTime(p.paidAt ?? p.createdAt)}'
                    '${(p.payerPhone ?? '').isEmpty ? '' : ' · ${p.payerPhone}'}',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                if (slip.isNotEmpty)
                  Text(slip, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                if (p.status == 'REFUND_DUE' && p.statusMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(p.statusMessage!, style: const TextStyle(color: AppColors.warning, fontWeight: FontWeight.w600)),
                  ),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(Fmt.money(p.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(8)),
                    child: SelectableText(p.reference, style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                  ),
                ]),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (p.hasSlip)
                    OutlinedButton.icon(
                        onPressed: onSlip, icon: const Icon(Icons.visibility_rounded, size: 18), label: const Text('View slip')),
                  ...actions,
                ]),
              ]),
        ]),
      ),
    );
  }
}
