import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/server_settings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/assistant.dart';
import '../../widgets/common.dart';

/// Where patients go after signing in when they came to book a visit.
String loginToBook() => '/login?next=${Uri.encodeComponent('/portal/appointments?book=1')}';

/// The start page for people who are not signed in: book, sign in, donate, and get to know the hospital.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<List<Department>> _departments;
  late Future<List<Map<String, dynamic>>> _doctors;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final api = context.read<Services>().public;
    setState(() {
      _departments = api.departments();
      _doctors = api.doctors();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => showVisitorAssistant(context),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.auto_awesome_rounded),
          label: const Text('Ask us'),
        ),
        // White status bar icons on the dark picture.
        body: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: RefreshIndicator(
          onRefresh: () async => _load(),
          child: ListView(padding: EdgeInsets.zero, children: [
            const _Hero(),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const _Shortcuts(),
                    const _Heading('Our doctors'),
                    _DoctorStrip(future: _doctors),
                    const _Heading('Departments'),
                    _DepartmentList(future: _departments),
                    const _Heading('Visit us'),
                    const _Contact(),
                    const SizedBox(height: 18),
                    Text('Server: ${context.watch<ServerSettings>().address}',
                        textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    TextButton(onPressed: () => context.go('/server'), child: const Text('Change server address')),
                    const Text('Photography from the Docmed template by Colorlib.',
                        textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                    const SizedBox(height: 96),
                  ]),
                ),
              ),
            ),
          ]),
          ),
        ),
      );
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        child: Stack(children: [
          const Positioned.fill(child: FadeImage('hero_banner.jpg', alignment: Alignment.centerRight)),
          const Positioned.fill(child: AnimatedBrandGradient()),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  BrandMark(size: 38),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(AppConfig.appName,
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                ]),
                const SizedBox(height: 34),
                const Text('Your health,\nin good hands.',
                    style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700, height: 1.2)),
                const SizedBox(height: 10),
                const Text('Book a doctor, follow your lab tests and pay your bills from your phone.',
                    style: TextStyle(color: Colors.white, height: 1.5)),
                const SizedBox(height: 22),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryDark),
                    onPressed: () => context.go(loginToBook()),
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: const Text('Book appointment'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70)),
                    onPressed: () => context.go('/login'),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Sign in'),
                  ),
                ]),
              ]),
            ),
          ),
        ]),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 12),
        child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      );
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context) => Row(children: [
        _tile(context, Icons.person_add_alt_1_rounded, 'Register', 'New patients', () => context.go('/register')),
        const SizedBox(width: 12),
        _tile(context, Icons.volunteer_activism_rounded, 'Donate', 'Support patient care', () => context.go('/donate')),
      ]);

  Widget _tile(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) => Expanded(
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ]),
            ),
          ),
        ),
      );
}

class _DoctorStrip extends StatelessWidget {
  const _DoctorStrip({required this.future});

  final Future<List<Map<String, dynamic>>> future;

  // Placeholder portraits, in the same order as the web app (replace with real photos before going live).
  static const _photos = [2, 1, 6, 4, 9, 3, 8, 5];

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Card(child: SkeletonList(rows: 2));
          final list = snap.data ?? const [];
          if (list.isEmpty) {
            return const Card(
                child: EmptyState(
                    message: 'Doctor information is currently unavailable. Pull down to try again.',
                    icon: Icons.medical_services_rounded));
          }
          // A row that is as high as its tallest card, so larger text never overflows.
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, d) in list.indexed) _card(context, d, _photos[i % _photos.length]),
              ]),
            ),
          );
        },
      );

  Widget _card(BuildContext context, Map<String, dynamic> d, int photo) => Container(
        width: 170,
        margin: const EdgeInsets.only(right: 12),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.go(loginToBook()),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: 140, child: FadeImage('doctor_$photo.jpg', alignment: Alignment.topCenter)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${d['fullName'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Text('${d['specialization'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  if (d['consultationFee'] != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(Fmt.money(asDouble(d['consultationFee'])),
                          style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _DepartmentList extends StatelessWidget {
  const _DepartmentList({required this.future});

  final Future<List<Department>> future;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Department>>(
        future: future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Card(child: SkeletonList(rows: 4));
          final list = (snap.data ?? const <Department>[]).where((d) => d.active).toList();
          if (list.isEmpty) {
            return const Card(
                child: EmptyState(
                    message: 'Department information is currently unavailable. Pull down to try again.',
                    icon: Icons.apartment_rounded));
          }
          return Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final (i, d) in list.indexed) ...[
                if (i > 0) const Divider(),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(width: 64, height: 64, child: FadeImage('dept_${i % 6 + 1}.jpg')),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                            d.description?.isNotEmpty == true
                                ? d.description!
                                : 'Specialist consultations and treatment.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        if (d.location?.isNotEmpty == true)
                          Text(d.location!, style: const TextStyle(color: AppColors.primaryDark, fontSize: 12.5)),
                      ]),
                    ),
                  ]),
                ),
              ],
            ]),
          );
        },
      );
}

/// Same details as the web app's footer.
class _Contact extends StatelessWidget {
  const _Contact();

  static const _lines = [
    (Icons.emergency_rounded, 'Emergency', 'Open 24/7 · +94 11 234 5678'),
    (Icons.schedule_rounded, 'Outpatients', 'Monday to Saturday, 8 AM to 8 PM'),
    (Icons.medication_rounded, 'Pharmacy', 'Every day, 7 AM to 10 PM'),
    (Icons.place_rounded, 'Address', '123 Hospital Road, Colombo'),
    (Icons.mail_rounded, 'Email', 'info@medicare.local'),
  ];

  @override
  Widget build(BuildContext context) => Card(
        child: Column(children: [
          for (final (icon, title, text) in _lines)
            ListTile(
              leading: Icon(icon, color: icon == Icons.emergency_rounded ? AppColors.danger : AppColors.primary),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: SelectableText(text),
            ),
        ]),
      );
}
