import 'package:flutter/material.dart';

import '../core/network/api_exception.dart';
import '../core/theme/app_colors.dart';
import 'motion.dart';

void showSuccess(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: AppColors.success,
      content: Row(children: [
        const Icon(Icons.check_circle_rounded, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ]),
    ));
}

void showError(BuildContext context, Object error) {
  // Unexpected errors show a generic message; the console keeps the real cause for troubleshooting.
  if (error is! ApiException && error is! UserMessage) debugPrint('Unexpected error: $error');
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: AppColors.danger,
      content: Row(children: [
        const Icon(Icons.error_rounded, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(child: Text(errorText(error))),
      ]),
    ));
}

/// A validation message meant for the user, thrown from form submit handlers.
class UserMessage implements Exception {
  const UserMessage(this.message);
  final String message;
  @override
  String toString() => message;
}

String errorText(Object error) => switch (error) {
      ApiException e => e.message,
      UserMessage e => e.message,
      _ => 'Something went wrong. Please try again.',
    };

Future<bool> confirm(BuildContext context, {required String title, required String message, String action = 'Confirm',
    bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Standard form dialog: validates [formKey], runs [onSubmit], shows inline errors and a busy state.
/// Returns true when the submit succeeded.
Future<bool> showFormDialog({
  required BuildContext context,
  required String title,
  required Widget Function(BuildContext context, StateSetter setState) builder,
  required Future<void> Function() onSubmit,
  GlobalKey<FormState>? formKey,
  String submitLabel = 'Save',
  double width = 560,
  IconData icon = Icons.edit_note_rounded,
}) async {
  final ok = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: title,
    transitionDuration: const Duration(milliseconds: 260),
    transitionBuilder: (ctx, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
    ),
    pageBuilder: (ctx, _, _) => _FormDialog(
      title: title,
      builder: builder,
      onSubmit: onSubmit,
      formKey: formKey,
      submitLabel: submitLabel,
      width: width,
      icon: icon,
    ),
  );
  return ok ?? false;
}

class _FormDialog extends StatefulWidget {
  const _FormDialog({required this.title, required this.builder, required this.onSubmit, required this.formKey,
      required this.submitLabel, required this.width, required this.icon});

  final String title;
  final Widget Function(BuildContext, StateSetter) builder;
  final Future<void> Function() onSubmit;
  final GlobalKey<FormState>? formKey;
  final String submitLabel;
  final double width;
  final IconData icon;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  bool _busy = false;
  bool _done = false;
  String? _error;

  Future<void> _submit() async {
    if (widget.formKey != null && !(widget.formKey!.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit();
      if (!mounted) return;
      // Brief animated confirmation before the dialog closes.
      setState(() { _done = true; });
      await Future<void>.delayed(Duration(milliseconds: reduceMotion(context) ? 250 : 750));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _error = errorText(e); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Phones get a full-screen dialog; larger screens a centred card.
    final phone = size.width < 600;
    final content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: _done
          ? SizedBox(
              key: const ValueKey('done'),
              height: phone ? double.infinity : 260,
              width: double.infinity,
              child: const Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SuccessCheck(size: 76),
                  SizedBox(height: 14),
                  Text('Saved', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ]),
              ),
            )
          : _body(context, phone),
    );
    if (phone) return PopScope(canPop: !_busy, child: Dialog.fullscreen(child: SafeArea(child: content)));
    return PopScope(canPop: !_busy, child: Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.width, maxHeight: size.height * 0.9),
        child: content,
      ),
    ));
  }

  Widget _body(BuildContext context, bool phone) => Column(
          key: const ValueKey('form'),
          mainAxisSize: phone ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 12, 12),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(10)),
                child: Icon(widget.icon, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(widget.title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
              IconButton(onPressed: _busy ? null : () => Navigator.pop(context, false), icon: const Icon(Icons.close)),
            ]),
          ),
          const Divider(),
          Flexible(
            fit: phone ? FlexFit.tight : FlexFit.loose,
            child: SingleChildScrollView(
              padding: EdgeInsets.all(phone ? 16 : 24),
              child: StatefulBuilder(builder: widget.builder),
            ),
          ),
          if (_error != null)
            Container(
              margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(children: [
                const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: const TextStyle(color: AppColors.danger))),
              ]),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(widget.submitLabel),
              ),
            ]),
          ),
        ]);
}
