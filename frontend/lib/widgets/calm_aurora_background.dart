import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Slow-drifting organic sage & seafoam aurora backdrop for a calm, relaxing feel.
class CalmAuroraBackground extends StatefulWidget {
  final Widget child;
  const CalmAuroraBackground({super.key, required this.child});

  @override
  State<CalmAuroraBackground> createState() => _CalmAuroraBackgroundState();
}

class _CalmAuroraBackgroundState extends State<CalmAuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) => CustomPaint(
              painter: _AuroraPainter(_ctrl.value),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _AuroraPainter extends CustomPainter {
  final double progress;
  _AuroraPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFF3F9F5), Color(0xFFEAF4EE), Color(0xFFF6FAF7)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), basePaint);

    final t = progress * 2 * math.pi;

    // Orb 1: soft sage top-left drift
    final c1 = Offset(
      size.width * (0.2 + 0.08 * math.sin(t)),
      size.height * (0.14 + 0.05 * math.cos(t)),
    );
    _drawSoftOrb(canvas, c1, size.width * 0.55, const Color(0xFF9AD4B7), 0.24);

    // Orb 2: warm mint middle-right drift
    final c2 = Offset(
      size.width * (0.85 + 0.07 * math.cos(t + 1.4)),
      size.height * (0.45 + 0.06 * math.sin(t + 1.4)),
    );
    _drawSoftOrb(canvas, c2, size.width * 0.5, const Color(0xFF72C09C), 0.18);

    // Orb 3: pale eucalyptus bottom drift
    final c3 = Offset(
      size.width * (0.35 + 0.1 * math.sin(t * 0.8 + 2.5)),
      size.height * (0.86 + 0.04 * math.cos(t)),
    );
    _drawSoftOrb(canvas, c3, size.width * 0.6, const Color(0xFFB4E2C9), 0.22);

    // Gentle rolling botanical wave along top/bottom
    final wavePaint = Paint()
      ..color = const Color(0xFF28A366).withValues(alpha: 0.045)
      ..style = PaintingStyle.fill;
    final path = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 24) {
      final y = size.height * 0.82 +
          18 * math.sin((x / size.width) * 2 * math.pi + t) +
          10 * math.cos((x / size.width) * 3 * math.pi - t);
      path.lineTo(x, y);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, wavePaint);
  }

  void _drawSoftOrb(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    double opacity,
  ) {
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: opacity),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
