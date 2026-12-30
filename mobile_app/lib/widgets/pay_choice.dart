import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/network/api_client.dart';
import '../core/theme/app_colors.dart';
import '../core/utils/formatters.dart';
import '../features/payments/checkout_page.dart';
import '../services/api_services.dart';
import 'feedback.dart';
import 'files.dart';
import 'form_fields.dart';

/// The ways to pay. [apiName] is what the server calls them.
enum PayMethod {
  payHere('PAYHERE', 'Pay online now', 'Card, bank or mobile wallet through PayHere', Icons.credit_card_rounded),
  cash('CASH', 'Pay at reception', 'Get a code, then pay in cash at the hospital', Icons.storefront_rounded),
  bankSlip('BANK_SLIP', 'Upload a bank slip', 'Transfer the money, then send us the slip', Icons.receipt_long_rounded);

  const PayMethod(this.apiName, this.title, this.subtitle, this.icon);

  final String apiName;
  final String title;
  final String subtitle;
  final IconData icon;
}

/// Opens PayHere's secure checkout at [url] (a path on the hospital server, which signs the request) and shows
/// [resultPage] afterwards. That page asks the server whether the payment went through.
Future<void> openCheckout(BuildContext context, String? url, {required String resultPage}) async {
  if (url == null) {
    showError(context, const UserMessage('This payment can no longer be made. Please start again.'));
    return;
  }
  final router = GoRouter.of(context);
  final server = context.read<ApiClient>().server;
  final end = await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<CheckoutEnd>(
      fullscreenDialog: true, builder: (_) => CheckoutPage(url: Uri.parse('$server$url'))));
  router.go(end == CheckoutEnd.cancelled ? '$resultPage?cancelled=1' : resultPage);
}

/// The slip a person uploads, with the optional details they typed.
class SlipInput {
  PickedUpload? file;
  final bank = TextEditingController();
  final reference = TextEditingController();
  DateTime? paidOn;

  /// Throws a message for the user when the slip is missing or too large.
  PickedUpload validFile() {
    final f = file;
    if (f == null) throw const UserMessage('Choose the bank slip (PDF, PNG or JPG) first');
    if (f.tooLarge) throw const UserMessage('The file is larger than 10 MB');
    return f;
  }

  Map<String, dynamic> get details => {
        if (bank.text.trim().isNotEmpty) 'bank': bank.text.trim(),
        if (reference.text.trim().isNotEmpty) 'reference': reference.text.trim(),
        if (paidOn != null) 'paidOn': isoDate(paidOn!),
      };
}

/// Lets a person pick how to pay. Used for bookings, lab reports, invoices and donations.
class PayMethodPicker extends StatelessWidget {
  const PayMethodPicker({super.key, required this.methods, required this.selected, required this.onChanged,
      this.payHereReady = true, this.sandbox = false});

  final List<PayMethod> methods;
  final PayMethod? selected;
  final ValueChanged<PayMethod> onChanged;
  final bool payHereReady;
  final bool sandbox;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final m in methods)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _MethodTile(
              method: m,
              selected: m == selected,
              subtitle: m == PayMethod.payHere
                  ? (!payHereReady ? 'Not available right now' : '${m.subtitle}${sandbox ? ' (test mode)' : ''}')
                  : m.subtitle,
              onTap: m == PayMethod.payHere && !payHereReady ? null : () => onChanged(m),
            ),
          ),
      ]);
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({required this.method, required this.selected, required this.subtitle, required this.onTap});

  final PayMethod method;
  final bool selected;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final off = onTap == null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: !off,
      child: Material(
        color: selected ? AppColors.primaryLight : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.6 : 1),
            ),
            child: Opacity(
              opacity: off ? 0.5 : 1,
              child: Row(children: [
                Icon(method.icon, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(method.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  ]),
                ),
                const SizedBox(width: 8),
                Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: selected ? AppColors.primary : AppColors.textMuted),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bank account details plus the slip upload form.
class SlipForm extends StatelessWidget {
  const SlipForm({super.key, required this.slip, required this.bankDetails, required this.onChanged});

  final SlipInput slip;
  final String bankDetails;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (bankDetails.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.account_balance_rounded, size: 20, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(child: SelectableText(bankDetails, style: const TextStyle(fontSize: 13.5))),
            ]),
          ),
        UploadField(
          file: slip.file,
          label: 'Choose the slip (PDF, PNG or JPG)',
          onPicked: (f) {
            slip.file = f;
            onChanged();
          },
        ),
        const SizedBox(height: 12),
        FormGrid(wideColumns: 2, children: [
          AppTextField(controller: slip.bank, label: 'Bank (optional)'),
          AppTextField(controller: slip.reference, label: 'Reference no. (optional)'),
          DateField(
            label: 'Paid on (optional)',
            value: slip.paidOn,
            required: false,
            firstDate: DateTime.now().subtract(const Duration(days: 90)),
            lastDate: DateTime.now(),
            onChanged: (d) {
              slip.paidOn = d;
              onChanged();
            },
          ),
        ]),
      ]);
}

/// A short "what happens next" line, so nobody has to guess.
class NextStep extends StatelessWidget {
  const NextStep(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.arrow_circle_right_rounded, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'What happens next: ', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: text),
              ]),
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
        ]),
      );
}

/// The code a person shows at reception to pay in cash.
class CashCode extends StatelessWidget {
  const CashCode({super.key, required this.code, required this.amount});

  final String code;
  final double amount;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
        ),
        child: Column(children: [
          const Text('Show this code at reception', style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          FittedBox(
            child: SelectableText(code,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 2, color: AppColors.primaryDark)),
          ),
          const SizedBox(height: 4),
          Text('and pay ${Fmt.money(amount)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}

/// Amount line at the top of a payment form.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.amount, {super.key});

  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.textSecondary))),
          const SizedBox(width: 12),
          Text(Fmt.money(amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        ]),
      );
}
