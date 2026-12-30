import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import 'auth_layout.dart';
import 'google_section.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthState>().login(_username.text, _password.text);
      // The router redirects to the role's dashboard once the auth state changes.
    } catch (e) {
      if (mounted) setState(() { _error = errorText(e); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reason = context.watch<AuthState>().signOutReason;
    return AuthSplitLayout(
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.go('/'),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Back to home'),
              ),
            ),
            const SizedBox(height: 18),
            const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 56)),
            const SizedBox(height: 22),
            Text('Welcome back', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            const Text('Sign in to your staff or patient account. You will be taken to your own dashboard.',
                style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 26),
            if (reason != null) AuthBanner(text: reason, color: AppColors.warning, icon: Icons.timer_off_rounded),
            if (_error != null) AuthBanner(text: _error!, color: AppColors.danger, icon: Icons.error_outline_rounded),
            TextFormField(
              controller: _username,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              validator: (v) => Validators.required(v, 'Username'),
              decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.person_outline_rounded)),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              validator: (v) => Validators.required(v, 'Password'),
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  onPressed: () => setState(() { _obscure = !_obscure; }),
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _busy ? null : _submit,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : const Text('Sign in', style: TextStyle(fontSize: 16)),
                ),
              ),
            ),
            const GoogleSignInSection(),
            const SizedBox(height: 22),
            const _RegisterLinks(),
            const SizedBox(height: 22),
            const Row(children: [
              Icon(Icons.shield_rounded, size: 16, color: AppColors.textMuted),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Encrypted connection · Accounts lock after 5 failed attempts · Auto sign-out after inactivity',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
            ]),
          ].indexed.map((e) => e.$2.entrance(index: e.$1)).toList()),
        ),
      ),
    );
  }
}

/// "No account yet?" link to patient registration (staff accounts are created by the administrator).
class _RegisterLinks extends StatelessWidget {
  const _RegisterLinks();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('No account yet?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            OutlinedButton.icon(
              onPressed: () => context.go('/register'),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Register as a patient'),
            ),
            const Text('Staff: ask your administrator for an account.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ]),
        ]),
      );
}
