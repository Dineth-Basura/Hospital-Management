import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/auth/auth_state.dart';
import '../core/router/back_history.dart';
import '../core/router/navigation.dart';
import '../core/theme/app_colors.dart';
import '../models/models.dart';
import '../services/api_services.dart';
import 'common.dart';

/// Opens the global search: patients by name, patient number or phone, plus a quick jump to any screen the
/// signed-in role may open.
Future<void> showGlobalSearch(BuildContext context) => showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.25),
      builder: (_) => const _GlobalSearchDialog(),
    );

class _GlobalSearchDialog extends StatefulWidget {
  const _GlobalSearchDialog();

  @override
  State<_GlobalSearchDialog> createState() => _GlobalSearchDialogState();
}

class _GlobalSearchDialogState extends State<_GlobalSearchDialog> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<Patient> _patients = [];
  bool _searching = false;
  String? _error;
  int _token = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    setState(() {});
    _debounce?.cancel();
    final q = v.trim();
    if (q.length < 2) {
      setState(() {
        _patients = [];
        _searching = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(q));
  }

  Future<void> _search(String q) async {
    final role = context.read<AuthState>().user!.role;
    if (!canAccess(role, '/app/patients')) return;
    final token = ++_token;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final r = await context.read<Services>().patients.search(q: q, size: 6);
      if (mounted && token == _token) setState(() { _patients = r.content; });
    } catch (e) {
      if (mounted && token == _token) setState(() { _error = 'Search failed. Try again.'; });
    } finally {
      if (mounted && token == _token) setState(() { _searching = false; });
    }
  }

  void _go(String route) {
    final page = Navigator.of(context).context;
    Navigator.of(context).pop();
    LeaveGuard.go(page, route);
  }

  @override
  Widget build(BuildContext context) {
    final role = context.read<AuthState>().user!.role;
    final q = _query.text.trim().toLowerCase();
    final pages = itemsFor(role).where((i) => q.isEmpty || i.label.toLowerCase().contains(q)).toList();
    final width = MediaQuery.sizeOf(context).width;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: width < 600 ? 12 : 72, left: 12, right: 12),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 640, maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            elevation: 12,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(children: [
                  const Icon(Icons.search_rounded, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _query,
                      autofocus: true,
                      onChanged: _onChanged,
                      onSubmitted: (_) {
                        if (_patients.isNotEmpty) {
                          _go('/app/patients/${_patients.first.id}');
                        } else if (pages.isNotEmpty) {
                          _go(pages.first.path);
                        }
                      },
                      decoration: const InputDecoration(
                        hintText: 'Search patients or pages',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                      ),
                    ),
                  ),
                  IconButton(
                      tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
                ]),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 8), children: [
                  if (q.length >= 2 && canAccess(role, '/app/patients')) ...[
                    const _Heading('Patients'),
                    if (_searching) const LinearProgressIndicator(minHeight: 2),
                    if (_error != null)
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          child: Text(_error!, style: const TextStyle(color: AppColors.danger))),
                    if (!_searching && _error == null && _patients.isEmpty)
                      const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          child: Text('No matching patients', style: TextStyle(color: AppColors.textSecondary))),
                    for (final p in _patients)
                      ListTile(
                        leading: Avatar(p.fullName, size: 36),
                        title: Text(p.fullName, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${p.patientNo} · ${p.phone} · ${p.age} yrs',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => _go('/app/patients/${p.id}'),
                      ),
                  ],
                  if (pages.isNotEmpty) ...[
                    _Heading(q.isEmpty ? 'Go to' : 'Pages'),
                    for (final i in pages)
                      ListTile(
                        dense: true,
                        leading: Icon(i.icon, color: AppColors.primary),
                        title: Text(i.label),
                        subtitle: Text(i.section),
                        onTap: () => _go(i.path),
                      ),
                  ],
                  if (q.length < 2 && canAccess(role, '/app/patients'))
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
                      child: Text('Type at least 2 characters to search patients.',
                          style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: Text(text.toUpperCase(),
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1)),
      );
}
