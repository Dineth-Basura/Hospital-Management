import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../core/theme/app_colors.dart';

/// True when the platform asks for reduced motion. Every animation in the app checks this.
bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Fade + slight rise used for cards, rows and sections. Staggered by [index]; disabled for reduced motion.
class EntranceMotion extends StatelessWidget {
  const EntranceMotion({super.key, required this.child, this.index = 0, this.offset = 0.06});

  final Widget child;
  final int index;
  final double offset;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    // Cap the stagger so long lists do not keep animating for seconds.
    final delay = (45 * math.min(index, 12)).ms;
    return child
        .animate()
        .fadeIn(duration: 340.ms, delay: delay, curve: Curves.easeOut)
        .slideY(begin: offset, end: 0, duration: 340.ms, delay: delay, curve: Curves.easeOutCubic);
  }
}

/// Lifts its child slightly and deepens the shadow on mouse hover.
class HoverLift extends StatefulWidget {
  const HoverLift({super.key, required this.child, this.radius = 16, this.lift = 4, this.color, this.onTap,
      this.border = true});

  final Widget child;
  final double radius;
  final double lift;
  final Color? color;
  final VoidCallback? onTap;
  final bool border;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? AppColors.primary;
    final up = _hover && !reduceMotion(context);
    return MouseRegion(
      onEnter: (_) => setState(() { _hover = true; }),
      onExit: (_) => setState(() { _hover = false; }),
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, up ? -widget.lift : 0, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(widget.radius),
          border: widget.border ? Border.all(color: _hover ? c.withValues(alpha: 0.35) : AppColors.border) : null,
          boxShadow: [
            BoxShadow(
              color: c.withValues(alpha: _hover ? 0.13 : 0.04),
              blurRadius: _hover ? 22 : 10,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(widget.radius),
            onTap: widget.onTap,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Slowly drifting brand gradient used behind the login and register brand panels.
class AnimatedBrandGradient extends StatefulWidget {
  const AnimatedBrandGradient({super.key, this.child});

  final Widget? child;

  @override
  State<AnimatedBrandGradient> createState() => _AnimatedBrandGradientState();
}

class _AnimatedBrandGradientState extends State<AnimatedBrandGradient> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 12));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = Curves.easeInOut.transform(_c.value);
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1 + t, -1),
                end: Alignment(1, 1 - t),
                colors: [
                  const Color(0xFF0B2A44).withValues(alpha: 0.93),
                  Color.lerp(AppColors.primaryDark, AppColors.primary, t)!.withValues(alpha: 0.78),
                  AppColors.accent.withValues(alpha: 0.62),
                ],
                stops: [0, 0.55 + 0.15 * t, 1],
              ),
            ),
            child: child,
          );
        },
        child: widget.child,
      );
}

/// Animated circular check mark shown after a successful save or registration.
class SuccessCheck extends StatefulWidget {
  const SuccessCheck({super.key, this.size = 84, this.color = AppColors.success});

  final double size;
  final Color color;

  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final circle = Curves.easeOutBack.transform((_c.value / 0.55).clamp(0, 1));
          final tick = Curves.easeOut.transform(((_c.value - 0.4) / 0.6).clamp(0, 1));
          return Transform.scale(
            scale: 0.6 + 0.4 * circle,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: 0.12 * circle.clamp(0, 1)),
              ),
              child: CustomPaint(painter: _CheckPainter(widget.color, circle.clamp(0, 1), tick)),
            ),
          );
        },
      );
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.color, this.ring, this.tick);

  final Color color;
  final double ring;
  final double tick;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.07;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final r = Rect.fromLTWH(stroke, stroke, size.width - 2 * stroke, size.height - 2 * stroke);
    canvas.drawArc(r, -math.pi / 2, 2 * math.pi * ring, false, p);
    if (tick <= 0) return;
    final a = Offset(size.width * 0.29, size.height * 0.52);
    final b = Offset(size.width * 0.44, size.height * 0.66);
    final c = Offset(size.width * 0.72, size.height * 0.38);
    final path = Path()..moveTo(a.dx, a.dy);
    final first = (tick / 0.4).clamp(0.0, 1.0);
    path.lineTo(a.dx + (b.dx - a.dx) * first, a.dy + (b.dy - a.dy) * first);
    if (tick > 0.4) {
      final second = ((tick - 0.4) / 0.6).clamp(0.0, 1.0);
      path.lineTo(b.dx + (c.dx - b.dx) * second, b.dy + (c.dy - b.dy) * second);
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.ring != ring || old.tick != tick;
}

/// Shows a short animated "saved" confirmation over the page, then closes by itself.
Future<void> showSavedAnimation(BuildContext context, {String message = 'Saved'}) async {
  final nav = Navigator.of(context, rootNavigator: true);
  var open = true;
  final future = showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: message,
    barrierColor: Colors.black12,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, _, _) => Center(
      child: Material(
        color: Colors.white,
        elevation: 12,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SuccessCheck(size: 72),
            const SizedBox(height: 14),
            Text(message, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          ]),
        ),
      ),
    ),
  ).whenComplete(() => open = false);
  await Future<void>.delayed(const Duration(milliseconds: 1100));
  if (open && nav.mounted) nav.pop();
  await future;
}

/// Pulsing placeholder block for skeleton loaders.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 14, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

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
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final x = -1.5 + 3 * _c.value;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              gradient: LinearGradient(
                begin: Alignment(x - 1, 0),
                end: Alignment(x + 1, 0),
                colors: const [Color(0xFFEAF1F8), Color(0xFFF6FAFE), Color(0xFFEAF1F8)],
              ),
            ),
          );
        },
      );
}

/// Skeleton for a list or table: [rows] lines with an avatar and two text bars.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.rows = 6, this.padding = const EdgeInsets.all(20)});

  final int rows;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Column(children: [
          for (var i = 0; i < rows; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                const Skeleton(width: 36, height: 36, radius: 18),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FractionallySizedBox(widthFactor: 0.55 + 0.08 * (i % 4), child: const Skeleton(height: 12)),
                    const SizedBox(height: 8),
                    const FractionallySizedBox(widthFactor: 0.35, child: Skeleton(height: 10)),
                  ]),
                ),
                const SizedBox(width: 14),
                const Skeleton(width: 70, height: 22, radius: 11),
              ]),
            ),
        ]),
      );
}

/// Skeleton for a dashboard: a row of KPI tiles and two chart panels.
class SkeletonDashboard extends StatelessWidget {
  const SkeletonDashboard({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = (c.maxWidth / 260).floor().clamp(1, 6);
        final w = (c.maxWidth - 16 * (cols - 1)) / cols;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 16, runSpacing: 16, children: [
            for (var i = 0; i < cols * (cols < 3 ? 2 : 1); i++)
              SizedBox(
                width: w,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(children: [
                      const Skeleton(width: 48, height: 48, radius: 14),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                          Skeleton(height: 10, width: 90),
                          SizedBox(height: 10),
                          Skeleton(height: 18, width: 60),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          if (c.maxWidth >= 1000)
            const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _SkeletonPanel()),
              SizedBox(width: 16),
              Expanded(child: _SkeletonPanel()),
            ])
          else ...const [_SkeletonPanel(), SizedBox(height: 16), _SkeletonPanel()],
        ]);
      });
}

class _SkeletonPanel extends StatelessWidget {
  const _SkeletonPanel();

  @override
  Widget build(BuildContext context) => const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Skeleton(height: 14, width: 160),
            SizedBox(height: 20),
            Skeleton(height: 200),
          ]),
        ),
      );
}
