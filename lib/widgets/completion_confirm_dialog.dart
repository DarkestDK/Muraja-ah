import 'package:flutter/material.dart';
import '../models/hifz_models.dart';
import '../services/app_state.dart';
import '../theme/app_theme.dart';

/// Prompts the user before marking [section] complete, warning that it cannot
/// be undone, with a persistent "Don't show this again" checkbox.
Future<bool> confirmMarkComplete(
  BuildContext context,
  AppState state,
  HifzSection section,
) async {
  if (state.skipCompleteConfirm) return true;
  final c = AppColors.of(context);
  bool dontShowAgain = false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Text('Complete ${section.title}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Once marked complete, this cannot be undone.',
              style: TextStyle(fontSize: 14, color: c.inkMuted, height: 1.4),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setDialogState(() => dontShowAgain = !dontShowAgain),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Checkbox(
                      value: dontShowAgain,
                      activeColor: c.emeraldButton,
                      onChanged: (v) =>
                          setDialogState(() => dontShowAgain = v ?? false),
                    ),
                    Expanded(
                      child: Text(
                        'Don\'t show this again',
                        style: TextStyle(fontSize: 13, color: c.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mark Complete'),
          ),
        ],
      ),
    ),
  );

  if (confirmed == true) {
    if (dontShowAgain) {
      await state.setSkipCompleteConfirm(true);
    }
    return true;
  }
  return false;
}
