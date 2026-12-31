import 'package:flutter/material.dart';
import '../models/hifz_models.dart';
import '../services/app_state.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/progress_ring.dart';
import '../widgets/revision_ratio_bar.dart';
import 'quran_reader_screen.dart';
import 'settings_screen.dart';

class HomeDashboardScreen extends StatelessWidget {
  final AppState state;
  final ValueChanged<int> onSelectTab;

  const HomeDashboardScreen({
    super.key,
    required this.state,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final target = state.todayTarget;
    final plan = state.plan!;
    final isRest = target?.isRestDay ?? false;
    final todayMaghrib = state.todayMaghribTime;
    final maghribStr = todayMaghrib != null
        ? AppDateUtils.formatTimeOfDayMinutes(
            todayMaghrib.hour * 60 + todayMaghrib.minute,
          )
        : '';

    final enabledSections = state.enabledSections;
    final showRevisionRatio = enabledSections.length > 1;
    final incompleteSections = enabledSections
        .where(
          (s) =>
              state.hasTargetToday(s) &&
              state.statusForToday(s) != DayStatus.completed,
        )
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Muraja\'ah'),
            Text(
              AppDateUtils.formatFullDate(state.now),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: c.inkMuted,
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<AppThemePreference>(
            tooltip: 'Theme',
            icon: Icon(
              state.themePreference == AppThemePreference.dark
                  ? Icons.dark_mode_rounded
                  : state.themePreference == AppThemePreference.light
                      ? Icons.light_mode_rounded
                      : Icons.brightness_auto_rounded,
            ),
            onSelected: state.setThemePreference,
            itemBuilder: (_) => AppThemePreference.values
                .map(
                  (pref) => PopupMenuItem(
                    value: pref,
                    child: Row(
                      children: [
                        Icon(
                          pref == AppThemePreference.dark
                              ? Icons.dark_mode_outlined
                              : pref == AppThemePreference.light
                                  ? Icons.light_mode_outlined
                                  : Icons.brightness_auto_outlined,
                          size: 18,
                          color: state.themePreference == pref
                              ? c.emerald
                              : c.inkMuted,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          pref.label,
                          style: TextStyle(
                            fontWeight: state.themePreference == pref
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(state: state),
                ),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: state.refreshState,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (state.visibleUpdateBanner != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.emeraldLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.emerald.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.system_update_rounded, color: c.emerald),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Update Available · v${state.visibleUpdateBanner!.version}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: c.emerald,
                              ),
                            ),
                            Text(
                              'A newer release is ready on GitHub.',
                              style: TextStyle(
                                fontSize: 12,
                                color: c.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          AppState.openExternalUrl(
                            state.visibleUpdateBanner!.htmlUrl,
                          );
                        },
                        child: const Text('Update'),
                      ),
                      IconButton(
                        tooltip: 'Dismiss',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close, size: 18, color: c.inkMuted),
                        onPressed: state.dismissAvailableUpdate,
                      ),
                    ],
                  ),
                ),
              ),

            if (state.showMaghribUrgentBanner && incompleteSections.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.crimsonButton,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              MaghribAlertService.alertTitleForDate(state.now),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        MaghribAlertService.buildHardHittingMessage(
                          incompleteSections,
                          date: state.now,
                          plan: plan,
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: c.crimsonButton,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        onPressed: () {
                          final first = incompleteSections.first;
                          final tabIdx = enabledSections.indexOf(first) + 1;
                          onSelectTab(tabIdx);
                        },
                        child: Text('Open ${incompleteSections.first.title}'),
                      ),
                    ],
                  ),
                ),
              ),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    CircularProgressRing(
                      progress: state.overallQuranCompletionRatio,
                      completedAyahs: state.completedPrimaryAyahsTotal,
                      totalAyahs: state.totalPlanAyahs,
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isRest ? c.goldLight : c.emeraldLight,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              isRest
                                  ? 'Rest Day · ${AppDateUtils.weekdayName(plan.restWeekday)}'
                                  : 'Day ${(target?.activeDayIndex ?? 0) + 1} of ${plan.activeDaysTotal}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isRest ? c.amber : c.emerald,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (state.penaltiesEnabled) ...[
                            Text(
                              'Total Fine: ${state.formatFine(state.totalUnpaidFineAmount)}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: state.totalUnpaidFineAmount > 0
                                    ? c.crimson
                                    : c.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ] else ...[
                            Text(
                              'Penalty-Free',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: c.emerald,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            state.penaltiesEnabled &&
                                    state.isFirstFridayToday &&
                                    state.totalUnpaidFineAmount > 0
                                ? '1st Friday: Fine reset unlocked'
                                : 'Maghrib check at $maghribStr',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: state.penaltiesEnabled &&
                                      state.isFirstFridayToday &&
                                      state.totalUnpaidFineAmount > 0
                                  ? c.emerald
                                  : c.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (showRevisionRatio) ...[
              const SizedBox(height: 14),
              RevisionRatioCard(
                ratios: state.revisionBalanceRatios,
                enabledSections: enabledSections,
                ayahsBySection: state.completedAyahsBySection.values
                            .fold<int>(0, (a, b) => a + b) >
                        0
                    ? state.completedAyahsBySection
                    : {
                        for (final s in enabledSections)
                          s: target?.ayahCountFor(s) ?? 0,
                      },
                isPlannedPreview: state.completedAyahsBySection.values
                        .fold<int>(0, (a, b) => a + b) ==
                    0,
              ),
            ],
            const SizedBox(height: 16),

            Text(
              'Today',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 10),

            ...enabledSections.asMap().entries.map((entry) {
              final tabIdx = entry.key + 1;
              final section = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SectionDashboardCard(
                  state: state,
                  section: section,
                  target: target,
                  onOpenSection: () => onSelectTab(tabIdx),
                  onDirectJump: () {
                    if (target == null ||
                        !target.hasAssignmentFor(section) ||
                        !state.isSectionUnlocked(section)) {
                      onSelectTab(tabIdx);
                      return;
                    }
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
                          highlightEndAyah:
                              ranges != null && ranges.isNotEmpty
                                  ? ranges.last.endAyah
                                  : range.endAyah,
                          initialAyah: range.startAyah,
                          manzilRanges: ranges,
                        ),
                      ),
                    );
                  },
                ),
              );
            }),

            if (state.isDailyTargetCompleted) ...[
              const SizedBox(height: 6),
              _ExtraLessonDashboardCard(state: state),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExtraLessonDashboardCard extends StatelessWidget {
  final AppState state;

  const _ExtraLessonDashboardCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final offer = state.nextExtraLessonOffer;
    final doneToday = state.extraLessonsCompletedTodayCount;

    if (offer == null) {
      return Card(
        color: c.emeraldLight,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.verified_rounded, color: c.emerald),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  doneToday > 0
                      ? 'Daily target + $doneToday extra ${doneToday == 1 ? 'lesson' : 'lessons'} complete! All lessons in your plan are finished.'
                      : 'Daily target complete! All lessons in your plan are finished.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: c.emerald,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final summary = offer.section == HifzSection.manzil
        ? 'Para ${offer.paraId} · ${offer.ayahCount} ayahs'
        : '${state.repo.formatRangeSummary(offer.startAyah, offer.endAyah)} · ${offer.ayahCount} ayahs';

    return Card(
      color: c.emeraldLight,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 18, color: c.emerald),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    doneToday == 0
                        ? 'Daily Target Complete!'
                        : '$doneToday Extra ${doneToday == 1 ? 'Lesson' : 'Lessons'} Done Today',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: c.emerald,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Want to memorize Extra Lesson #${offer.extraNumber}? Tomorrow\'s regular lesson will still be scheduled separately.',
              style: TextStyle(fontSize: 12, color: c.ink, height: 1.35),
            ),
            const SizedBox(height: 4),
            Text(
              'Next (${offer.section.title}): $summary',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 10),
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
      ),
    );
  }
}

class _SectionDashboardCard extends StatelessWidget {
  final AppState state;
  final HifzSection section;
  final DailyTarget? target;
  final VoidCallback onOpenSection;
  final VoidCallback onDirectJump;

  const _SectionDashboardCard({
    required this.state,
    required this.section,
    required this.target,
    required this.onOpenSection,
    required this.onDirectJump,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final status = state.statusForToday(section);
    final fineAmount =
        state.penaltiesEnabled ? (state.unpaidFineAmounts[section] ?? 0.0) : 0.0;
    final hasAssignment = target != null && target!.hasAssignmentFor(section);
    final isRest = target == null || target!.isRestDay;
    final isUnlocked = state.isSectionUnlocked(section);
    final lockReason = state.sectionLockReason(section);
    final isResumed = state.isResumedToday(section);
    final isSabqiAwaitingCarryIn = section == HifzSection.sabqi &&
        state.hasSection(HifzSection.sabaq) &&
        !isRest &&
        !hasAssignment &&
        target!.hasAssignmentFor(HifzSection.sabaq);

    String summary;
    if (isRest) {
      summary = 'Rest day';
    } else if (!isUnlocked && (hasAssignment || isSabqiAwaitingCarryIn)) {
      summary = lockReason ?? 'Complete previous track to unlock';
    } else {
      switch (section) {
        case HifzSection.sabaq:
          final first = target!.effectiveSabaqRanges.first;
          final last = target!.effectiveSabaqRanges.last;
          summary =
              '${state.repo.formatRangeSummary(first.startAyah, last.endAyah)} · ${target!.sabaqTotalAyahs} ayahs';
        case HifzSection.sabqi:
          summary = target!.hasSabqi
              ? '${state.repo.formatRangeSummary(target!.sabqiRange.startAyah, target!.sabqiRange.endAyah)} · Para ${target!.sabqiParaId}'
              : 'Starts after Sabaq in Para ${target!.sabqiParaId}';
        case HifzSection.manzil:
          if (!target!.hasManzil) {
            summary = 'Starts after completing your first Para';
          } else if (target!.completedParaIds.length > 1 &&
              target!.manzilParaIds.length == 1) {
            summary =
                'Para ${target!.manzilParaIds.first} · ${target!.manzilTotalAyahs} ayahs';
          } else {
            summary =
                'Para ${target!.manzilParaIds.join(', ')} · ${target!.manzilTotalAyahs} ayahs';
          }
      }
    }

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpenSection,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          section.title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: (!isUnlocked &&
                                    !isRest &&
                                    (hasAssignment || isSabqiAwaitingCarryIn))
                                ? c.inkMuted
                                : c.ink,
                          ),
                        ),
                        if (!isRest &&
                            !hasAssignment &&
                            !isSabqiAwaitingCarryIn)
                          const _NoneBadge()
                        else if (!isRest &&
                            !isUnlocked &&
                            (hasAssignment || isSabqiAwaitingCarryIn))
                          const _LockedBadge()
                        else
                          _StatusBadge(status: status),
                        if (isResumed &&
                            isUnlocked &&
                            status != DayStatus.completed)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.goldLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Resumed',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: c.amber,
                              ),
                            ),
                          ),
                        if (fineAmount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.crimsonLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              state.formatFineCompact(fineAmount),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: c.crimson,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      summary,
                      style: TextStyle(
                        fontSize: 13,
                        color: c.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasAssignment && isUnlocked)
                IconButton(
                  tooltip: 'Read ${section.title}',
                  icon: Icon(
                    Icons.menu_book_rounded,
                    color: c.emerald,
                  ),
                  onPressed: onDirectJump,
                )
              else if (!isRest &&
                  !isUnlocked &&
                  (hasAssignment || isSabqiAwaitingCarryIn))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 20,
                    color: c.inkMuted,
                  ),
                ),
              Icon(Icons.chevron_right, color: c.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _LockedBadge extends StatelessWidget {
  const _LockedBadge();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, size: 10, color: c.inkMuted),
          const SizedBox(width: 3),
          Text(
            'Locked',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: c.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoneBadge extends StatelessWidget {
  const _NoneBadge();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        'None',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: c.inkMuted,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final DayStatus status;

  const _StatusBadge({required this.status});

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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
