import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import 'auth_layout.dart';
import 'google_section.dart';

/// Patient self-registration. Staff accounts are created by an administrator (Users > Create user).
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  String? _doneMessage;
  late final AuthState _auth = context.read<AuthState>();

  @override
  void initState() {
    super.initState();
    _auth; // read now: the context cannot be used in dispose
  }

  @override
  void dispose() {
    _auth.pendingGoogle = null; // leaving the page abandons a half-finished Google registration
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final google = context.watch<AuthState>().pendingGoogle;
    return AuthSplitLayout(
      maxFormWidth: 560,
      panel: const AuthBrandPanel(
        headline: 'Your health, online.',
        body: 'Book appointments, follow your prescriptions, download lab reports and view your invoices from any device.',
        points: [
          (Icons.event_available_rounded, 'Book with the doctor of your choice'),
          (Icons.biotech_rounded, 'Lab results as soon as they are ready'),
          (Icons.enhanced_encryption_rounded, 'Your medical data stays encrypted'),
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _doneMessage != null
            ? _Success(key: const ValueKey('done'), message: _doneMessage!)
            : Column(key: const ValueKey('form'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => context.go('/login'),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back to sign in'),
                  ),
                ),
                const SizedBox(height: 14),
                const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 52)).entrance(),
                const SizedBox(height: 18),
                Text(google == null ? 'Create your patient account' : 'Almost done',
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600))
                    .entrance(index: 1),
                const SizedBox(height: 6),
                Text(
                        google == null
                            ? 'Hospital staff: your account is created by the administrator.'
                            : 'Google confirmed your email. The hospital needs a few more details for your patient record.',
                        style: const TextStyle(color: AppColors.textSecondary))
                    .entrance(index: 2),
                const SizedBox(height: 20),
                _PatientForm(
                    key: ValueKey(google?.email), google: google, onDone: (m) => setState(() { _doneMessage = m; })),
                if (google == null) const GoogleSignInSection(signUp: true),
              ]),
      ),
    );
  }
}

class _Success extends StatelessWidget {
  const _Success({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 30),
        const SuccessCheck(size: 96, color: AppColors.success),
        const SizedBox(height: 24),
        Text('Welcome aboard!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary, height: 1.5)),
        const SizedBox(height: 26),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton.icon(
            onPressed: () => context.go('/login'),
            icon: const Icon(Icons.login_rounded),
            label: const Text('Sign in now'),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(onPressed: () => context.go('/'), child: const Text('Go to home page')),
      ].indexed.map((e) => e.$2.entrance(index: e.$1)).toList());
}

/// Shared busy/error handling for both registration forms.
mixin _SubmitState<T extends StatefulWidget> on State<T> {
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  Future<void> submit(Future<String> Function() call, void Function(String) onDone) async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final message = await call();
      if (mounted) onDone(message);
    } catch (e) {
      if (mounted) setState(() { error = errorText(e); });
    } finally {
      if (mounted) setState(() { busy = false; });
    }
  }

  Widget submitButton(String label, VoidCallback onPressed) => SizedBox(
        height: 52,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : Text(label, style: const TextStyle(fontSize: 16)),
          ),
        ),
      );
}

class _PatientForm extends StatefulWidget {
  const _PatientForm({super.key, required this.onDone, this.google});

  /// When set, Google already confirmed who this is: no username or password is needed.
  final PendingGoogle? google;

  final ValueChanged<String> onDone;

  @override
  State<_PatientForm> createState() => _PatientFormState();
}

class _PatientFormState extends State<_PatientForm> with _SubmitState {
  late final _first = TextEditingController(text: widget.google?.firstName);
  late final _last = TextEditingController(text: widget.google?.lastName);
  final _nic = TextEditingController();
  final _phone = TextEditingController();
  late final _email = TextEditingController(text: widget.google?.email);
  final _address = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  DateTime? _dob;
  String? _gender;

  @override
  void dispose() {
    for (final c in [_first, _last, _nic, _phone, _email, _address, _username, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<String> _call() async {
    final details = <String, dynamic>{
      'firstName': _first.text.trim(),
      'lastName': _last.text.trim(),
      'dateOfBirth': isoDate(_dob!),
      'gender': _gender,
      'nic': _nic.text.trim().isEmpty ? null : _nic.text.trim(),
      'phone': _phone.text.trim(),
      'address': _address.text.trim().isEmpty ? null : _address.text.trim(),
    };
    final google = widget.google;
    if (google != null) {
      // Signs in at once; the router then opens the patient's own pages.
      await context.read<AuthState>().registerWithGoogle(google, details);
      return 'Your patient account is ready.';
    }
    final res = await context.read<Services>().registration.registerPatient({
      ...details,
      'email': _email.text.trim(),
      'username': _username.text.trim(),
      'password': _password.text,
      'confirmPassword': _confirm.text,
    });
    return res['message'] as String? ?? 'Your patient account is ready.';
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (error != null) AuthBanner(text: error!, color: AppColors.danger, icon: Icons.error_outline_rounded),
        FormGrid(children: [
          AppTextField(controller: _first, label: 'First name *', validator: (v) => Validators.required(v, 'First name')),
          AppTextField(controller: _last, label: 'Last name *', validator: (v) => Validators.required(v, 'Last name')),
          DateField(
            label: 'Date of birth *',
            value: _dob,
            firstDate: DateTime(1900),
            birthDate: true,
            onChanged: (d) => setState(() { _dob = d; }),
          ),
          AppDropdown<String>(
            label: 'Gender *',
            value: _gender,
            items: const ['MALE', 'FEMALE', 'OTHER'],
            validator: (v) => v == null ? 'Gender is required' : null,
            onChanged: (v) => setState(() { _gender = v; }),
          ),
          AppTextField(
            controller: _nic,
            label: 'NIC (optional)',
            validator: (v) => v == null || v.trim().isEmpty || RegExp(r'^[A-Za-z0-9-]{1,20}$').hasMatch(v.trim())
                ? null
                : 'Letters, numbers and dashes only',
          ),
          AppTextField(controller: _phone, label: 'Mobile phone *', keyboardType: TextInputType.phone, validator: Validators.phone),
          FullWidth(AppTextField(
              controller: _email,
              label: widget.google == null ? 'Email *' : 'Email (from Google)',
              enabled: widget.google == null,
              keyboardType: TextInputType.emailAddress,
              validator: (v) => Validators.required(v, 'Email') ?? Validators.email(v))),
          FullWidth(AppTextField(controller: _address, label: 'Address', maxLines: 2)),
          if (widget.google == null) ...[
            FullWidth(AppTextField(
                controller: _username,
                label: 'Username *',
                prefixIcon: Icons.alternate_email_rounded,
                validator: Validators.username)),
            FullWidth(PasswordFields(password: _password, confirm: _confirm)),
          ],
        ]),
        const SizedBox(height: 22),
        submitButton('Create patient account', () => submit(_call, widget.onDone)),
        const SizedBox(height: 12),
        const Text(
          'Already a patient at our hospital? Reception can link your existing record to an online account.',
          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
      ]),
    );
  }
}

class PasswordFields extends StatefulWidget {
  const PasswordFields({super.key, required this.password, required this.confirm});

  final TextEditingController password;
  final TextEditingController confirm;

  @override
  State<PasswordFields> createState() => _PasswordFieldsState();
}

class _PasswordFieldsState extends State<PasswordFields> {
  bool _obscure = true;

  static const _rules = [
    ('8+ characters', r'^.{8,}$'),
    ('Upper case', r'[A-Z]'),
    ('Lower case', r'[a-z]'),
    ('Number', r'\d'),
    ('Symbol', r'[^A-Za-z0-9]'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = widget.password.text;
    final met = _rules.where((r) => RegExp(r.$2).hasMatch(p)).length;
    final strength = p.isEmpty ? 0.0 : met / _rules.length;
    final color = met <= 2 ? AppColors.danger : (met < 5 ? AppColors.warning : AppColors.success);
    final label = p.isEmpty ? 'Enter a password' : (met <= 2 ? 'Weak' : (met < 5 ? 'Almost there' : 'Strong'));
    final toggle = IconButton(
      tooltip: _obscure ? 'Show password' : 'Hide password',
      icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
      onPressed: () => setState(() { _obscure = !_obscure; }),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(
        controller: widget.password,
        obscureText: _obscure,
        autofillHints: const [AutofillHints.newPassword],
        onChanged: (_) => setState(() {}),
        validator: Validators.password,
        decoration: InputDecoration(labelText: 'Password *', prefixIcon: const Icon(Icons.lock_outline_rounded), suffixIcon: toggle),
      ),
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: strength),
          duration: const Duration(milliseconds: 250),
          builder: (_, v, _) => LinearProgressIndicator(
            value: v,
            minHeight: 6,
            color: color,
            backgroundColor: AppColors.border,
          ),
        ),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(label, style: TextStyle(color: p.isEmpty ? AppColors.textMuted : color, fontWeight: FontWeight.w700, fontSize: 12)),
        for (final r in _rules)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(RegExp(r.$2).hasMatch(p) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                size: 14, color: RegExp(r.$2).hasMatch(p) ? AppColors.success : AppColors.textMuted),
            const SizedBox(width: 4),
            Text(r.$1, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ]),
      ]),
      const SizedBox(height: 14),
      TextFormField(
        controller: widget.confirm,
        obscureText: _obscure,
        autofillHints: const [AutofillHints.newPassword],
        validator: (v) => v != widget.password.text ? 'Passwords do not match' : null,
        decoration: InputDecoration(
            labelText: 'Confirm password *', prefixIcon: const Icon(Icons.lock_reset_rounded), suffixIcon: toggle),
      ),
    ]);
  }
}
