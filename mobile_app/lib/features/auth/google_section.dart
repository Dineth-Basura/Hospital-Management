import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/google_sign_in_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../services/api_services.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form_fields.dart';
import 'auth_layout.dart';

/// "or" divider and Google button for patients. Shows nothing when the server has no Google client ID or the app
/// does not run on Android.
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
    if (GoogleSignInService.supported) _loadClientId();
  }

  Future<void> _loadClientId() async {
    try {
      final config = await context.read<Services>().public.config();
      if (mounted) setState(() { _clientId = config['googleClientId'] as String? ?? ''; });
    } catch (_) {/* the password form still works */}
  }

  Future<void> _start() async {
    if (_busy) return;
    final auth = context.read<AuthState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final credential = await GoogleSignInService.credential(_clientId);
      if (credential == null) return;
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
      SizedBox(
        height: 50,
        child: OutlinedButton(
          onPressed: _busy ? null : _start,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const CustomPaint(size: Size.square(20), painter: _GoogleLogo()),
            const SizedBox(width: 12),
            Flexible(
              child: Text(widget.signUp ? 'Sign up with Google' : 'Sign in with Google',
                  style: const TextStyle(fontSize: 15, color: AppColors.textPrimary)),
            ),
          ]),
        ),
      ),
      if (_busy) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator(minHeight: 3)),
    ]);
  }
}

/// Google's four-colour "G".
class _GoogleLogo extends CustomPainter {
  const _GoogleLogo();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * .21;
    final ring = (Offset.zero & size).deflate(stroke / 2);
    void arc(Color color, double from, double to) => canvas.drawArc(ring, from * math.pi / 180, (to - from) * math.pi / 180,
        false, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = stroke);
    arc(const Color(0xFFEA4335), 195, 318);
    arc(const Color(0xFFFBBC05), 150, 196);
    arc(const Color(0xFF34A853), 48, 151);
    arc(const Color(0xFF4285F4), 0, 49);
    canvas.drawRect(Rect.fromLTRB(size.width * .5, (size.height - stroke) / 2, size.width, (size.height + stroke) / 2),
        Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(_GoogleLogo oldDelegate) => false;
}
