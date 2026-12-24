import 'package:flutter/material.dart';
import '../models/quran_models.dart';
import '../theme/app_theme.dart';

class ScriptSwitcher extends StatelessWidget {
  final QuranScript selected;
  final ValueChanged<QuranScript> onChanged;
  final bool compact;

  const ScriptSwitcher({
    super.key,
    required this.selected,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          _buildOption(
            c: c,
            script: QuranScript.uthmani,
            title: 'Uthmani Script',
            subtitle: compact ? null : '604 Pages · 15-Line',
          ),
          const SizedBox(width: 4),
          _buildOption(
            c: c,
            script: QuranScript.indopak16,
            title: '16-Line IndoPak',
            subtitle: compact ? null : '548 Pages · Pakistani',
          ),
        ],
      ),
    );
  }

  Widget _buildOption({
    required AppColors c,
    required QuranScript script,
    required String title,
    String? subtitle,
  }) {
    final isSelected = selected == script;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(script),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: EdgeInsets.symmetric(
            vertical: compact ? 8 : 10,
            horizontal: 10,
          ),
          decoration: BoxDecoration(
            color: isSelected ? c.emeraldButton : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: compact ? 12 : 13,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : c.ink,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.85)
                        : c.inkMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
