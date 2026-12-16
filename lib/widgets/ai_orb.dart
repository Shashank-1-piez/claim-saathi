import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// What the orb is doing — drives its energy and colour tint.
enum OrbMode { idle, listening, thinking, speaking }

/// A living, breathing AI presence. It gently morphs on its own and reacts to
/// the caller's real voice level while listening. Hand-painted, ~60fps.
class AiOrb extends StatefulWidget {
  const AiOrb({
    super.key,
    required this.colors,
    required this.mode,
    this.level,
    this.size = 220,
  });

  final List<Color> colors; // the business gradient
  final OrbMode mode;
  final ValueListenable<double>? level; // 0..1 live mic amplitude
  final double size;

  @override
  State<AiOrb> createState() => _AiOrbState();
}

class _AiOrbState extends State<AiOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  double _eased = 0; // smoothed amplitude

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double get _activity {
    switch (widget.mode) {
      case OrbMode.idle:
        return 0.35;
      case OrbMode.listening:
        return 0.55;
      case OrbMode.thinking:
        return 0.9;
      case OrbMode.speaking:
        return 0.85;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final target = widget.level?.value ?? 0;
          _eased += (target - _eased) * 0.18; // smooth decay
          return CustomPaint(
            painter: _OrbPainter(
              t: _c.value * 2 * math.pi,
              colors: widget.colors,
              activity: _activity,
              level: widget.mode == OrbMode.listening ? _eased : 0,
              spinning: widget.mode == OrbMode.thinking,
            ),
          );
        },
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.t,
    required this.colors,
    required this.activity,
    required this.level,
    required this.spinning,
  });

  final double t;
  final List<Color> colors;
  final double activity;
  final double level;
  final bool spinning;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final baseR = size.width * 0.30;
    final breathe = 1 + 0.04 * math.sin(t) + level * 0.10;
    final R = baseR * breathe;

    // ---- outer glow ----
    final glowR = R * 1.85;
    final glowPaint = Paint()
      ..shader = RadialGradient(colors: [
        colors.last.withValues(alpha: 0.55 + level * 0.35),
        colors.first.withValues(alpha: 0.0),
      ]).createShader(Rect.fromCircle(center: center, radius: glowR))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26);
    canvas.drawCircle(center, glowR, glowPaint);

    // ---- the blob ----
    final path = _blobPath(center, R);
    final fill = Paint()
      ..shader = LinearGradient(
        colors: colors,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromCircle(center: center, radius: R * 1.2));
    canvas.drawPath(path, fill);

    // ---- inner sphere highlight (top-left light) ----
    canvas.save();
    canvas.clipPath(path);
    final hi = Offset(center.dx - R * 0.35, center.dy - R * 0.4);
    final highlight = Paint()
      ..shader = RadialGradient(colors: [
        Colors.white.withValues(alpha: 0.5),
        Colors.white.withValues(alpha: 0.0),
      ]).createShader(Rect.fromCircle(center: hi, radius: R * 0.95));
    canvas.drawCircle(hi, R * 0.95, highlight);

    // subtle depth on the far side
    final shade = Paint()
      ..shader = RadialGradient(colors: [
        Colors.black.withValues(alpha: 0.28),
        Colors.black.withValues(alpha: 0.0),
      ]).createShader(Rect.fromCircle(
          center: Offset(center.dx + R * 0.4, center.dy + R * 0.45),
          radius: R * 1.1));
    canvas.drawCircle(
        Offset(center.dx + R * 0.4, center.dy + R * 0.45), R * 1.1, shade);
    canvas.restore();

    // ---- bright rim ----
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.22),
    );
  }

  Path _blobPath(Offset c, double R) {
    const n = 160;
    final path = Path();
    final spin = spinning ? t * 0.9 : 0.0;
    for (int i = 0; i <= n; i++) {
      final th = i / n * 2 * math.pi;
      // Seamless loop: integer time coefficients.
      final wobble = 0.055 * math.sin(3 * th + 2 * t + spin) +
          0.040 * math.sin(5 * th - 1 * t) +
          0.028 * math.sin(7 * th + 3 * t);
      final r = R * (1 + wobble * (0.5 + activity + level * 1.2));
      final p = Offset(c.dx + math.cos(th) * r, c.dy + math.sin(th) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(_OrbPainter old) => true;
}
