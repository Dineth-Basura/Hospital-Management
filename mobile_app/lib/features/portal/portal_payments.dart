import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/pay_choice.dart';

/// Asks how to pay and starts the payment. Returns the payment, or null when the patient closed the dialog.
/// PayHere payments leave the app for PayHere's page; cash and bank slip payments open their own status page.
Future<OnlinePayment?> _payDialog(
  BuildContext context, {
  required String title,
  required String what,
  required double amount,
  String payHereNext = '',
  required String cashNext,
  String slipNext = '',
  required Future<OnlinePayment> Function(PayMethod method) pay,
  Future<OnlinePayment> Function(SlipInput slip)? paySlip,
  List<PayMethod> methods = PayMethod.values,
}) async {
  final PaymentSettings settings;
  try {
    settings = await context.read<Services>().portal.paymentSettings();
  } catch (e) {
    if (context.mounted) showError(context, e);
    return null;
  }
  if (!context.mounted) return null;
  var method = settings.payHereReady && methods.contains(PayMethod.payHere) ? PayMethod.payHere : PayMethod.cash;
  final slip = SlipInput();
  OnlinePayment? started;
  final ok = await showFormDialog(
    context: context,
    title: title,
    icon: Icons.payments_rounded,
    submitLabel: 'Continue',
    onSubmit: () async {
      if (method == PayMethod.bankSlip) slip.validFile();
      started = method == PayMethod.bankSlip ? await paySlip!(slip) : await pay(method);
    },
    builder: (context, setState) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AmountRow(what, amount),
      PayMethodPicker(
        methods: methods,
        selected: method,
        payHereReady: settings.payHereReady,
        sandbox: settings.sandbox,
        onChanged: (m) => setState(() { method = m; }),
      ),
      if (method == PayMethod.bankSlip) ...[
        const SizedBox(height: 4),
        SlipForm(slip: slip, bankDetails: settings.bankDetails, onChanged: () => setState(() {})),
      ],
      const SizedBox(height: 8),
      NextStep(switch (method) {
        PayMethod.payHere => payHereNext.replaceAll('{minutes}', '${settings.holdMinutes}'),
        PayMethod.cash => cashNext.replaceAll('{hours}', '${settings.cashHoldHours}'),
        PayMethod.bankSlip => slipNext,
      }),
    ]),
  );
  final p = started;
  if (!ok || p == null || !context.mounted) return null;
  if (p.isPayHere) {
    await openCheckout(context, p.checkoutUrl, resultPage: '/portal/payments/${p.id}');
  } else {
    context.go('/portal/payments/${p.id}');
  }
  return p;
}

/// Shown right after an online booking: the time is held while the patient pays the consultation fee.
Future<void> showBookingPaymentStep(BuildContext context, Appointment a) async {
  final portal = context.read<Services>().portal;
  await _payDialog(
    context,
    title: 'Pay to book your time',
    what: '${a.doctorName}, ${Fmt.date(a.date)} at ${Fmt.time(a.startTime)}',
    amount: a.fee,
    payHereNext: 'you pay on PayHere and come back here. Your time is kept for {minutes} minutes. '
        'Then the doctor confirms the appointment.',
    cashNext: 'you get a code. Pay at reception within {hours} hours and before your visit, then the doctor confirms the '
        'appointment.',
    slipNext: 'reception checks your slip. Your time is kept while they check. Then the doctor confirms the appointment.',
    pay: (m) => portal.payAppointment(a.id, method: m.apiName),
    paySlip: (s) => portal.payAppointmentBySlip(a.id, s.file!.bytes, s.file!.name, s.details),
  );
}

/// Pays for all completed lab reports that are not paid yet.
Future<void> payForLabReports(BuildContext context) async {
  final portal = context.read<Services>().portal;
  final Map<String, dynamic> due;
  try {
    due = await portal.labDue();
  } catch (e) {
    if (context.mounted) showError(context, e);
    return;
  }
  if (!context.mounted) return;
  final count = asInt(due['count']) ?? 0;
  if (count == 0) {
    showSuccess(context, 'There is nothing to pay. Your reports are open.');
    return;
  }
  await _payDialog(
    context,
    title: 'Pay to open your reports',
    what: count == 1 ? '1 lab report' : '$count lab reports',
    amount: asDouble(due['amount']),
    payHereNext: 'you pay on PayHere and come back here. Your reports open by themselves.',
    cashNext: 'you get a code. Pay at reception and your reports open at once.',
    slipNext: 'reception checks your slip, then your reports open.',
    pay: (m) => portal.payLab(method: m.apiName),
    paySlip: (s) => portal.payLabBySlip(s.file!.bytes, s.file!.name, s.details),
  );
}

/// "Pay at reception" for what is still owed on a hospital invoice.
Future<void> payInvoiceInCash(BuildContext context, Invoice inv) async {
  final portal = context.read<Services>().portal;
  await _payDialog(
    context,
    title: 'Pay this invoice',
    what: 'Invoice ${inv.invoiceNo}',
    amount: inv.balance,
    methods: const [PayMethod.cash],
    cashNext: 'you get a code. Pay at reception and the invoice is marked as paid when they approve it.',
    pay: (_) => portal.payInvoiceInCash(inv.id),
  );
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(label, style: const TextStyle(color: AppColors.textSecondary))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

// ---------------------------------------------------------------- My payments

class PortalPaymentsPage extends StatefulWidget {
  const PortalPaymentsPage({super.key});

  @override
  State<PortalPaymentsPage> createState() => _PortalPaymentsPageState();
}

class _PortalPaymentsPageState extends State<PortalPaymentsPage> {
  late Future<List<OnlinePayment>> _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => setState(() { _data = context.read<Services>().portal.payments(); });

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 1000, onRefresh: _load, children: [
        const PageHeader(title: 'Payments', subtitle: 'What you paid for appointments, lab reports and invoices'),
        const PaymentsTabs(invoices: false),
        FutureBuilder<List<OnlinePayment>>(
          future: _data,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Card(child: SkeletonList(rows: 4));
            if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _load);
            // A payment nobody finished is only noise once its time has run out.
            final list = snap.data!.where((p) => p.status != 'EXPIRED' || p.checkoutOpened || !p.isPayHere).toList();
            if (list.isEmpty) {
              return const Card(
                  child: EmptyState(
                      message: 'No payments yet. When you book an appointment or a lab report is ready, you pay here.',
                      icon: Icons.payments_outlined));
            }
            return Column(children: [for (final p in list) _PaymentCard(p: p)]);
          },
        ),
      ]);
}

/// Payments and invoices are two views of the same thing, so they share one place in the menu.
class PaymentsTabs extends StatelessWidget {
  const PaymentsTabs({super.key, required this.invoices});

  final bool invoices;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Payments'), icon: Icon(Icons.payments_rounded)),
              ButtonSegment(value: true, label: Text('Invoices'), icon: Icon(Icons.receipt_long_rounded)),
            ],
            selected: {invoices},
            onSelectionChanged: (v) => context.go(v.first ? '/portal/invoices' : '/portal/payments'),
          ),
        ),
      );
}

IconData _purposeIcon(OnlinePayment p) => p.isAppointment
    ? Icons.event_available_rounded
    : p.isInvoice
        ? Icons.receipt_long_rounded
        : Icons.biotech_rounded;

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.p});

  final OnlinePayment p;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.go('/portal/payments/${p.id}?view=1'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(
                backgroundColor: AppColors.primaryLight,
                child: Icon(_purposeIcon(p), color: AppColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('${Fmt.paymentMethod(p.method)} · ${p.orderId} · ${Fmt.dateTime(p.paidAt ?? p.createdAt)}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(Fmt.money(p.amount), style: const TextStyle(fontWeight: FontWeight.w800)),
                    StatusChip(p.status),
                  ]),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ]),
          ),
        ),
      );
}

// ---------------------------------------------------------------- one payment (PayHere returns here)

/// Shows a payment and follows it until it is settled. The server only marks a payment as paid when PayHere or
/// hospital staff confirm it, never because the person came back from PayHere. When a lab payment is confirmed the reports open
/// by themselves.
class PortalPaymentPage extends StatefulWidget {
  const PortalPaymentPage({super.key, required this.id, this.cancelled = false, this.viewOnly = false});

  final int id;
  final bool cancelled;

  /// Opened from the list of payments: do not jump to the reports.
  final bool viewOnly;

  @override
  State<PortalPaymentPage> createState() => _PortalPaymentPageState();
}

class _PortalPaymentPageState extends State<PortalPaymentPage> {
  OnlinePayment? _p;
  Object? _error;
  Timer? _timer;
  Timer? _open;
  int _polls = 0;
  bool _busy = false;

  static const _maxPolls = 60;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  // The same page is reused when another payment is opened.
  @override
  void didUpdateWidget(PortalPaymentPage old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _p = null;
      _polls = 0;
      _open?.cancel();
      _open = null;
      _refresh();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _open?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final id = widget.id;
    try {
      final p = await context.read<Services>().portal.payment(id);
      if (!mounted || id != widget.id) return;
      setState(() { _p = p; _error = null; });
      _timer?.cancel();
      _timer = null;
      if (_polls < _maxPolls && ((p.pending && !widget.cancelled) || p.waitingForStaff)) {
        _polls++;
        // PayHere answers within seconds; staff take longer.
        _timer = Timer(Duration(seconds: p.pending ? 3 : 10), _refresh);
      } else if (p.paid && p.isLab && !widget.viewOnly && _open == null) {
        _open = Timer(const Duration(milliseconds: 1800), () {
          if (mounted) _openReports(p);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _openReports(OnlinePayment p) =>
      context.go('/portal/lab-results${p.labTestIds.isEmpty ? '' : '?test=${p.labTestIds.first}'}');

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Pays again, with a free choice of how to pay.
  Future<void> _retry() => _run(() async {
        final p = _p!;
        if (p.isInvoice) {
          final inv = await context.read<Services>().portal.invoice(p.invoiceId!);
          if (!mounted) return;
          if (inv.balance <= 0 || inv.status == 'CANCELLED') throw const UserMessage('This invoice does not need a payment any more.');
          return payInvoiceInCash(context, inv);
        }
        if (!p.isAppointment) return payForLabReports(context);
        final mine = await context.read<Services>().portal.appointments();
        if (!mounted) return;
        final a = mine.where((x) => x.id == p.appointmentId && x.status == 'PENDING_PAYMENT').firstOrNull;
        if (a == null) throw const UserMessage('This time is no longer kept for you. Please book again.');
        await showBookingPaymentStep(context, a);
      });

  Future<void> _pay(OnlinePayment p) async {
    await openCheckout(context, p.checkoutUrl, resultPage: '/portal/payments/${p.id}');
    if (!mounted) return;
    _polls = 0;
    await _refresh();
  }

  Future<void> _simulate() => _run(() async {
        final p = await context.read<Services>().portal.simulatePayment(widget.id);
        if (mounted) setState(() => _p = p);
        if (mounted) await _refresh();
      });

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final canRetry = p != null && (p.pending || const {'FAILED', 'CANCELED', 'REJECTED'}.contains(p.status));
    return PageBody(maxWidth: 720, onRefresh: _refresh, children: [
      PageHeader(title: 'Payment', subtitle: p?.orderId ?? 'Loading…', actions: [
        TextButton.icon(
          onPressed: () => context.go('/portal/payments'),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('All payments'),
        ),
      ]),
      if (_error != null && p == null)
        ErrorState(error: _error!, onRetry: _refresh)
      else if (p == null)
        const Card(child: SkeletonList(rows: 3))
      else
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Outcome(p: p, cancelled: widget.cancelled, checking: p.pending && _timer != null, opening: _open != null),
              if (p.method == 'CASH' && p.waitingForStaff) ...[
                const SizedBox(height: 16),
                CashCode(code: p.orderId, amount: p.amount),
              ],
              const SizedBox(height: 20),
              _SummaryRow('For', p.description),
              _SummaryRow('Amount', Fmt.money(p.amount)),
              _SummaryRow('Paid by', Fmt.paymentMethod(p.method)),
              _SummaryRow('Reference', p.orderId),
              if (p.payherePaymentId != null) _SummaryRow('PayHere ref.', p.payherePaymentId!),
              if (p.paidAt != null) _SummaryRow('Paid', Fmt.dateTime(p.paidAt)),
              if ((p.pending || (p.waitingForStaff && p.method == 'CASH')) && p.expiresAt != null && p.isAppointment)
                _SummaryRow('Pay before', Fmt.dateTime(p.expiresAt)),
              const SizedBox(height: 20),
              Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.end, children: [
                if (p.paid)
                  FilledButton.icon(
                    onPressed: () => p.isAppointment
                        ? context.go('/portal/appointments')
                        : p.isInvoice
                            ? context.go('/portal/invoices')
                            : _openReports(p),
                    icon: Icon(_purposeIcon(p), size: 18),
                    label: Text(p.isAppointment
                        ? 'View my appointments'
                        : p.isInvoice
                            ? 'View my invoices'
                            : 'Open my reports'),
                  ),
                if ((p.pending || p.waitingForStaff) && !_busy) OutlinedButton.icon(
                  onPressed: () {
                    _polls = 0;
                    _refresh();
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Check again'),
                ),
                if (p.simulateAvailable)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _simulate,
                    icon: const Icon(Icons.science_rounded, size: 18),
                    label: const Text('Simulate sandbox payment'),
                  ),
                if (p.pending && p.checkoutUrl != null)
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _pay(p),
                    icon: const Icon(Icons.lock_rounded, size: 18),
                    label: Text('Pay ${Fmt.money(p.amount)}'),
                  )
                else if (canRetry)
                  FilledButton.icon(
                    onPressed: _busy ? null : _retry,
                    icon: const Icon(Icons.payments_rounded, size: 18),
                    label: const Text('Try again'),
                  ),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome({required this.p, required this.cancelled, required this.checking, required this.opening});

  final OnlinePayment p;
  final bool cancelled;
  final bool checking;
  final bool opening;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String title, String text) = switch (p.status) {
      'SUCCESS' => (
          Icons.check_circle_rounded,
          AppColors.success,
          'Payment received',
          p.isAppointment
              ? 'The doctor has been asked to confirm your appointment. We tell you here as soon as they answer.'
              : p.isInvoice
                  ? 'Your invoice is updated. Thank you.'
                  : opening
                  ? 'Opening your reports…'
                  : 'Your lab reports are open. You can read and download them now.'
        ),
      'PENDING' when cancelled => (
          Icons.info_rounded,
          AppColors.warning,
          'Payment not completed',
          p.isAppointment
              ? 'You left PayHere without paying. You can try again while your time is still kept.'
              : 'You left PayHere without paying. You can try again at any time.'
        ),
      'PENDING' when !p.checkoutOpened => (
          Icons.payments_rounded,
          AppColors.info,
          'Ready to pay',
          'Press Pay to continue on PayHere.'
        ),
      'PENDING' => (
          Icons.hourglass_top_rounded,
          AppColors.info,
          checking ? 'Checking your payment…' : 'PayHere has not confirmed yet',
          checking
              ? 'This page updates by itself as soon as PayHere confirms.'
              : 'If PayHere already took your money, do not pay again. Show the PayHere receipt at reception and the '
                  'hospital will confirm it for you.'
        ),
      'PENDING_VERIFICATION' when p.method == 'CASH' => (
          Icons.storefront_rounded,
          AppColors.info,
          'Waiting for you to pay at reception',
          p.isAppointment
              ? 'Once you have paid, the doctor is asked to confirm your appointment.'
              : p.isInvoice
                  ? 'Your invoice is marked as paid as soon as reception has approved the payment.'
                  : 'Your reports open as soon as you have paid.'
        ),
      'PENDING_VERIFICATION' => (
          Icons.fact_check_rounded,
          AppColors.info,
          'We are checking your bank slip',
          p.isAppointment
              ? 'Your time is kept. After the check the doctor is asked to confirm your appointment.'
              : 'Your reports open as soon as reception has approved the slip.'
        ),
      'REJECTED' => (
          Icons.error_rounded,
          AppColors.danger,
          'Payment not approved',
          '${p.statusMessage ?? 'Reception could not approve this payment.'} You can try again.'
        ),
      'REFUND_DUE' => (
          Icons.undo_rounded,
          AppColors.warning,
          'Refund due',
          p.statusMessage ?? 'The hospital will give this money back.'
        ),
      'REFUNDED' => (
          Icons.undo_rounded,
          AppColors.success,
          'Refunded',
          p.statusMessage ?? 'This payment was given back.'
        ),
      'EXPIRED' => (
          Icons.timer_off_rounded,
          AppColors.danger,
          'Time to pay ran out',
          p.isAppointment ? 'Your time was released. Please book again.' : 'Please start the payment again.'
        ),
      _ => (Icons.error_rounded, AppColors.danger, 'Payment not completed', p.statusMessage ?? 'The payment did not go through.'),
    };
    return Column(children: [
      checking && p.checkoutOpened
          ? const SizedBox(width: 48, height: 48, child: CircularProgressIndicator(strokeWidth: 3))
          : Icon(icon, color: color, size: 56),
      const SizedBox(height: 12),
      Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
    ]);
  }
}
