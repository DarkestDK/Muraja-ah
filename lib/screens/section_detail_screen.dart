import 'package:flutter/material.dart';
import '../models/hifz_models.dart';
import '../services/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/completion_confirm_dialog.dart';
import '../widgets/section_progress_chart.dart';
import 'quran_reader_screen.dart';

class SectionDetailScreen extends StatefulWidget {
  final AppState state;
  final HifzSection section;

  const SectionDetailScreen({
    super.key,
    required this.state,
    required this.section,
  });

  @override
  State<SectionDetailScreen> createState() => _SectionDetailScreenState();
}

class _SectionDetailScreenState extends State<SectionDetailScreen> {
  static const int _historyPageSize = 7;
  int _visibleHistoryCount = _historyPageSize;

  AppState get state => widget.state;
  HifzSection get section => widget.section;

  @override
  void didUpdateWidget(covariant SectionDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section) {
      _visibleHistoryCount = _historyPageSize;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final target = state.todayTarget;
    final isRest = target?.isRestDay ?? false;
    final hasAssignment = target != null && target.hasAssignmentFor(section);
    final isUnlocked = state.isSectionUnlocked(section);
    final lockReason = state.sectionLockReason(section);
    final isSabqiAwaitingCarryIn = section == HifzSection.sabqi &&
        state.hasSection(HifzSection.sabaq) &&
        !isRest &&
        !hasAssignment &&
        target != null &&
        target.hasAssignmentFor(HifzSection.sabaq);
    final isResumed = state.isResumedToday(section);
    final todayStatus = state.statusForToday(section);
    final isCompletedToday = todayStatus == DayStatus.completed;
    final fineAmount = state.unpaidFineAmounts[section] ?? 0.0;
    final logs = state.logsForSection(section);
    final visibleLogs = logs.take(_visibleHistoryCount).toList(growable: false);
    final hasMoreLogs = logs.length > _visibleHistoryCount;
    final isFirstFriday = state.isFirstFridayToday;
    final nextFriday = state.nextFirstFriday;

    final completedDays =
        logs.where((l) => l.status == DayStatus.completed).length;
    final missedDays = logs.where((l) => l.status == DayStatus.missed).length;
    final restDays = logs.where((l) => l.status == DayStatus.restDay).length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(section.title),
            Text(
              section.subtitle,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: c.inkMuted,
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Today\'s Target',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: c.inkMuted,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isResumed && !isCompletedToday)
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: c.goldLight,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Resumed',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: c.amber,
                                ),
                              ),
                            ),
                          if (target != null &&
                              !isRest &&
                              !hasAssignment &&
                              !isSabqiAwaitingCarryIn)
                            const _NoneChip()
                          else if (!isRest &&
                              !isUnlocked &&
                              (hasAssignment || isSabqiAwaitingCarryIn))
                            const _LockedChip()
                          else
                            _StatusChip(status: todayStatus),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (target == null || isRest)
                    Text(
                      'Rest day. No target assigned today.',
                      style: TextStyle(fontSize: 14, color: c.ink),
                    )
                  else if (!hasAssignment && !isSabqiAwaitingCarryIn)
                    Text(
                      _emptyAssignmentMessage(),
                      style: TextStyle(fontSize: 14, color: c.ink),
                    )
                  else ...[
                    if (!isUnlocked) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: c.surfaceMuted,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.border),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.lock_outline, size: 16, color: c.inkMuted),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                lockReason ??
                                    'Complete the previous track to unlock ${section.title}.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: c.inkMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (isResumed && !isCompletedToday) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: c.goldLight,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: c.gold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          'Resuming unfinished ${section.title}. Complete this target to move ahead.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: c.amber,
                          ),
                        ),
                      ),
                    ],
                    if (isSabqiAwaitingCarryIn && !isUnlocked)
                      Text(
                        _emptyAssignmentMessage(),
                        style: TextStyle(fontSize: 14, color: c.ink),
                      )
                    else ...[
                      Text(
                        _targetHeadline(target),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _targetDetails(target),
                        style: TextStyle(
                          fontSize: 13,
                          color: c.inkMuted,
                        ),
                      ),
                    ],
                    if (section == HifzSection.sabqi &&
                        !isUnlocked &&
                        hasAssignment) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Today\'s Sabaq will join this review after completion.',
                        style: TextStyle(
                          fontSize: 12,
                          color: c.inkMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: (!isUnlocked || !hasAssignment)
                            ? null
                            : () => _jumpToTarget(context, target),
                        icon: Icon(
                          isUnlocked
                              ? Icons.menu_book_rounded
                              : Icons.lock_outline,
                          size: 18,
                        ),
                        label: Text('Read ${section.title}'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (isCompletedToday) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 14,
                        ),
                        decoration: BoxDecoration(
                          color: c.emeraldLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_circle, size: 18, color: c.emerald),
                            const SizedBox(width: 8),
                            Text(
                              'Completed Today',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: c.emerald,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (state.isDailyTargetCompleted &&
                          state.nextExtraLessonOffer?.section == section) ...[
                        const SizedBox(height: 10),
                        _ExtraLessonSectionBanner(
                          state: state,
                          offer: state.nextExtraLessonOffer!,
                        ),
                      ],
                    ] else
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: (!isUnlocked || !hasAssignment)
                              ? null
                              : () async {
                                  final confirmed = await confirmMarkComplete(
                                    context,
                                    state,
                                    section,
                                  );
                                  if (!confirmed) return;
                                  await state.markTodayCompleted(section);
                                  if (!context.mounted) return;
                                  final nextOffer = state.nextExtraLessonOffer;
                                  if (state.isDailyTargetCompleted &&
                                      nextOffer != null) {
                                    ScaffoldMessenger.of(context)
                                      ..clearSnackBars()
                                      ..showSnackBar(
                                        SnackBar(
                                          duration: const Duration(seconds: 4),
                                          content: Text(
                                            'Daily target complete! Ready for Extra Lesson #${nextOffer.extraNumber}?',
                                          ),
                                          action: SnackBarAction(
                                            label: 'Memorize',
                                            onPressed: () {
                                              Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      QuranReaderScreen(
                                                    state: state,
                                                    section: nextOffer.section,
                                                    initialAyah:
                                                        nextOffer.startAyah,
                                                    highlightStartAyah:
                                                        nextOffer.startAyah,
                                                    highlightEndAyah:
                                                        nextOffer.endAyah,
                                                    manzilRanges:
                                                        nextOffer.ranges,
                                                    extraLessonOffer: nextOffer,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      );
                                  }
                                },
                          icon: Icon(
                            isUnlocked
                                ? Icons.radio_button_unchecked
                                : Icons.lock_outline,
                            color: c.inkMuted,
                          ),
                          label: Text('Mark ${section.title} Complete'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),

          if (state.penaltiesEnabled) ...[
            const SizedBox(height: 14),
            Card(
              color: fineAmount > 0 ? c.crimsonLight : c.surface,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${section.title} Fine',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: fineAmount > 0 ? c.crimson : c.ink,
                          ),
                        ),
                        Text(
                          state.formatFine(fineAmount),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: fineAmount > 0 ? c.crimson : c.emerald,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${state.formatFine(state.penaltyAmount)} added for each missed active day.',
                      style: TextStyle(
                        fontSize: 12,
                        color: c.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isFirstFriday && fineAmount > 0
                              ? c.crimsonButton
                              : c.surfaceMuted,
                          foregroundColor: isFirstFriday && fineAmount > 0
                              ? Colors.white
                              : c.inkMuted,
                        ),
                        onPressed: isFirstFriday && fineAmount > 0
                            ? () => _confirmClearFine(context, fineAmount)
                            : null,
                        icon: Icon(
                          isFirstFriday ? Icons.lock_open : Icons.lock_outline,
                          size: 18,
                        ),
                        label: Text(
                          fineAmount <= 0
                              ? 'No Fines'
                              : isFirstFriday
                                  ? 'Reset Fine · ${state.formatFine(fineAmount)}'
                                  : 'Unlocks ${AppDateUtils.formatShortDate(nextFriday)}',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),

          SectionProgressChart(
            section: section,
            logs: logs,
            today: state.now,
          ),
          const SizedBox(height: 14),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'History',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _statPill(
                        'Done',
                        '$completedDays',
                        c.emeraldLight,
                        c.emerald,
                      ),
                      const SizedBox(width: 8),
                      _statPill(
                        'Missed',
                        '$missedDays',
                        c.crimsonLight,
                        c.crimson,
                      ),
                      const SizedBox(width: 8),
                      _statPill('Rest', '$restDays', c.goldLight, c.amber),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (visibleLogs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No records yet.',
                        style: TextStyle(fontSize: 13, color: c.inkMuted),
                      ),
                    )
                  else ...[
                    ...visibleLogs.map((log) {
                      final dt = AppDateUtils.fromDateKey(log.dateKey);
                      return Column(
                        children: [
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        AppDateUtils.formatFullDate(dt),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: c.ink,
                                        ),
                                      ),
                                      if (log.ayahCount > 0)
                                        Text(
                                          '${log.ayahCount} ayahs',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: c.inkMuted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Row(
                                  children: [
                                    if (log.status == DayStatus.missed &&
                                        state.penaltiesEnabled)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: Text(
                                          '+${state.formatFineCompact(state.penaltyAmount)}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: c.crimson,
                                          ),
                                        ),
                                      ),
                                    _StatusChip(status: log.status),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }),
                    if (hasMoreLogs) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () {
                            setState(() {
                              _visibleHistoryCount += _historyPageSize;
                            });
                          },
                          child: const Text('Previous'),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _emptyAssignmentMessage() {
    switch (section) {
      case HifzSection.sabaq:
        return 'No Sabaq assigned today.';
      case HifzSection.sabqi:
        return 'Complete today\'s Sabaq first to begin Sabqi review.';
      case HifzSection.manzil:
        return 'Manzil begins after completing your first Para.';
    }
  }

  String _targetHeadline(DailyTarget target) {
    switch (section) {
      case HifzSection.sabaq:
        final first = target.effectiveSabaqRanges.first;
        final last = target.effectiveSabaqRanges.last;
        return state.repo.formatRangeSummary(first.startAyah, last.endAyah);
      case HifzSection.sabqi:
        final para = state.repo.paraById(target.sabqiParaId);
        return 'Para ${para.id} · ${para.nameAr}';
      case HifzSection.manzil:
        if (target.manzilParaIds.length == 1) {
          final para = state.repo.paraById(target.manzilParaIds.first);
          return 'Para ${para.id} · ${para.nameAr}';
        }
        return 'Paras ${target.manzilParaIds.join(', ')}';
    }
  }

  String _targetDetails(DailyTarget target) {
    switch (section) {
      case HifzSection.sabaq:
        final first = target.effectiveSabaqRanges.first;
        final para = state.repo.paraForAyah(first.startAyah);
        final page = state.repo.pageNumberForAyah(
          first.startAyah,
          state.selectedScript,
        );
        return '${target.sabaqTotalAyahs} ayahs · Para ${para.id} · Page $page';
      case HifzSection.sabqi:
        final page = state.repo.pageNumberForAyah(
          target.sabqiRange.startAyah,
          state.selectedScript,
        );
        final summary = state.repo.formatRangeSummary(
          target.sabqiRange.startAyah,
          target.sabqiRange.endAyah,
        );
        return '${target.sabqiRange.ayahCount} ayahs · $summary · Page $page';
      case HifzSection.manzil:
        final firstStart = target.manzilRanges.isNotEmpty
            ? target.manzilRanges.first.startAyah
            : 0;
        final page =
            state.repo.pageNumberForAyah(firstStart, state.selectedScript);
        return '${target.manzilTotalAyahs} ayahs · Page $page';
    }
  }

  void _jumpToTarget(BuildContext context, DailyTarget target) {
    final range = target.rangeFor(section);
    final ranges = section == HifzSection.manzil
        ? target.manzilRanges
        : section == HifzSection.sabaq
            ? target.effectiveSabaqRanges
            : null;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuranReaderScreen(
          state: state,
          section: section,
          highlightStartAyah: range.startAyah,
          highlightEndAyah: ranges != null && ranges.isNotEmpty
              ? ranges.last.endAyah
              : range.endAyah,
          initialAyah: range.startAyah,
          manzilRanges: ranges,
        ),
      ),
    );
  }

  Future<void> _confirmClearFine(
    BuildContext context,
    double fineAmount,
  ) async {
    final formatted = state.formatFine(fineAmount);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset ${section.title} Fine?'),
        content: Text(
          'Your $formatted balance will be reset.\n\n'
          'Consider giving this amount in charity, or supporting the developer voluntarily if the app helps your revision.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              AppState.openExternalUrl(AppState.developerGithubUrl);
            },
            child: const Text('Contact'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset Fine'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await state.clearFinesForSection(section);
    }
  }

  Widget _statPill(String label, String val, Color bg, Color fg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              val,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LockedChip extends StatelessWidget {
  const _LockedChip();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, size: 11, color: c.inkMuted),
          const SizedBox(width: 4),
          Text(
            'Locked',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: c.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoneChip extends StatelessWidget {
  const _NoneChip();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'None',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: c.inkMuted,
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final DayStatus status;

  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (bg, fg) = switch (status) {
      DayStatus.completed => (c.emeraldLight, c.emerald),
      DayStatus.missed => (c.crimsonLight, c.crimson),
      DayStatus.restDay => (c.goldLight, c.amber),
      DayStatus.pending => (c.surfaceMuted, c.inkMuted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _ExtraLessonSectionBanner extends StatelessWidget {
  final AppState state;
  final ExtraLessonOffer offer;

  const _ExtraLessonSectionBanner({
    required this.state,
    required this.offer,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final summary = offer.section == HifzSection.manzil
        ? 'Para ${offer.paraId} · ${offer.ayahCount} ayahs'
        : '${state.repo.formatRangeSummary(offer.startAyah, offer.endAyah)} · ${offer.ayahCount} ayahs';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.emerald.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Extra Lesson #${offer.extraNumber}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: c.emerald,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            summary,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => QuranReaderScreen(
                          state: state,
                          section: offer.section,
                          initialAyah: offer.startAyah,
                          highlightStartAyah: offer.startAyah,
                          highlightEndAyah: offer.endAyah,
                          manzilRanges: offer.ranges,
                          extraLessonOffer: offer,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.menu_book_rounded, size: 17),
                  label: const Text('Memorize Next'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  await state.completeNextExtraLesson();
                },
                child: const Text('Mark Done'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
