import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/google_button.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../services/api_services.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import 'auth_layout.dart';

/// "or" divider and Google button for patients. Shows nothing when the server has no Google client ID or the app
/// runs outside the browser.
class GoogleSignInSection extends StatefulWidget {
  const GoogleSignInSection({super.key, this.signUp = false});

  final bool signUp;

  @override
  State<GoogleSignInSection> createState() => _GoogleSignInSectionState();
}

class _GoogleSignInSectionState extends State<GoogleSignInSection> {
  String _clientId = '';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (googleSignInSupported) _loadClientId();
  }

  Future<void> _loadClientId() async {
    try {
      final config = await context.read<Services>().public.config();
      if (mounted) setState(() { _clientId = config['googleClientId'] as String? ?? ''; });
    } catch (_) {/* the password form still works */}
  }

  Future<void> _onCredential(String credential) async {
    if (_busy) return;
    final auth = context.read<AuthState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await auth.checkGoogle(credential);
      if (!mounted) return;
      switch (res['status']) {
        case 'SIGNED_IN':
          await auth.startSession(res['auth'] as Map<String, dynamic>);
        case 'LINK_REQUIRED':
          await _connect(auth, credential, res['email'] as String);
        case 'REGISTRATION_REQUIRED':
          auth.setPendingGoogle(PendingGoogle(
            credential: credential,
            email: res['email'] as String,
            firstName: res['firstName'] as String? ?? '',
            lastName: res['lastName'] as String? ?? '',
          ));
          final next = GoRouterState.of(context).uri.queryParameters['next'];
          context.go(next == null ? '/register' : '/register?next=${Uri.encodeComponent(next)}');
      }
    } catch (e) {
      if (mounted) setState(() { _error = errorText(e); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  /// The email address already has an account: its password, asked once, proves it belongs to this person.
  Future<void> _connect(AuthState auth, String credential, String email) async {
    final form = GlobalKey<FormState>();
    final password = TextEditingController();
    Map<String, dynamic>? session;
    final ok = await showFormDialog(
      context: context,
      title: 'Connect Google to your account',
      icon: Icons.link_rounded,
      submitLabel: 'Connect and sign in',
      width: 460,
      formKey: form,
      onSubmit: () async => session = await auth.linkGoogle(credential, password.text),
      builder: (context, _) => Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('You already have an account with $email. Enter its password once to confirm it is yours. '
              'After that you can sign in with Google.'),
          const SizedBox(height: 16),
          AppTextField(
              controller: password, label: 'Password', obscure: true, validator: (v) => Validators.required(v, 'Password')),
        ]),
      ),
    );
    if (ok && session != null) await auth.startSession(session!);
  }

  @override
  Widget build(BuildContext context) {
    if (_clientId.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 18),
      if (_error != null) AuthBanner(text: _error!, color: AppColors.danger, icon: Icons.error_outline_rounded),
      const Row(children: [
        Expanded(child: Divider()),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('or, for patients', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        ),
        Expanded(child: Divider()),
      ]),
      const SizedBox(height: 14),
      GoogleButton(clientId: _clientId, signUp: widget.signUp, onCredential: _onCredential),
      if (_busy) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator(minHeight: 3)),
    ]);
  }
}
