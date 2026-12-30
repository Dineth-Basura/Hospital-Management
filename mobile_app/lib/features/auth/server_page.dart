import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/network/api_client.dart';
import '../../core/server_settings.dart';
import '../../core/theme/app_colors.dart';
import '../../services/api_services.dart';
import '../../widgets/common.dart';
import '../../widgets/pay_choice.dart' show NextStep;
import 'auth_layout.dart';

/// Where the app finds the hospital server. The address is saved only when an HMS server answers there.
class ServerPage extends StatefulWidget {
  const ServerPage({super.key});

  @override
  State<ServerPage> createState() => _ServerPageState();
}

class _ServerPageState extends State<ServerPage> {
  late final _address = TextEditingController(text: context.read<ServerSettings>().address);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final settings = context.read<ServerSettings>();
    final auth = context.read<AuthState>();
    final router = GoRouter.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final address = ServerSettings.normalise(_address.text);
      // A separate client: the current session's token is never sent to an address that is only being tried.
      final config = await Services(ApiClient()..server = address).public.config();
      if (!config.containsKey('staffSignupEnabled') && !config.containsKey('googleClientId')) {
        throw const FormatException('Something else than the hospital server answers at this address.');
      }
      await settings.save(address);
      await auth.restore();
      router.go('/');
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No hospital server answers at this address. Check it, and that the phone is on the '
            'same network as the server.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthSplitLayout(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Back'),
            ),
          ),
          const SizedBox(height: 18),
          const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 56)),
          const SizedBox(height: 22),
          Text('Hospital server',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          const Text('The address of the computer that runs MediCare HMS. The hospital gives you this address.',
              style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 24),
          if (_error != null) AuthBanner(text: _error!, color: AppColors.danger, icon: Icons.error_outline_rounded),
          TextField(
            controller: _address,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
                labelText: 'Server address', hintText: '192.168.1.20:8080', prefixIcon: Icon(Icons.dns_rounded)),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Text('Test and save'),
            ),
          ),
          const SizedBox(height: 18),
          const NextStep('the app checks the address and opens the hospital\'s home page.'),
        ]),
      );
}
