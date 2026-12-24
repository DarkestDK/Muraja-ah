import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/hifz_models.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';

class SectionProgressChart extends StatelessWidget {
  final HifzSection section;
  final List<SectionLog> logs; // sorted descending or any order
  final DateTime today;

  const SectionProgressChart({
    super.key,
    required this.section,
    required this.logs,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final byDate = {for (final l in logs) l.dateKey: l};
    final todayOnly = AppDateUtils.dateOnly(today);
    const windowDays = 14;
    final days = List<DateTime>.generate(
      windowDays,
      (i) => todayOnly.subtract(Duration(days: windowDays - 1 - i)),
      growable: false,
    );

    final completedCount =
        logs.where((l) => l.status == DayStatus.completed).length;
    final missedCount = logs.where((l) => l.status == DayStatus.missed).length;
    final activeRecorded = completedCount + missedCount;
    final consistencyPct = activeRecorded == 0
        ? 0
        : ((completedCount / activeRecorded) * 100).round();

    return RepaintBoundary(
      child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    '${section.title} Progress (Last 14 Days)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.emeraldLight,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$consistencyPct% Consistency',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: c.emerald,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 130,
              width: double.infinity,
              child: CustomPaint(
                painter: _SectionChartPainter(
                  days: days,
                  byDate: byDate,
                  colors: c,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AppDateUtils.formatShortDate(days.first),
                  style: TextStyle(fontSize: 10, color: c.inkMuted),
                ),
                Text(
                  'Today',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: c.inkMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  _dot(c.emerald, 'Done', c.inkMuted),
                  _dot(c.crimson, 'Missed', c.inkMuted),
                  _dot(c.gold, 'Rest', c.inkMuted),
                  _dot(c.border, 'Pending', c.inkMuted),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _dot(Color dotColor, String text, Color textColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(fontSize: 10, color: textColor),
        ),
      ],
    );
  }
}

class _SectionChartPainter extends CustomPainter {
  final List<DateTime> days;
  final Map<String, SectionLog> byDate;
  final AppColors colors;

  const _SectionChartPainter({
    required this.days,
    required this.byDate,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = days.length;
    if (n == 0) return;

    final gridPaint = Paint()
      ..color = colors.border.withValues(alpha: 0.6)
      ..strokeWidth = 1;

    for (final frac in [0.25, 0.5, 0.75, 1.0]) {
      final y = size.height * (1 - frac);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final slotWidth = size.width / n;
    final barWidth = math.max(8.0, slotWidth * 0.55);

    int cumulativeDone = 0;
    final maxAyahs = math.max(
      1,
      days.fold<int>(0, (mx, d) {
        final l = byDate[AppDateUtils.toDateKey(d)];
        return math.max(mx, l?.ayahCount ?? 0);
      }),
    );

    final trendPoints = <Offset>[];

    for (int i = 0; i < n; i++) {
      final key = AppDateUtils.toDateKey(days[i]);
      final log = byDate[key];
      final status = log?.status ?? DayStatus.pending;

      Color barColor;
      double barHeightFrac;
      switch (status) {
        case DayStatus.completed:
          barColor = colors.emerald;
          final ayahs = log?.ayahCount ?? 0;
          barHeightFrac = (0.45 + 0.55 * (ayahs / maxAyahs)).clamp(0.45, 1.0);
          cumulativeDone++;
        case DayStatus.missed:
          barColor = colors.crimson.withValues(alpha: 0.85);
          barHeightFrac = 0.25;
        case DayStatus.restDay:
          barColor = colors.gold.withValues(alpha: 0.7);
          barHeightFrac = 0.18;
        case DayStatus.pending:
          barColor = colors.border;
          barHeightFrac = 0.12;
      }

      final barHeight = size.height * barHeightFrac;
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final top = size.height - barHeight;

      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      canvas.drawRRect(rrect, Paint()..color = barColor);

      final trendY = size.height - (cumulativeDone / n) * (size.height * 0.85) - 6;
      trendPoints.add(Offset(i * slotWidth + slotWidth / 2, trendY));
    }

    if (trendPoints.length >= 2) {
      final path = Path()..moveTo(trendPoints.first.dx, trendPoints.first.dy);
      for (int i = 1; i < trendPoints.length; i++) {
        path.lineTo(trendPoints[i].dx, trendPoints[i].dy);
      }
      final linePaint = Paint()
        ..color = colors.ink.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, linePaint);

      final dotPaint = Paint()..color = colors.ink;
      for (final pt in trendPoints) {
        canvas.drawCircle(pt, 2.5, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SectionChartPainter oldDelegate) {
    if (oldDelegate.colors.emerald != colors.emerald ||
        oldDelegate.colors.border != colors.border ||
        oldDelegate.days.length != days.length ||
        oldDelegate.byDate.length != byDate.length) {
      return true;
    }
    if (days.isNotEmpty && oldDelegate.days.first != days.first) return true;
    for (final d in days) {
      final key = AppDateUtils.toDateKey(d);
      final oldLog = oldDelegate.byDate[key];
      final newLog = byDate[key];
      if (oldLog?.status != newLog?.status ||
          oldLog?.ayahCount != newLog?.ayahCount) {
        return true;
      }
    }
    return false;
  }
}
