import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class CircularProgressRing extends StatelessWidget {
  final double progress; // 0.0..1.0
  final int completedAyahs;
  final int totalAyahs;
  final double size;

  const CircularProgressRing({
    super.key,
    required this.progress,
    required this.completedAyahs,
    required this.totalAyahs,
    this.size = 136,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final clamped = progress.clamp(0.0, 1.0);
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: clamped),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, animatedProgress, _) {
          final pct = animatedProgress * 100;
          final pctLabel = pct >= 10 || pct == 0
              ? '${pct.toStringAsFixed(1)}%'
              : '${pct.toStringAsFixed(2)}%';
          return CustomPaint(
            painter: _RingPainter(
              progress: animatedProgress,
              trackColor: c.surfaceMuted,
              arcColor: c.emerald,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    pctLabel,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: c.ink,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$completedAyahs / $totalAyahs',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: c.inkMuted,
                    ),
                  ),
                  Text(
                    'Ayahs',
                    style: TextStyle(
                      fontSize: 10,
                      color: c.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color arcColor;

  const _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.arcColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 12.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final arcPaint = Paint()
        ..color = arcColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      final rect = Rect.fromCircle(center: center, radius: radius);
      final sweep = 2 * math.pi * progress;
      canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.arcColor != arcColor;
}
