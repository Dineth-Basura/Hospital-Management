import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/assistant.dart';
import '../../widgets/common.dart';
import 'android_app.dart';
import 'liquid_glass.dart';

/// Public landing page with a "liquid glass" look: flowing colour blobs behind frosted panels, a glass navbar
/// that firms up on scroll, a parallax hero photo in a breathing blob shape, scroll-reveal sections, hover tilt
/// and count-up numbers. Photography from the Docmed template by Colorlib (credited in the footer).
class LandingPage extends StatefulWidget {
  const LandingPage({super.key});

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  final _scroll = ScrollController();
  final _offset = ValueNotifier<double>(0);
  final _heroVisible = ValueNotifier<bool>(true);
  final _servicesKey = GlobalKey();
  final _departmentsKey = GlobalKey();
  final _doctorsKey = GlobalKey();
  final _contactKey = GlobalKey();
  late final Future<List<Department>> _departments;
  late final Future<List<Map<String, dynamic>>> _doctors;
  late final Future<bool> _androidApp;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<Services>();
    _departments = s.public.departments();
    _doctors = s.public.doctors();
    // Optional extra: without an answer the button just stays hidden.
    _androidApp = s.public.androidAppAvailable().catchError((_) => false);
    _scroll.addListener(() {
      _offset.value = _scroll.offset;
      _heroVisible.value = _scroll.offset < 1100;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final img in const ['hero_banner2.jpg', 'about_1.jpg', 'about_2.jpg']) {
        precacheImage(AssetImage('assets/images/$img'), context);
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _offset.dispose();
    _heroVisible.dispose();
    super.dispose();
  }

  void _goTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeInOutCubic,
        alignment: 0.02,
      );
    }
  }

  void _top() => _scroll.animateTo(0, duration: const Duration(milliseconds: 800), curve: Curves.easeInOutCubic);

  /// Patients book online in the portal; staff go to their dashboard; visitors sign in (or register) first.
  void _book() {
    const portalBooking = '/portal/appointments?book=1';
    final user = context.read<AuthState>().user;
    if (user == null) {
      context.go('/login?next=${Uri.encodeComponent(portalBooking)}');
    } else {
      context.go(user.role.isStaff ? user.role.homePath : portalBooking);
    }
  }

  void _home() {
    final user = context.read<AuthState>().user;
    context.go(user == null ? '/login' : user.role.homePath);
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final narrow = w < 900;
    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showVisitorAssistant(context),
        tooltip: 'Ask about the hospital',
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.auto_awesome_rounded),
        label: const Text('Ask us'),
      ),
      body: RevealScope(
        controller: _scroll,
        child: Stack(
          children: [
            const Positioned.fill(child: LiquidBackground()),
            Positioned.fill(
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: _GlassNav.space),
                    ValueListenableBuilder<bool>(
                      valueListenable: _heroVisible,
                      builder: (context, visible, child) => TickerMode(enabled: visible, child: child!),
                      child: _Hero(
                        narrow: narrow,
                        offset: _offset,
                        onBook: _book,
                        onExplore: () => _goTo(_servicesKey),
                        departments: _departments,
                        doctors: _doctors,
                        androidApp: _androidApp,
                      ),
                    ),
                    _QuickCards(onBook: _book),
                    _About(narrow: narrow, onBook: _book),
                    _Services(key: _servicesKey),
                    _StatsBand(departments: _departments, doctors: _doctors),
                    _Departments(key: _departmentsKey, future: _departments),
                    _WhyUs(narrow: narrow),
                    _Doctors(key: _doctorsKey, future: _doctors, onBook: _book),
                    _CallToAction(narrow: narrow, onBook: _book),
                    const _DonateSection(),
                    _Footer(key: _contactKey, departments: _departments),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _GlassNav(
                offset: _offset,
                onHome: _top,
                onServices: () => _goTo(_servicesKey),
                onDepartments: () => _goTo(_departmentsKey),
                onDoctors: () => _goTo(_doctorsKey),
                onContact: () => _goTo(_contactKey),
                onBook: _book,
                onLogin: _home,
                onRegister: () => context.go('/register'),
                onDonate: () => context.go('/donate'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Layout helpers

double _gutter(double w) => w < 600 ? 20 : (w < 1200 ? 40 : 56);
double _maxContent(double w) => w >= 1800 ? 1480 : 1280;

class _Section extends StatelessWidget {
  const _Section({required this.child, this.top, this.bottom});

  final Widget child;
  final double? top, bottom;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final v = w < 600 ? 56.0 : 96.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(_gutter(w), top ?? v, _gutter(w), bottom ?? v),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxContent(w)),
          child: child,
        ),
      ),
    );
  }
}

/// Equal-height card rows: as many columns as fit [minItemWidth], at most [maxColumns].
class _Grid extends StatelessWidget {
  const _Grid({required this.children, required this.minItemWidth, this.maxColumns = 4, this.spacing = 24});

  final List<Widget> children;
  final double minItemWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = ((c.maxWidth + spacing) / (minItemWidth + spacing)).floor().clamp(1, maxColumns);
      if (cols == 1) {
        // One column: natural heights, no intrinsic measuring (it underestimates wrapped text at large text sizes).
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            children[i],
          ],
        ]);
      }
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += cols) {
        final row = children.sublist(i, math.min(i + cols, children.length));
        rows.add(
          Padding(
            padding: EdgeInsets.only(bottom: i + cols < children.length ? spacing : 0),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < cols; j++) ...[
                    if (j > 0) SizedBox(width: spacing),
                    Expanded(child: j < row.length ? row[j] : const SizedBox()),
                  ],
                ],
              ),
            ),
          ),
        );
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    },
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.eyebrow, required this.title, required this.subtitle});

  final String eyebrow, title, subtitle;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Reveal(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 44),
        child: Column(
          children: [
            _Eyebrow(eyebrow),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: (w * 0.03).clamp(28.0, 44.0),
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 15.5, height: 1.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text, {this.light = false});

  final String text;
  final bool light;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    decoration: BoxDecoration(
      color: light ? Colors.white.withValues(alpha: 0.18) : Colors.white.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(40),
      border: Border.all(color: Colors.white.withValues(alpha: 0.8)),
    ),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11.5,
        letterSpacing: 1.6,
        fontWeight: FontWeight.w600,
        color: light ? Colors.white : AppColors.primaryDark,
      ),
    ),
  );
}

// ---------------------------------------------------------------------------------------------
// Buttons

class _PrimaryButton extends StatefulWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.compact = false,
    this.light = false,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool compact;

  /// White button for use on blue backgrounds.
  final bool light;

  @override
  State<_PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<_PrimaryButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final fg = widget.light ? AppColors.primaryDark : Colors.white;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() {
          _hover = true;
        }),
        onExit: (_) => setState(() {
          _hover = false;
        }),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedScale(
            scale: _hover ? 1.03 : 1,
            duration: const Duration(milliseconds: 200),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: EdgeInsets.symmetric(horizontal: widget.compact ? 18 : 28, vertical: widget.compact ? 11 : 17),
              decoration: BoxDecoration(
                color: widget.light ? Colors.white : null,
                gradient: widget.light
                    ? null
                    : LinearGradient(
                        colors: _hover
                            ? const [Color(0xFF0A5BD8), AppColors.primary]
                            : const [AppColors.primary, Color(0xFF22C3FF)],
                      ),
                borderRadius: BorderRadius.circular(40),
                boxShadow: [
                  BoxShadow(
                    color: (widget.light ? Colors.black : AppColors.primary).withValues(alpha: _hover ? 0.32 : 0.18),
                    blurRadius: _hover ? 28 : 16,
                    offset: Offset(0, _hover ? 12 : 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[Icon(widget.icon, color: fg, size: 18), const SizedBox(width: 8)],
                  Flexible(
                    child: Text(
                      widget.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: widget.compact ? 13.5 : 15),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassButton extends StatefulWidget {
  const _GlassButton({required this.label, this.onPressed, this.icon, this.light = false});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool light;

  @override
  State<_GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<_GlassButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final fg = widget.light ? Colors.white : AppColors.ink;
    final active = widget.onPressed != null && _hover;
    return MouseRegion(
      cursor: widget.onPressed == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() {
        _hover = true;
      }),
      onExit: (_) => setState(() {
        _hover = false;
      }),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: widget.light ? (active ? 0.28 : 0.16) : (active ? 0.85 : 0.55)),
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: Colors.white.withValues(alpha: widget.light ? 0.55 : 0.9), width: 1.2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, color: widget.light ? fg : AppColors.primary, size: 18),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 14.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Navbar

class _GlassNav extends StatelessWidget {
  const _GlassNav({
    required this.offset,
    required this.onHome,
    required this.onServices,
    required this.onDepartments,
    required this.onDoctors,
    required this.onContact,
    required this.onBook,
    required this.onLogin,
    required this.onRegister,
    required this.onDonate,
  });

  /// Space the page leaves at the top for the floating navbar.
  static const double space = 92;

  final ValueListenable<double> offset;
  final VoidCallback onHome, onServices, onDepartments, onDoctors, onContact, onBook, onLogin, onRegister, onDonate;

  @override
  Widget build(BuildContext context) {
    final authed = context.watch<AuthState>().isAuthenticated;
    final w = MediaQuery.sizeOf(context).width;
    // Collapse the links into a menu earlier when the user has larger text.
    final compact = w < 1260 * MediaQuery.textScalerOf(context).scale(1);
    final brand = InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onHome,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BrandMark(size: 40),
          if (w >= 340) ...[
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                AppConfig.appName,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: w < 600 ? 17 : 20, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
            ),
          ],
        ],
      ),
    );
    final bar = Row(
      children: [
        if (compact) Expanded(child: Align(alignment: Alignment.centerLeft, child: brand)) else brand,
        const SizedBox(width: 12),
        if (!compact) ...[
          const Spacer(),
          _NavLink('Home', onHome),
          _NavLink('Services', onServices),
          _NavLink('Departments', onDepartments),
          _NavLink('Doctors', onDoctors),
          _NavLink('Contact', onContact),
          _NavLink('Donate', onDonate),
          const SizedBox(width: 10),
          _NavLink(authed ? 'My dashboard' : 'Sign in', onLogin),
          if (!authed) _NavLink('Register', onRegister),
          const SizedBox(width: 10),
          _PrimaryButton(label: 'Book appointment', onPressed: onBook, compact: true),
        ] else ...[
          if (w >= 600) ...[
            _PrimaryButton(label: 'Book appointment', onPressed: onBook, compact: true),
            const SizedBox(width: 4),
          ],
          PopupMenuButton<VoidCallback>(
            tooltip: 'Menu',
            icon: const Icon(Icons.menu_rounded, color: AppColors.ink),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            color: Colors.white.withValues(alpha: 0.96),
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              for (final (label, icon, action) in [
                ('Home', Icons.home_rounded, onHome),
                ('Services', Icons.medical_services_rounded, onServices),
                ('Departments', Icons.apartment_rounded, onDepartments),
                ('Doctors', Icons.groups_rounded, onDoctors),
                ('Contact', Icons.call_rounded, onContact),
                ('Donate', Icons.volunteer_activism_rounded, onDonate),
                (authed ? 'My dashboard' : 'Sign in', Icons.login_rounded, onLogin),
                if (!authed) ('Register', Icons.person_add_alt_1_rounded, onRegister),
                ('Book appointment', Icons.event_available_rounded, onBook),
              ])
                PopupMenuItem(
                  value: action,
                  child: Row(
                    children: [
                      Icon(icon, size: 18, color: AppColors.primary),
                      const SizedBox(width: 12),
                      Text(label),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(w < 600 ? 10 : 24, 12, w < 600 ? 10 : 24, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxContent(w) + 40),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: ValueListenableBuilder<double>(
                valueListenable: offset,
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: bar),
                builder: (context, off, child) {
                  final t = (off / 140).clamp(0.0, 1.0);
                  return Container(
                    height: 66,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.38 + 0.46 * t),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.75), width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0B4A8B).withValues(alpha: 0.04 + 0.08 * t),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavLink extends StatefulWidget {
  const _NavLink(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() {
      _hover = true;
    }),
    onExit: (_) => setState(() {
      _hover = false;
    }),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _hover ? Colors.white.withValues(alpha: 0.75) : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(
          widget.label,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            color: _hover ? AppColors.primaryDark : const Color(0xFF34404F),
          ),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------------------------
// Hero

class _Hero extends StatefulWidget {
  const _Hero({
    required this.narrow,
    required this.offset,
    required this.onBook,
    required this.onExplore,
    required this.departments,
    required this.doctors,
    required this.androidApp,
  });

  final bool narrow;
  final ValueListenable<double> offset;
  final VoidCallback onBook, onExplore;
  final Future<bool> androidApp;
  final Future<List<Department>> departments;
  final Future<List<Map<String, dynamic>>> doctors;

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with SingleTickerProviderStateMixin {
  late final AnimationController _flow = AnimationController(vsync: this, duration: const Duration(seconds: 14));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _flow.stop();
    } else if (!_flow.isAnimating) {
      _flow.repeat();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final title = (w * 0.05).clamp(36.0, 76.0);

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Reveal(
          child: Glass(
            radius: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            opacity: 0.6,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PulseDot(controller: _flow),
                const SizedBox(width: 10),
                const Flexible(
                  child: Text(
                    'Open 24/7 · Book online in a minute',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primaryDark),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Reveal(
          delay: const Duration(milliseconds: 80),
          child: Text(
            'Health care for',
            style: TextStyle(
              fontSize: title,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              height: 1.06,
              letterSpacing: -1,
            ),
          ),
        ),
        Reveal(
          delay: const Duration(milliseconds: 160),
          child: GradientText(
            'your whole family',
            style: TextStyle(fontSize: title, fontWeight: FontWeight.w800, height: 1.12, letterSpacing: -1),
          ),
        ),
        const SizedBox(height: 22),
        Reveal(
          delay: const Duration(milliseconds: 240),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: const Text(
              'MediCare General Hospital brings specialist doctors, diagnostics, pharmacy and inpatient care together, '
              'so every visit is faster, safer and better coordinated.',
              style: TextStyle(fontSize: 17, color: AppColors.textSecondary, height: 1.7),
            ),
          ),
        ),
        const SizedBox(height: 32),
        Reveal(
          delay: const Duration(milliseconds: 320),
          child: Wrap(
            spacing: 14,
            runSpacing: 12,
            children: [
              _PrimaryButton(
                label: 'Make an appointment',
                icon: Icons.calendar_month_rounded,
                onPressed: widget.onBook,
              ),
              _GlassButton(label: 'Explore services', icon: Icons.south_rounded, onPressed: widget.onExplore),
              _GlassButton(label: 'Donate', icon: Icons.volunteer_activism_rounded, onPressed: () => context.go('/donate')),
              FutureBuilder<bool>(
                future: widget.androidApp,
                builder: (context, s) => s.data == true
                    ? _GlassButton(
                        label: 'Download Android app',
                        icon: Icons.android_rounded,
                        onPressed: () => downloadAndroidApp(context),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 36),
        Reveal(
          delay: const Duration(milliseconds: 400),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              FutureBuilder<List<Map<String, dynamic>>>(
                future: widget.doctors,
                builder: (context, s) => _MiniStat(value: s.data?.length, label: 'Specialist doctors'),
              ),
              FutureBuilder<List<Department>>(
                future: widget.departments,
                builder: (context, s) => _MiniStat(value: s.data?.where((d) => d.active).length, label: 'Departments'),
              ),
              const _MiniStat(text: '24/7', label: 'Emergency care'),
            ],
          ),
        ),
      ],
    );

    Widget visual(double vw, double vh) => SizedBox(
      width: vw,
      height: vh,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Soft halo behind the shape.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [AppColors.primary.withValues(alpha: 0.22), Colors.transparent]),
              ),
            ),
          ),
          Positioned.fill(
            child: ValueListenableBuilder<double>(
              valueListenable: widget.offset,
              builder: (context, off, child) =>
                  Transform.translate(offset: Offset(0, -math.min(off, 700) * 0.06), child: child),
              child: ClipPath(
                clipper: BlobClipper(_flow),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const DecoratedBox(decoration: BoxDecoration(gradient: AppColors.brandGradient)),
                    // Parallax: the photo moves slower than the page.
                    ValueListenableBuilder<double>(
                      valueListenable: widget.offset,
                      builder: (context, off, child) => Transform.translate(
                        offset: Offset(0, math.min(off, 700) * 0.12),
                        child: Transform.scale(scale: 1.12, child: child),
                      ),
                      child: const FadeImage('hero_banner2.jpg', alignment: Alignment(0.55, -0.3)),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                          colors: [AppColors.primary.withValues(alpha: 0.28), Colors.transparent],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: vw < 420 ? 0 : -18,
            top: vh * 0.14,
            child: _FloatChip(
              flow: _flow,
              phase: 0,
              icon: Icons.biotech_rounded,
              title: 'Same-day results',
              subtitle: 'Routine lab tests',
              maxWidth: vw * 0.62,
            ),
          ),
          Positioned(
            right: vw < 420 ? 0 : -10,
            bottom: vh * 0.1,
            child: _FloatChip(
              flow: _flow,
              phase: math.pi,
              icon: Icons.verified_user_rounded,
              title: 'Secure records',
              subtitle: 'Encrypted & private',
              maxWidth: vw * 0.62,
            ),
          ),
        ],
      ),
    );

    final pad = EdgeInsets.fromLTRB(_gutter(w), w < 600 ? 16 : 28, _gutter(w), w < 600 ? 40 : 64);
    final Widget body;
    if (widget.narrow) {
      final vw = math.min(w - _gutter(w) * 2, 480.0);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          text,
          const SizedBox(height: 44),
          Center(
            child: Reveal(delay: const Duration(milliseconds: 200), child: visual(vw, vw * 0.95)),
          ),
        ],
      );
    } else {
      body = ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.min(size.height * 0.78, 760)),
        child: Row(
          children: [
            Expanded(flex: 11, child: text),
            const SizedBox(width: 48),
            Expanded(
              flex: 10,
              child: LayoutBuilder(
                builder: (context, c) =>
                    Reveal(delay: const Duration(milliseconds: 200), child: visual(c.maxWidth, c.maxWidth * 1.02)),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: pad,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxContent(w)),
          child: body,
        ),
      ),
    );
  }
}

class _PulseDot extends StatelessWidget {
  const _PulseDot({required this.controller});

  final Animation<double> controller;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final t = (controller.value * 7) % 1; // a pulse every two seconds
      return SizedBox(
        width: 14,
        height: 14,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 6 + 8 * t,
              height: 6 + 8 * t,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.success.withValues(alpha: 0.35 * (1 - t)),
              ),
            ),
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.success),
            ),
          ],
        ),
      );
    },
  );
}

class _FloatChip extends StatelessWidget {
  const _FloatChip({
    required this.flow,
    required this.phase,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.maxWidth,
  });

  final Animation<double> flow;
  final double phase;
  final IconData icon;
  final String title, subtitle;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final chip = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: math.max(maxWidth, 160)),
      child: Glass(
        blur: true,
        radius: 18,
        opacity: 0.62,
        padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppColors.ink),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return AnimatedBuilder(
      animation: flow,
      child: chip,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, 7 * math.sin(flow.value * 2 * math.pi * 2 + phase)), child: child),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({this.value, this.text, required this.label});

  final int? value;
  final String? text;
  final String label;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.primaryDark, height: 1.1);
    return Glass(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (text != null)
            Text(text!, style: style)
          else if (value == null)
            const Text('—', style: style)
          else
            CountUp(value: value!, style: style),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Quick cards

class _QuickCards extends StatelessWidget {
  const _QuickCards({required this.onBook});

  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        Icons.bed_rounded,
        'Inpatient care',
        'Comfortable wards with round-the-clock nursing and daily consultant rounds.',
        null,
        null,
      ),
      (
        Icons.phone_in_talk_rounded,
        'Emergency line',
        'Our emergency unit is open 24 hours a day, every day of the year.',
        '+94 11 234 5678',
        null,
      ),
      (
        Icons.event_available_rounded,
        'Appointments',
        'Choose a specialist and a free time slot, then book in seconds.',
        'Book now',
        onBook,
      ),
    ];
    return _Section(
      top: 0,
      bottom: 0,
      child: _Grid(
        minItemWidth: 260,
        maxColumns: 3,
        children: [
          for (final (i, it) in items.indexed)
            Reveal(
              delay: Duration(milliseconds: 90 * i),
              child: TiltCard(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: Glass.decoration(radius: 24, opacity: 0.6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: AppColors.brandGradient,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Icon(it.$1, color: Colors.white),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              it.$2,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(it.$3, style: const TextStyle(color: AppColors.textSecondary, height: 1.6, fontSize: 14)),
                      if (it.$4 != null) ...[
                        const SizedBox(height: 16),
                        it.$5 != null
                            ? _PrimaryButton(
                                label: it.$4!,
                                onPressed: it.$5!,
                                compact: true,
                                icon: Icons.arrow_forward_rounded,
                              )
                            : _GlassButton(label: it.$4!, icon: Icons.call_rounded),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// About

class _About extends StatelessWidget {
  const _About({required this.narrow, required this.onBook});

  final bool narrow;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final pw = narrow ? math.min(w - _gutter(w) * 2, 460.0) : 480.0;
    final photos = SizedBox(
      width: pw,
      height: pw * 0.96,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            width: pw * 0.64,
            height: pw * 0.74,
            child: ClipRRect(borderRadius: BorderRadius.circular(28), child: const FadeImage('about_1.jpg')),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            width: pw * 0.62,
            height: pw * 0.7,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white, width: 6),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.14), blurRadius: 36, offset: const Offset(0, 18)),
                ],
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(22), child: const FadeImage('about_2.jpg')),
            ),
          ),
          Positioned(
            left: pw * 0.04,
            bottom: pw * 0.06,
            child: Glass(
              radius: 20,
              opacity: 0.7,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.favorite_rounded, color: AppColors.danger),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text(
                        'Patient first',
                        style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
                      ),
                      Text('One shared record', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('Welcome to MediCare'),
        const SizedBox(height: 18),
        Text(
          'Best care for your good health',
          style: TextStyle(
            fontSize: (w * 0.028).clamp(28.0, 42.0),
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'From registration to discharge, our clinical teams share one secure record, so you never have to repeat '
          'your story and every decision is based on the full picture.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 15.5, height: 1.8),
        ),
        const SizedBox(height: 22),
        for (final l in const [
          'Experienced consultants across six specialties.',
          'Same-day laboratory results for routine tests.',
          'In-house pharmacy with verified, in-date stock.',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
                  child: const Icon(Icons.check_rounded, color: AppColors.primary, size: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(l, style: const TextStyle(color: AppColors.textSecondary, height: 1.5)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 22),
        _PrimaryButton(label: 'Make an appointment', onPressed: onBook, icon: Icons.calendar_month_rounded),
      ],
    );

    return _Section(
      child: narrow
          ? Column(
              children: [
                Reveal(child: photos),
                const SizedBox(height: 44),
                Reveal(child: text),
              ],
            )
          : Row(
              children: [
                Reveal(child: photos),
                const SizedBox(width: 72),
                Expanded(
                  child: Reveal(delay: const Duration(milliseconds: 120), child: text),
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Services

class _Services extends StatelessWidget {
  const _Services({super.key});

  static const _items = [
    (
      Icons.person_add_alt_1_rounded,
      'Patient registration',
      'Fast registration with complete history and secure documents.',
    ),
    (
      Icons.event_note_rounded,
      'Appointment scheduling',
      'Book, reschedule and track appointments by doctor availability.',
    ),
    (
      Icons.medical_information_rounded,
      'Medical records',
      'Diagnoses, prescriptions and treatment history in one place.',
    ),
    (Icons.biotech_rounded, 'Laboratory', 'Test requests, sample collection, results and printable reports.'),
    (Icons.medication_rounded, 'Pharmacy', 'Inventory, dispensing, stock control and expiry monitoring.'),
    (Icons.receipt_long_rounded, 'Billing & payments', 'Accurate consolidated invoices with printable receipts.'),
    (Icons.bed_rounded, 'Inpatient & outpatient', 'Admissions, bed allocation, transfers and discharge summaries.'),
    (Icons.insights_rounded, 'Reports & analytics', 'Patient, revenue, pharmacy, lab and staff reporting.'),
  ];

  @override
  Widget build(BuildContext context) => _Section(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle(
          eyebrow: 'Our services',
          title: 'Everything your care needs',
          subtitle:
              'From the first appointment to the final invoice, every department works from the same secure record.',
        ),
        _Grid(
          minItemWidth: 250,
          maxColumns: 4,
          children: [
            for (final (i, s) in _items.indexed)
              Reveal(
                delay: Duration(milliseconds: 60 * (i % 4)),
                child: TiltCard(
                  child: _ServiceCard(icon: s.$1, title: s.$2, body: s.$3),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _ServiceCard extends StatefulWidget {
  const _ServiceCard({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title, body;

  @override
  State<_ServiceCard> createState() => _ServiceCardState();
}

class _ServiceCardState extends State<_ServiceCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() {
      _hover = true;
    }),
    onExit: (_) => setState(() {
      _hover = false;
    }),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(24),
      decoration: Glass.decoration(radius: 24, opacity: _hover ? 0.78 : 0.55, elevated: _hover),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              gradient: _hover ? AppColors.brandGradient : null,
              color: _hover ? null : AppColors.primaryLight,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Icon(widget.icon, color: _hover ? Colors.white : AppColors.primary),
          ),
          const SizedBox(height: 18),
          Text(
            widget.title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: AppColors.ink),
          ),
          const SizedBox(height: 8),
          Text(widget.body, style: const TextStyle(color: AppColors.textSecondary, height: 1.6, fontSize: 13.5)),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------------------------
// Stats band

class _StatsBand extends StatelessWidget {
  const _StatsBand({required this.departments, required this.doctors});

  final Future<List<Department>> departments;
  final Future<List<Map<String, dynamic>>> doctors;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final numStyle = TextStyle(
      fontSize: (w * 0.032).clamp(32.0, 52.0),
      fontWeight: FontWeight.w800,
      color: Colors.white,
      height: 1.1,
    );
    Widget stat(Widget number, String label) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        number,
        const SizedBox(height: 6),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
      ],
    );
    Widget count(int? n) => n == null ? Text('—', style: numStyle) : CountUp(value: n, style: numStyle);
    return _Section(
      top: 0,
      bottom: 0,
      child: Reveal(
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: w < 600 ? 20 : 40, vertical: w < 600 ? 32 : 44),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A5BD8), AppColors.primary, Color(0xFF22C3FF)],
            ),
            boxShadow: [
              BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 50, offset: const Offset(0, 24)),
            ],
          ),
          child: _Grid(
            minItemWidth: 170,
            maxColumns: 4,
            spacing: 20,
            children: [
              FutureBuilder<List<Map<String, dynamic>>>(
                future: doctors,
                builder: (context, s) => stat(count(s.data?.length), 'Specialist doctors'),
              ),
              FutureBuilder<List<Department>>(
                future: departments,
                builder: (context, s) => stat(count(s.data?.where((d) => d.active).length), 'Departments'),
              ),
              stat(CountUp(value: 8, style: numStyle), 'Connected services'),
              stat(Text('24/7', style: numStyle), 'Emergency care'),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Departments

class _Departments extends StatelessWidget {
  const _Departments({super.key, required this.future});

  final Future<List<Department>> future;

  @override
  Widget build(BuildContext context) => _Section(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle(
          eyebrow: 'Departments',
          title: 'Specialist departments',
          subtitle: 'Dedicated departments staffed by experienced consultants and nursing teams.',
        ),
        FutureBuilder<List<Department>>(
          future: future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const LoadingView();
            final list = (snap.data ?? const <Department>[]).where((d) => d.active).toList();
            if (snap.hasError || list.isEmpty) {
              return const EmptyState(
                message: 'Department information is currently unavailable.',
                icon: Icons.apartment_rounded,
              );
            }
            return _Grid(
              minItemWidth: 280,
              maxColumns: 3,
              spacing: 26,
              children: [
                for (final (i, d) in list.indexed)
                  Reveal(
                    delay: Duration(milliseconds: 80 * (i % 3)),
                    child: TiltCard(
                      maxTilt: 0.04,
                      child: _DepartmentCard(dept: d, image: 'dept_${i % 6 + 1}.jpg'),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _DepartmentCard extends StatelessWidget {
  const _DepartmentCard({required this.dept, required this.image});

  final Department dept;
  final String image;

  @override
  Widget build(BuildContext context) => Container(
    decoration: Glass.decoration(radius: 26, opacity: 0.62),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 190,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FadeImage(image),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, const Color(0xFF0B2A44).withValues(alpha: 0.35)],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dept.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
              const SizedBox(height: 8),
              Text(
                dept.description?.isNotEmpty == true ? dept.description! : 'Specialist consultations and treatment.',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textSecondary, height: 1.6, fontSize: 13.5),
              ),
              if (dept.location?.isNotEmpty == true) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.place_outlined, size: 15, color: AppColors.primary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        dept.location!,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.primary, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------------------------
// Why choose us

class _WhyUs extends StatefulWidget {
  const _WhyUs({required this.narrow});

  final bool narrow;

  @override
  State<_WhyUs> createState() => _WhyUsState();
}

class _WhyUsState extends State<_WhyUs> {
  int _tab = 0;

  static const _tabs = [
    (
      'Excellent services',
      Icons.health_and_safety_rounded,
      'Leading edge care for your family',
      'Modern diagnostics, digital records and an in-house pharmacy mean shorter waits and fewer repeat visits.',
    ),
    (
      'Qualified doctors',
      Icons.medical_services_rounded,
      'Consultants you can trust',
      'Our specialists are registered with the Sri Lanka Medical Council and lead dedicated clinics every week.',
    ),
    (
      'Emergency care',
      Icons.emergency_rounded,
      'Ready when every minute counts',
      'A fully staffed emergency unit, open 24 hours a day, with direct access to theatres and inpatient wards.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = _tabs[_tab];
    final tabs = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (i, tab) in _tabs.indexed)
          Semantics(
            button: true,
            selected: _tab == i,
            child: InkWell(
              borderRadius: BorderRadius.circular(40),
              onTap: () => setState(() {
                _tab = i;
              }),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  gradient: _tab == i ? AppColors.brandGradient : null,
                  color: _tab == i ? null : Colors.white.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
                ),
                child: Text(
                  tab.$1,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: _tab == i ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    final content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(anim),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
      child: Column(
        key: ValueKey(_tab),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(18)),
            child: Icon(t.$2, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 22),
          Text(
            t.$3,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          const SizedBox(height: 12),
          Text(t.$4, style: const TextStyle(color: AppColors.textSecondary, height: 1.8, fontSize: 15.5)),
        ],
      ),
    );
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: const AspectRatio(aspectRatio: 1.6, child: FadeImage('about_business.jpg')),
    );
    return _Section(
      top: 0,
      child: Reveal(
        child: Glass(
          radius: 32,
          opacity: 0.58,
          padding: EdgeInsets.all(widget.narrow ? 22 : 44),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Eyebrow('Why choose us'),
              const SizedBox(height: 18),
              tabs,
              const SizedBox(height: 30),
              if (widget.narrow) ...[
                content,
                const SizedBox(height: 26),
                photo,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: content),
                    const SizedBox(width: 48),
                    Expanded(child: photo),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Doctors

class _Doctors extends StatelessWidget {
  const _Doctors({super.key, required this.future, required this.onBook});

  final Future<List<Map<String, dynamic>>> future;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) => _Section(
    top: 0,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle(
          eyebrow: 'Our doctors',
          title: 'Meet our specialists',
          subtitle: 'Book a consultation with the specialist that is right for you.',
        ),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const LoadingView();
            if (snap.hasError || snap.data!.isEmpty) {
              return const EmptyState(
                message: 'Doctor information is currently unavailable.',
                icon: Icons.medical_services_rounded,
              );
            }
            return _Grid(
              minItemWidth: 230,
              maxColumns: 4,
              children: [
                for (final (i, d) in snap.data!.take(8).indexed)
                  Reveal(
                    delay: Duration(milliseconds: 70 * (i % 4)),
                    child: TiltCard(
                      child: _DoctorCard(doctor: d, index: i, onBook: onBook),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _DoctorCard extends StatelessWidget {
  const _DoctorCard({required this.doctor, required this.index, required this.onBook});

  final Map<String, dynamic> doctor;
  final int index;
  final VoidCallback onBook;

  // Placeholder portraits (replace with real doctor photos before going live).
  static const _photos = [2, 1, 6, 4, 9, 3, 8, 5];

  @override
  Widget build(BuildContext context) {
    final photo = _photos[index % _photos.length];
    return Container(
      decoration: Glass.decoration(radius: 26, opacity: 0.62),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 230, child: FadeImage('doctor_$photo.jpg', alignment: Alignment.topCenter)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
            child: Column(
              children: [
                Text(
                  doctor['fullName'] as String? ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  doctor['specialization'] as String? ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                if (doctor['experienceYears'] != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${doctor['experienceYears']} years experience',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.primary, fontSize: 12.5),
                  ),
                ],
                const SizedBox(height: 14),
                _PrimaryButton(label: 'Book', onPressed: onBook, compact: true, icon: Icons.calendar_month_rounded),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Call to action

class _CallToAction extends StatelessWidget {
  const _CallToAction({required this.narrow, required this.onBook});

  final bool narrow;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Eyebrow('Online appointments', light: true),
        const SizedBox(height: 16),
        Text(
          'Ready to see a specialist?',
          style: TextStyle(
            color: Colors.white,
            fontSize: (w * 0.028).clamp(26.0, 40.0),
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Register in a minute, pick a doctor and a free time slot, and manage your visits online.',
          style: TextStyle(color: Colors.white, fontSize: 15.5, height: 1.7),
        ),
      ],
    );
    final buttons = Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _PrimaryButton(
          label: 'Make an appointment',
          onPressed: onBook,
          light: true,
          icon: Icons.calendar_month_rounded,
        ),
        const _GlassButton(label: 'Emergency: +94 11 234 5678', icon: Icons.call_rounded, light: true),
      ],
    );
    return _Section(
      top: 0,
      child: Reveal(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A4FC2), Color(0xFF0A7BE6), AppColors.primary],
            ),
            boxShadow: [
              BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 50, offset: const Offset(0, 24)),
            ],
          ),
          child: Stack(
            children: [
              Positioned.fill(child: Opacity(opacity: 0.18, child: const FadeImage('emergency_2.jpg'))),
              Positioned(
                right: -60,
                top: -60,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.12)),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(w < 600 ? 26 : 48),
                child: narrow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [text, const SizedBox(height: 26), buttons],
                      )
                    : Row(
                        children: [
                          Expanded(child: text),
                          const SizedBox(width: 40),
                          Flexible(child: buttons),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Invites visitors to support the hospital.
class _DonateSection extends StatelessWidget {
  const _DonateSection();

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return _Section(
      top: 0,
      child: Reveal(
        child: Glass(
          radius: 30,
          opacity: 0.7,
          padding: EdgeInsets.all(w < 600 ? 24 : 40),
          child: Wrap(
            spacing: 32,
            runSpacing: 22,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const _Eyebrow('Support the hospital'),
                  const SizedBox(height: 14),
                  Text('Help someone get the care they need',
                      style: TextStyle(
                          fontSize: (w * 0.024).clamp(23.0, 34.0), fontWeight: FontWeight.w800, color: AppColors.ink, height: 1.2)),
                  const SizedBox(height: 10),
                  const Text('Give any amount online or by bank transfer. You choose what it is for and get a receipt.',
                      style: TextStyle(fontSize: 15.5, color: AppColors.textSecondary, height: 1.6)),
                ]),
              ),
              _PrimaryButton(
                  label: 'Donate now', icon: Icons.volunteer_activism_rounded, onPressed: () => context.go('/donate')),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Footer

class _Footer extends StatelessWidget {
  const _Footer({super.key, required this.departments});

  final Future<List<Department>> departments;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0E1B2C), Color(0xFF09121E)],
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: _gutter(w), vertical: 64),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: _maxContent(w)),
                child: Wrap(
                  spacing: 64,
                  runSpacing: 40,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 330),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BrandMark(size: 40),
                              SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  AppConfig.appName,
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 21),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'Compassionate, coordinated care backed by secure digital records.',
                            style: TextStyle(color: Color(0xFF9AA7B8), height: 1.8),
                          ),
                        ],
                      ),
                    ),
                    FutureBuilder<List<Department>>(
                      future: departments,
                      builder: (context, snap) =>
                          _col('Departments', (snap.data ?? const <Department>[]).take(6).map((d) => d.name).toList()),
                    ),
                    _col('Opening hours', const [
                      'OPD: Mon–Sat, 8 AM – 8 PM',
                      'Emergency: 24/7',
                      'Pharmacy: 7 AM – 10 PM',
                    ]),
                    _col('Address', const ['123 Hospital Road, Colombo', '+94 11 234 5678', 'info@medicare.local']),
                  ],
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
            ),
            child: Text(
              '© ${DateTime.now().year} ${AppConfig.appName}. All rights reserved. '
              'Photography and original layout from the Docmed template by Colorlib.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF8592A3), fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _col(String title, List<String> lines) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 260),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 20),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(l, style: const TextStyle(color: Color(0xFF9AA7B8))),
          ),
      ],
    ),
  );
}
