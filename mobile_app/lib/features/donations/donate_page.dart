import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/network/api_client.dart';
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
import '../../widgets/pay_choice.dart';

/// Plain public page frame: logo, way back to the home page, content.
class _PublicFrame extends StatelessWidget {
  const _PublicFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                  color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.border))),
              child: Row(children: [
                const BrandMark(size: 36),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(AppConfig.hospitalName,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ),
                TextButton.icon(
                    onPressed: () => context.go('/'), icon: const Icon(Icons.home_rounded, size: 18), label: const Text('Home')),
              ]),
            ),
            Expanded(child: PageBody(maxWidth: 720, children: children)),
          ]),
        ),
      );
}

/// Anyone can give here without an account, through the same PayHere checkout patients use in cash at reception or by bank transfer.
class DonatePage extends StatefulWidget {
  const DonatePage({super.key});

  @override
  State<DonatePage> createState() => _DonatePageState();
}

class _DonatePageState extends State<DonatePage> {
  static const _presets = [500, 1000, 2500, 5000, 10000];

  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController(text: '1000');
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _message = TextEditingController();
  final _slip = SlipInput();
  late Future<Map<String, dynamic>> _settings;
  String? _purpose;
  PayMethod? _method;
  bool _anonymous = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final settings = context.read<Services>().public.donationSettings();
    setState(() { _settings = settings; });
  }

  @override
  void dispose() {
    for (final c in [_amount, _name, _email, _phone, _message, _slip.bank, _slip.reference]) {
      c.dispose();
    }
    super.dispose();
  }

  double? get _value => double.tryParse(_amount.text.replaceAll(',', '').trim());

  Future<void> _give(Map<String, dynamic> s, PayMethod method) async {
    if (!_form.currentState!.validate()) return;
    final api = context.read<Services>().public;
    final body = <String, dynamic>{
      'amount': _value,
      'purpose': _purpose ?? (s['purposes'] as List).first,
      'anonymous': _anonymous,
      'message': _message.text.trim(),
      'name': _anonymous ? '' : _name.text.trim(),
      'email': _anonymous ? '' : _email.text.trim(),
      'phone': _anonymous ? '' : _phone.text.trim(),
    };
    setState(() => _busy = true);
    try {
      if (method == PayMethod.bankSlip) {
        final file = _slip.validFile();
        final d = await api.donateWithSlip(
            {...body..removeWhere((_, v) => v is String && v.isEmpty), ..._slip.details}, file.bytes, file.name);
        if (mounted) context.go('/donate/thanks/${d.token}');
      } else {
        final d = await api.donate({...body, 'method': method.apiName});
        if (!mounted) return;
        if (method == PayMethod.cash) return context.go('/donate/thanks/${d.token}');
        await openCheckout(context, d.checkoutUrl, resultPage: '/donate/thanks/${d.token}');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _PublicFrame(children: [
        const PageHeader(title: 'Make a donation', subtitle: 'Every gift goes to patient care. No account needed.'),
        AsyncView<Map<String, dynamic>>(
          future: _settings,
          onRetry: _load,
          builder: (context, s) {
            final online = s['onlineAvailable'] == true;
            final min = asDouble(s['minAmount']);
            final method = _method ?? (online ? PayMethod.payHere : PayMethod.cash);
            final purposes = (s['purposes'] as List).cast<String>();
            return Form(
              key: _form,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const _Label('How much would you like to give?'),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final v in _presets)
                        ChoiceChip(
                          label: Text('${AppConfig.currency} ${Fmt.whole(v)}'),
                          selected: _value == v,
                          onSelected: (_) => setState(() { _amount.text = '$v'; }),
                        ),
                    ]),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                      decoration: const InputDecoration(labelText: 'Amount', prefixText: '${AppConfig.currency} '),
                      validator: (_) {
                        final v = _value;
                        if (v == null) return 'Enter an amount';
                        if (v < min) return 'The smallest donation is ${Fmt.money(min)}';
                        if (v > 5000000) return 'Please contact the hospital for larger donations';
                        return null;
                      },
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 22),
                    const _Label('What is it for?'),
                    AppDropdown<String>(
                        label: 'Purpose',
                        value: _purpose ?? purposes.first,
                        items: purposes,
                        itemLabel: (v) => v,
                        onChanged: (v) => setState(() { _purpose = v; })),
                    const SizedBox(height: 22),
                    const _Label('About you (optional)'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Give anonymously'),
                      subtitle: const Text('We do not keep your name or contact details.'),
                      value: _anonymous,
                      onChanged: (v) => setState(() { _anonymous = v; }),
                    ),
                    if (!_anonymous)
                      FormGrid(wideColumns: 2, children: [
                        FullWidth(AppTextField(controller: _name, label: 'Name')),
                        AppTextField(
                            controller: _email,
                            label: 'Email',
                            validator: (v) => v == null || v.trim().isEmpty ? null : Validators.email(v)),
                        AppTextField(
                            controller: _phone, label: 'Phone', validator: (v) => Validators.phone(v, required: false)),
                      ]),
                    const SizedBox(height: 14),
                    AppTextField(
                        controller: _message,
                        label: 'Message to the hospital (optional)',
                        maxLines: 2,
                        validator: (v) => (v ?? '').length > 300 ? 'At most 300 characters' : null),
                    const SizedBox(height: 22),
                    const _Label('How do you want to pay?'),
                    PayMethodPicker(
                      methods: PayMethod.values,
                      selected: method,
                      payHereReady: online,
                      sandbox: s['sandbox'] == true,
                      onChanged: (m) => setState(() { _method = m; }),
                    ),
                    if (method == PayMethod.bankSlip)
                      SlipForm(
                          slip: _slip, bankDetails: s['bankDetails'] as String? ?? '', onChanged: () => setState(() {})),
                    const SizedBox(height: 10),
                    NextStep(switch (method) {
                      PayMethod.payHere => 'you pay on PayHere, then come back here for your receipt.',
                      PayMethod.cash => 'you get a code. Show it at reception and pay there. Your donation counts once '
                          'reception has approved it.',
                      PayMethod.bankSlip =>
                        'the hospital checks your slip. Copy the link you see next: your receipt appears there.',
                    }),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _give(s, method),
                      icon: _busy
                          ? const SizedBox(
                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.volunteer_activism_rounded),
                      label: Text(_value == null ? 'Donate' : 'Donate ${Fmt.money(_value)}'),
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
      ]);
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
      );
}

/// Where the donor lands after paying or sending a slip. The private link can be kept to get the receipt later.
class DonationThanksPage extends StatefulWidget {
  const DonationThanksPage({super.key, required this.token, this.cancelled = false});

  final String token;
  final bool cancelled;

  @override
  State<DonationThanksPage> createState() => _DonationThanksPageState();
}

class _DonationThanksPageState extends State<DonationThanksPage> {
  PublicDonation? _d;
  Object? _error;
  Timer? _timer;
  int _polls = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final d = await context.read<Services>().public.donation(widget.token);
      if (!mounted) return;
      setState(() { _d = d; _error = null; });
      _timer?.cancel();
      if (d.status == 'PENDING' && !widget.cancelled && _polls++ < 40) _timer = Timer(const Duration(seconds: 3), _refresh);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pay() async {
    await openCheckout(context, _d?.checkoutUrl, resultPage: '/donate/thanks/${widget.token}');
    if (!mounted) return;
    _polls = 0;
    await _refresh();
  }

  /// The donor has no account, so this link is the only way back to the receipt.
  Future<void> _copyLink() async {
    final server = context.read<ApiClient>().server;
    await Clipboard.setData(ClipboardData(text: '$server/#/donate/thanks/${widget.token}'));
    if (mounted) showSuccess(context, 'Link copied. Open it in a browser to see your receipt.');
  }

  Future<void> _simulate() async {
    setState(() => _busy = true);
    try {
      final d = await context.read<Services>().public.simulateDonation(widget.token);
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return _PublicFrame(children: [
        _error == null ? const Card(child: SkeletonList(rows: 4)) : ErrorState(error: _error!, onRetry: _refresh),
      ]);
    }
    final (IconData icon, Color color, String title, String text) = switch (d.status) {
      'SUCCESS' => (
          Icons.favorite_rounded,
          AppColors.success,
          d.donorName == null ? 'Thank you!' : 'Thank you, ${d.donorName}!',
          'Your donation was received. It helps patients who need it most.'
        ),
      'PENDING_VERIFICATION' when d.method == 'CASH' => (
          Icons.storefront_rounded,
          AppColors.info,
          'Thank you! Please pay at reception',
          'Show the code below and pay there. Copy the link and keep it: your receipt appears there when reception has '
              'approved the payment.'
        ),
      'PENDING_VERIFICATION' => (
          Icons.fact_check_rounded,
          AppColors.info,
          'Thank you! We are checking your slip',
          'Copy the link below and keep it. Your receipt appears there when the hospital has checked the slip.'
        ),
      'PENDING' when !widget.cancelled => (
          Icons.hourglass_top_rounded,
          AppColors.info,
          'Checking your payment…',
          'This page updates by itself as soon as PayHere confirms. If you already paid, do not pay again.'
        ),
      'REJECTED' when d.method == 'CASH' => (
          Icons.error_rounded,
          AppColors.danger,
          'Payment not approved',
          d.statusMessage ?? 'Please contact the hospital or try again.'
        ),
      'REJECTED' => (
          Icons.error_rounded,
          AppColors.danger,
          'We could not match your slip',
          d.statusMessage ?? 'Please contact the hospital or try again.'
        ),
      _ => (
          Icons.info_rounded,
          AppColors.warning,
          'Donation not completed',
          'No money was taken by the hospital. You can try again at any time.'
        ),
    };
    final unfinished = const {'PENDING', 'FAILED', 'CANCELED', 'EXPIRED', 'REJECTED'}.contains(d.status);
    return _PublicFrame(children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Icon(icon, size: 58, color: color),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
            if (d.method == 'CASH' && d.status == 'PENDING_VERIFICATION') ...[
              const SizedBox(height: 18),
              CashCode(code: d.reference, amount: d.amount),
            ],
            const SizedBox(height: 22),
            InfoRow('Amount', Fmt.money(d.amount)),
            InfoRow('For', d.purpose),
            InfoRow('Paid by', Fmt.paymentMethod(d.method)),
            InfoRow('Reference', d.reference),
            InfoRow('Date', Fmt.dateTime(d.paidAt ?? d.createdAt)),
            const SizedBox(height: 20),
            Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
              if (d.status == 'SUCCESS')
                FilledButton.icon(
                  onPressed: () =>
                      PdfDocuments.download('donation-${d.reference}', (f) => PdfDocuments.donationReceipt(d, f)),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Download receipt'),
                ),
              if (d.status == 'PENDING_VERIFICATION')
                FilledButton.icon(
                  onPressed: _copyLink,
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Copy receipt link'),
                ),
              if (d.simulateAvailable)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _simulate,
                  icon: const Icon(Icons.science_rounded, size: 18),
                  label: const Text('Simulate sandbox payment'),
                ),
              if (d.checkoutUrl != null)
                FilledButton.icon(
                  onPressed: _pay,
                  icon: const Icon(Icons.lock_rounded, size: 18),
                  label: const Text('Continue to PayHere'),
                ),
              if (unfinished)
                OutlinedButton(onPressed: () => context.go('/donate'), child: const Text('Start again'))
              else
                OutlinedButton(onPressed: () => context.go('/'), child: const Text('Back to home')),
            ]),
          ]),
        ),
      ),
    ]);
  }
}
