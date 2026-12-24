import 'package:flutter/material.dart';
import '../models/hifz_models.dart';
import '../theme/app_theme.dart';

class RevisionRatioCard extends StatelessWidget {
  final Map<HifzSection, double> ratios;
  final Map<HifzSection, int> ayahsBySection;
  final List<HifzSection> enabledSections;
  final bool isPlannedPreview;

  const RevisionRatioCard({
    super.key,
    required this.ratios,
    required this.ayahsBySection,
    this.enabledSections = StudyPlan.defaultEnabledSections,
    required this.isPlannedPreview,
  });

  Color _colorFor(HifzSection section, AppColors c) {
    switch (section) {
      case HifzSection.sabaq:
        return c.emerald;
      case HifzSection.sabqi:
        return c.gold;
      case HifzSection.manzil:
        return c.manzilBlue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final active = enabledSections.isEmpty
        ? StudyPlan.defaultEnabledSections
        : enabledSections;

    final segments = <(int, Color)>[
      for (final s in active)
        if (((ratios[s] ?? 0).clamp(0.0, 1.0) * 1000).round() > 0)
          (((ratios[s] ?? 0).clamp(0.0, 1.0) * 1000).round(), _colorFor(s, c)),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Revision Ratio',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
                Text(
                  isPlannedPreview ? 'Daily Balance' : 'Revised Volume',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.inkMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 12,
                child: Row(
                  children: [
                    if (segments.isEmpty)
                      Expanded(child: Container(color: c.surfaceMuted))
                    else
                      for (int i = 0; i < segments.length; i++) ...[
                        if (i > 0) const SizedBox(width: 2),
                        Expanded(
                          flex: segments[i].$1,
                          child: Container(color: segments[i].$2),
                        ),
                      ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              alignment: active.length == 1
                  ? WrapAlignment.start
                  : WrapAlignment.spaceBetween,
              children: active.map((s) {
                final ratio = (ratios[s] ?? 0).clamp(0.0, 1.0);
                return _LegendItem(
                  color: _colorFor(s, c),
                  label: s.title,
                  percent: ratio * 100,
                  ayahs: ayahsBySection[s] ?? 0,
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final double percent;
  final int ayahs;

  const _LegendItem({
    required this.color,
    required this.label,
    required this.percent,
    required this.ayahs,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$label ${percent.toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.ink,
              ),
            ),
            Text(
              '$ayahs ayahs',
              style: TextStyle(
                fontSize: 11,
                color: c.inkMuted,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
