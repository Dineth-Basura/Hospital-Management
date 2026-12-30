import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/motion.dart';

/// Building blocks for the "liquid glass" landing page: a slowly flowing blob background, frosted glass panels,
/// scroll-reveal, hover tilt and count-up numbers. Every animation is switched off for reduced motion.

// ---------------------------------------------------------------------------------------------
// Flowing background

/// Soft colour blobs drifting behind the page. Painted with radial gradients (no blur filter), isolated in its
/// own layer, and paused when reduced motion is on.
class LiquidBackground extends StatefulWidget {
  const LiquidBackground({super.key});

  @override
  State<LiquidBackground> createState() => _LiquidBackgroundState();
}

class _LiquidBackgroundState extends State<LiquidBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 28));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(painter: _BlobPainter(_c), size: Size.infinite),
      );
}

class _BlobPainter extends CustomPainter {
  _BlobPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  // (colour, radius as share of the shortest side, x/y orbit centre, x/y orbit size, speed, phase)
  static const _blobs = [
    (Color(0x55009DFF), 0.62, 0.12, 0.10, 0.10, 0.08, 1.0, 0.0),
    (Color(0x4D3FD0FF), 0.55, 0.88, 0.22, 0.08, 0.12, 1.0, 1.7),
    (Color(0x405B6CFF), 0.50, 0.70, 0.78, 0.12, 0.08, 2.0, 3.1),
    (Color(0x407CC4FF), 0.58, 0.18, 0.86, 0.10, 0.10, 1.0, 4.4),
    (Color(0x3300C2B8), 0.38, 0.50, 0.48, 0.18, 0.14, 1.0, 2.2),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF4F9FF), Color(0xFFEAF4FF), Color(0xFFF3F1FF)],
        ).createShader(rect),
    );
    final a = t.value * 2 * math.pi;
    final side = size.shortestSide.clamp(360.0, 1400.0);
    for (final b in _blobs) {
      final c = Offset(
        size.width * (b.$3 + b.$5 * math.sin(a * b.$7 + b.$8)),
        size.height * (b.$4 + b.$6 * math.cos(a * b.$7 + b.$8 * 0.7)),
      );
      final r = side * b.$2 * (1 + 0.06 * math.sin(a * 2 + b.$8));
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c, r, [b.$1, b.$1.withValues(alpha: 0)], const [0.0, 1.0]),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BlobPainter old) => false;
}

// ---------------------------------------------------------------------------------------------
// Glass

/// Frosted glass panel. [blur] uses a real backdrop blur (more expensive), so it is reserved for small, important
/// surfaces; without it the panel imitates glass with translucent white, a light rim and a soft shadow.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = const EdgeInsets.all(24),
    this.opacity = 0.55,
    this.blur = false,
    this.tint,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double opacity;
  final bool blur;
  final Color? tint;

  static BoxDecoration decoration({double radius = 24, double opacity = 0.55, Color? tint, bool elevated = false}) {
    final base = tint ?? Colors.white;
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          base.withValues(alpha: (opacity + 0.18).clamp(0.0, 1.0)),
          base.withValues(alpha: (opacity - 0.18).clamp(0.0, 1.0)),
        ],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: 0.75), width: 1.2),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF0B4A8B).withValues(alpha: elevated ? 0.16 : 0.08),
          blurRadius: elevated ? 44 : 30,
          offset: Offset(0, elevated ? 22 : 12),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final panel = Container(
      padding: padding,
      decoration: decoration(radius: radius, opacity: opacity, tint: tint),
      child: child,
    );
    if (!blur) return panel;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16), child: panel),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Scroll reveal

/// Provides the landing page's scroll controller to [Reveal] widgets.
class RevealScope extends InheritedWidget {
  const RevealScope({super.key, required this.controller, required super.child});

  final ScrollController controller;

  static ScrollController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RevealScope>()?.controller;

  @override
  bool updateShouldNotify(RevealScope old) => old.controller != controller;
}

/// Fades and rises its child the first time it scrolls into view. [builder] also receives whether it has been
/// revealed (used to start count-up numbers).
class Reveal extends StatefulWidget {
  const Reveal({super.key, this.child, this.builder, this.delay = Duration.zero, this.offset = 36})
      : assert(child != null || builder != null);

  final Widget? child;
  final Widget Function(BuildContext context, bool revealed)? builder;
  final Duration delay;
  final double offset;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  ScrollController? _scroll;
  bool _revealed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _revealed = true;
      _c.value = 1;
      return;
    }
    final s = RevealScope.of(context);
    if (s != _scroll) {
      _scroll?.removeListener(_check);
      _scroll = s;
      _scroll?.addListener(_check);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (_revealed || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final viewport = MediaQuery.sizeOf(context).height;
    if (top < viewport * 0.92 && top + box.size.height > 0) {
      _revealed = true;
      _scroll?.removeListener(_check);
      Future.delayed(widget.delay, () {
        if (mounted) {
          setState(() {});
          _c.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_check);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.builder != null ? widget.builder!(context, _revealed) : widget.child!;
    return AnimatedBuilder(
      animation: _c,
      child: child,
      builder: (context, child) {
        final v = Curves.easeOutCubic.transform(_c.value);
        return Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, widget.offset * (1 - v)), child: child),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Hover tilt

/// Lifts and gently tilts towards the pointer on hover (desktop). Does nothing for touch or reduced motion.
class TiltCard extends StatefulWidget {
  const TiltCard({super.key, required this.child, this.maxTilt = 0.07, this.lift = 8});

  final Widget child;
  final double maxTilt;
  final double lift;

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> {
  Offset _pos = Offset.zero; // -1..1 in each axis
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    return MouseRegion(
      onEnter: (_) => setState(() { _hover = true; }),
      onExit: (_) => setState(() {
        _hover = false;
        _pos = Offset.zero;
      }),
      onHover: (e) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) return;
        final p = e.localPosition;
        setState(() {
          _pos = Offset((p.dx / box.size.width) * 2 - 1, (p.dy / box.size.height) * 2 - 1);
        });
      },
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(end: _hover ? _pos : Offset.zero),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        builder: (context, p, child) => TweenAnimationBuilder<double>(
          tween: Tween(end: _hover ? 1 : 0),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
          builder: (context, h, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..translateByDouble(0, -widget.lift * h, 0, 1)
              ..rotateX(-p.dy * widget.maxTilt)
              ..rotateY(p.dx * widget.maxTilt),
            child: child,
          ),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Count-up number

class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, this.suffix = '', this.style});

  final int value;
  final String suffix;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Reveal(
        offset: 12,
        builder: (context, revealed) => TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: revealed || reduceMotion(context) ? value.toDouble() : 0),
          duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 1600),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => Text('${v.round()}$suffix', style: style),
        ),
      );
}

// ---------------------------------------------------------------------------------------------
// Liquid blob shape

/// A rounded organic shape whose outline slowly "breathes" ([t] in 0..1).
class BlobClipper extends CustomClipper<Path> {
  BlobClipper(this.t) : super(reclip: t);

  final Animation<double> t;

  @override
  Path getClip(Size size) {
    const points = 8;
    final a = t.value * 2 * math.pi;
    final c = size.center(Offset.zero);
    final rx = size.width / 2, ry = size.height / 2;
    final pts = <Offset>[];
    for (var i = 0; i < points; i++) {
      final ang = i / points * 2 * math.pi;
      final wobble = 0.93 + 0.05 * math.sin(a + i * 1.7) + 0.02 * math.cos(a * 2 + i);
      pts.add(c + Offset(math.cos(ang) * rx * wobble, math.sin(ang) * ry * wobble));
    }
    // Smooth closed curve through the points (Catmull-Rom converted to cubic Béziers).
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (var i = 0; i < points; i++) {
      final p0 = pts[(i - 1 + points) % points], p1 = pts[i], p2 = pts[(i + 1) % points], p3 = pts[(i + 2) % points];
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant BlobClipper old) => false;
}

/// Gradient text in the brand blues.
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.style, this.textAlign});

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => const LinearGradient(
          colors: [Color(0xFF0A5BD8), AppColors.primary, Color(0xFF22C3FF)],
        ).createShader(r),
        child: Text(text, style: style, textAlign: textAlign),
      );
}
