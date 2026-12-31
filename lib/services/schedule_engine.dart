import '../models/hifz_models.dart';
import '../utils/date_utils.dart';
import 'quran_repository.dart';

class ScheduleEngine {
  static const int totalQuranAyahs = QuranRepository.totalAyahs; // 6236

  /// Number of ayahs already memorized given [priorMemorizedParas] (0..30).
  static int priorMemorizedAyahCount(
    int priorMemorizedParas,
    QuranRepository repo,
  ) {
    final clamped = priorMemorizedParas.clamp(0, QuranRepository.totalParas);
    if (clamped <= 0) return 0;
    if (clamped >= QuranRepository.totalParas) return totalQuranAyahs;
    return repo.paraById(clamped).endAyah + 1;
  }

  /// Starting 0-based ayah index for Sabaq given [priorMemorizedParas].
  /// When 30 Paras are already memorized and Sabaq is enabled (re-memorization),
  /// Sabaq starts back at ayah 0.
  static int startOffsetForSabaq(
    int priorMemorizedParas,
    QuranRepository repo,
  ) {
    final clamped = priorMemorizedParas.clamp(0, QuranRepository.totalParas);
    if (clamped <= 0 || clamped >= QuranRepository.totalParas) return 0;
    return repo.paraById(clamped).endAyah + 1;
  }

  /// Remaining ayahs to memorize in a Sabaq plan.
  static int remainingAyahsForPlan(
    int priorMemorizedParas,
    QuranRepository repo,
  ) {
    final offset = startOffsetForSabaq(priorMemorizedParas, repo);
    return (totalQuranAyahs - offset).clamp(1, totalQuranAyahs);
  }

  /// Total ayah count covered by [selectedParaIds].
  static int totalAyahsForParas(
    List<int> selectedParaIds,
    QuranRepository repo,
  ) {
    final safe = StudyPlan.normalizeSelectedParas(selectedParaIds);
    int total = 0;
    for (final id in safe) {
      total += repo.paraById(id).ayahCount;
    }
    return total.clamp(1, totalQuranAyahs);
  }

  /// Ordered list of Para IDs based on [selectedParaIds] and [direction].
  static List<int> orderedParas({
    required List<int> selectedParaIds,
    required PlanDirection direction,
  }) {
    final safe = StudyPlan.normalizeSelectedParas(selectedParaIds);
    return direction == PlanDirection.lastToFirst
        ? safe.reversed.toList(growable: false)
        : safe;
  }

  /// Flattens [orderedParaIds] into contiguous [AyahRange] blocks per Para
  /// in normal reading order within each Para.
  static List<({int paraId, int cumulativeStart, AyahRange range})>
      _paraBlocks(List<int> orderedParaIds, QuranRepository repo) {
    final blocks = <({int paraId, int cumulativeStart, AyahRange range})>[];
    int cursor = 0;
    for (final id in orderedParaIds) {
      final p = repo.paraById(id);
      blocks.add((
        paraId: id,
        cumulativeStart: cursor,
        range: AyahRange(p.startAyah, p.endAyah),
      ));
      cursor += p.ayahCount;
    }
    return blocks;
  }

  static int _globalAyahAtOffset(
    List<({int paraId, int cumulativeStart, AyahRange range})> blocks,
    int offset,
  ) {
    for (final b in blocks) {
      final count = b.range.ayahCount;
      if (offset < b.cumulativeStart + count) {
        return b.range.startAyah + (offset - b.cumulativeStart);
      }
    }
    return blocks.last.range.endAyah;
  }

  static int _paraIndexAtOffset(
    List<({int paraId, int cumulativeStart, AyahRange range})> blocks,
    int offset,
  ) {
    for (int i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      if (offset < b.cumulativeStart + b.range.ayahCount) return i;
    }
    return blocks.length - 1;
  }

  static List<AyahRange> _rangesForOffsets(
    List<({int paraId, int cumulativeStart, AyahRange range})> blocks,
    int startOffset,
    int endOffset,
  ) {
    if (endOffset < startOffset || blocks.isEmpty) return const [];
    final ranges = <AyahRange>[];
    for (final b in blocks) {
      final bStart = b.cumulativeStart;
      final bEnd = bStart + b.range.ayahCount - 1;
      if (bEnd < startOffset) continue;
      if (bStart > endOffset) break;
      final localStart =
          b.range.startAyah + ((startOffset > bStart ? startOffset : bStart) - bStart);
      final localEnd =
          b.range.startAyah + ((endOffset < bEnd ? endOffset : bEnd) - bStart);
      // Merge with previous if directly contiguous in Quran order
      if (ranges.isNotEmpty && ranges.last.endAyah + 1 == localStart) {
        final prev = ranges.removeLast();
        ranges.add(AyahRange(prev.startAyah, localEnd));
      } else {
        ranges.add(AyahRange(localStart, localEnd));
      }
    }
    return List<AyahRange>.unmodifiable(ranges);
  }

  /// Counts non-rest active study days in [startDate, startDate + targetDays).
  static int countActiveDays({
    required DateTime startDate,
    required int targetDays,
    required int restWeekday,
  }) {
    final start = AppDateUtils.dateOnly(startDate);
    int active = 0;
    for (int i = 0; i < targetDays; i++) {
      final day = start.add(Duration(days: i));
      if (day.weekday != restWeekday) {
        active++;
      }
    }
    return active < 1 ? 1 : active;
  }

  /// Counts 0-based active study day index for [targetDate] relative to [plan.startDateKey].
  /// Returns -1 if [targetDate] is a rest day.
  static int activeDayIndexForDate(StudyPlan plan, DateTime targetDate) {
    final d = AppDateUtils.dateOnly(targetDate);
    if (d.weekday == plan.restWeekday) return -1;

    final start = AppDateUtils.fromDateKey(plan.startDateKey);
    if (d.isBefore(start)) return 0;

    final totalCalendarDiff = d.difference(start).inDays;
    int activeCount = 0;
    for (int i = 0; i < totalCalendarDiff; i++) {
      final day = start.add(Duration(days: i));
      if (day.weekday != plan.restWeekday) {
        activeCount++;
      }
    }
    return activeCount;
  }

  /// Computes today's Sabaq, Sabqi, and Manzil assignment for [date] using
  /// pure schedule step index (or pointer-based resumption when [logsByDate] is supplied).
  static DailyTarget computeTargetForDate({
    required StudyPlan plan,
    required DateTime date,
    required QuranRepository repo,
    Map<String, Map<HifzSection, SectionLog>>? logsByDate,
    Map<String, List<ExtraLessonLog>>? extraLessonsByDate,
  }) {
    if (logsByDate != null) {
      return computeResumedTargetForDate(
        plan: plan,
        date: date,
        repo: repo,
        logsByDate: logsByDate,
        extraLessonsByDate: extraLessonsByDate,
      );
    }

    final d = AppDateUtils.dateOnly(date);
    final dateKey = AppDateUtils.toDateKey(d);
    final isRest = d.weekday == plan.restWeekday;

    if (isRest) {
      return DailyTarget(
        dateKey: dateKey,
        isRestDay: true,
        activeDayIndex: -1,
        sabaqRange: const AyahRange(0, -1),
        sabqiParaId: 1,
        sabqiRange: const AyahRange(0, -1),
        manzilParaIds: const [],
        manzilRanges: const [],
      );
    }

    final rawIdx = activeDayIndexForDate(plan, d);
    final ordered = plan.orderedParaIds;
    final totalPlanAyahs = totalAyahsForParas(ordered, repo);
    final n = plan.activeDaysTotal.clamp(1, totalPlanAyahs);
    final manzilOnly = !plan.hasSection(HifzSection.sabaq);
    final blocks = _paraBlocks(ordered, repo);
    final manzilParaId = _rotatedManzilParaForDay(
      rawIdx,
      n,
      repo,
      blocks: blocks,
      totalPlanAyahs: totalPlanAyahs,
      manzilOnly: manzilOnly,
    );

    return _buildTargetForStep(
      dateKey: dateKey,
      sabaqStep: rawIdx,
      activeDaysTotal: n,
      repo: repo,
      blocks: blocks,
      totalPlanAyahs: totalPlanAyahs,
      manzilParaOverride: manzilParaId,
      enabledSections: plan.enabledSections,
      orderedParaIds: ordered,
    );
  }

  /// Pointer-based resumption: replays active study days from [plan.startDateKey]
  /// up to [date] using [logsByDate]. Any missed/incomplete section stays pinned
  /// to its exact unfinished assignment as a single daily item (no stacking) until
  /// completed, and rest days incur zero advancement or stacking.
  static DailyTarget computeResumedTargetForDate({
    required StudyPlan plan,
    required DateTime date,
    required QuranRepository repo,
    required Map<String, Map<HifzSection, SectionLog>> logsByDate,
    Map<String, List<ExtraLessonLog>>? extraLessonsByDate,
  }) {
    return computeTargetStateForDate(
      plan: plan,
      date: date,
      repo: repo,
      logsByDate: logsByDate,
      extraLessonsByDate: extraLessonsByDate,
    ).target;
  }

  /// Computes today's [DailyTarget] together with pointer state (`sabaqStep` and
  /// `lastManzilParaId`) so extra bonus lessons can chain accurately from the
  /// current position without disturbing today's regular assignment.
  static ({DailyTarget target, int sabaqStep, int? lastManzilParaId})
      computeTargetStateForDate({
    required StudyPlan plan,
    required DateTime date,
    required QuranRepository repo,
    required Map<String, Map<HifzSection, SectionLog>> logsByDate,
    Map<String, List<ExtraLessonLog>>? extraLessonsByDate,
  }) {
    final targetDay = AppDateUtils.dateOnly(date);
    final targetKey = AppDateUtils.toDateKey(targetDay);
    final ordered = plan.orderedParaIds;
    final totalPlanAyahs = totalAyahsForParas(ordered, repo);
    final n = plan.activeDaysTotal.clamp(1, totalPlanAyahs);
    final start = AppDateUtils.fromDateKey(plan.startDateKey);
    final tracker = ProgressPointerTracker(
      activeDaysTotal: n,
      repo: repo,
      enabledSections: plan.enabledSections,
      priorMemorizedParas: plan.priorMemorizedParas,
      selectedParaIds: plan.selectedParaIds,
      planDirection: plan.planDirection,
    );

    DateTime cursor = start;
    while (cursor.isBefore(targetDay)) {
      if (cursor.weekday != plan.restWeekday) {
        final cursorKey = AppDateUtils.toDateKey(cursor);
        final dayTarget = tracker.buildTarget(cursorKey);
        final dayExtras = extraLessonsByDate?[cursorKey] ?? const [];
        final extraSabaqCount = dayExtras
            .where((e) => e.section == HifzSection.sabaq)
            .length;
        final extraManzil = dayExtras
            .where((e) => e.section == HifzSection.manzil && e.paraId != null)
            .toList(growable: false);
        tracker.advanceFromLogs(
          dayTarget,
          logsByDate[cursorKey],
          extraSabaqCompleted: extraSabaqCount,
          lastExtraManzilParaId:
              extraManzil.isNotEmpty ? extraManzil.last.paraId : null,
        );
      }
      cursor = cursor.add(const Duration(days: 1));
    }

    if (targetDay.weekday == plan.restWeekday) {
      return (
        target: DailyTarget(
          dateKey: targetKey,
          isRestDay: true,
          activeDayIndex: -1,
          sabaqRange: const AyahRange(0, -1),
          sabqiParaId: ordered.first,
          sabqiRange: const AyahRange(0, -1),
          manzilParaIds: const [],
          manzilRanges: const [],
        ),
        sabaqStep: tracker.sabaqStep,
        lastManzilParaId: tracker.lastCompletedManzilParaId,
      );
    }

    return (
      target: tracker.buildTarget(targetKey),
      sabaqStep: tracker.sabaqStep,
      lastManzilParaId: tracker.lastCompletedManzilParaId,
    );
  }

  /// Computes the next chained extra lesson offer after today's daily target is
  /// completed. Returns `null` when all planned Sabaq lessons in the current
  /// cycle have already been completed.
  static ExtraLessonOffer? computeNextExtraLessonOffer({
    required StudyPlan plan,
    required QuranRepository repo,
    required DailyTarget todayTarget,
    required int baseSabaqStep,
    required int todayExtraSabaqCount,
    required int? lastCompletedManzilParaId,
    required List<ExtraLessonLog> todayExtraManzilLogs,
  }) {
    if (todayTarget.isRestDay) return null;
    final ordered = plan.orderedParaIds;
    final totalPlanAyahs = totalAyahsForParas(ordered, repo);
    final n = plan.activeDaysTotal.clamp(1, totalPlanAyahs);

    if (plan.hasSection(HifzSection.sabaq)) {
      final nextStep = baseSabaqStep + 1 + todayExtraSabaqCount;
      if (nextStep >= n) {
        return null;
      }
      final blocks = _paraBlocks(ordered, repo);
      final startOffset = (nextStep * totalPlanAyahs) ~/ n;
      final endOffset = (((nextStep + 1) * totalPlanAyahs) ~/ n - 1)
          .clamp(startOffset, totalPlanAyahs - 1);
      final ranges = _rangesForOffsets(blocks, startOffset, endOffset);
      if (ranges.isEmpty) return null;
      final ayahCount = ranges.fold<int>(0, (sum, r) => sum + r.ayahCount);
      final paraId = repo.paraForAyah(ranges.first.startAyah).id;
      return ExtraLessonOffer(
        section: HifzSection.sabaq,
        stepIndex: nextStep,
        extraNumber: todayExtraSabaqCount + 1,
        ranges: ranges,
        ayahCount: ayahCount,
        paraId: paraId,
      );
    }

    if (plan.hasSection(HifzSection.manzil) &&
        todayTarget.manzilParaIds.isNotEmpty) {
      final lastPara = todayExtraManzilLogs.isNotEmpty
          ? (todayExtraManzilLogs.last.paraId ?? todayTarget.manzilParaIds.first)
          : todayTarget.manzilParaIds.first;
      final nextPara = _nextManzilPara(ordered, lastPara) ?? ordered.first;
      final p = repo.paraById(nextPara);
      final range = AyahRange(p.startAyah, p.endAyah);
      return ExtraLessonOffer(
        section: HifzSection.manzil,
        stepIndex: todayExtraManzilLogs.length + 1,
        extraNumber: todayExtraManzilLogs.length + 1,
        ranges: [range],
        ayahCount: range.ayahCount,
        paraId: nextPara,
      );
    }

    return null;
  }

  static DailyTarget _buildTargetForStep({
    required String dateKey,
    required int sabaqStep,
    required int activeDaysTotal,
    required QuranRepository repo,
    required List<({int paraId, int cumulativeStart, AyahRange range})> blocks,
    required int totalPlanAyahs,
    required List<int> orderedParaIds,
    List<HifzSection> enabledSections = StudyPlan.defaultEnabledSections,
    int? sabqiParaOverride,
    AyahRange? sabqiRangeOverride,
    int? manzilParaOverride,
    Set<HifzSection> resumedSections = const {},
  }) {
    final n = activeDaysTotal.clamp(1, totalPlanAyahs);
    final activeIdx = sabaqStep % n;
    final hasSabaq = enabledSections.contains(HifzSection.sabaq);
    final hasSabqi = enabledSections.contains(HifzSection.sabqi);
    final hasManzil = enabledSections.contains(HifzSection.manzil);
    final manzilOnly = !hasSabaq && hasManzil;

    // 1. Sabaq: exact partition of selected Paras' ayahs across N active days
    final startOffset = (activeIdx * totalPlanAyahs) ~/ n;
    final endOffset = (((activeIdx + 1) * totalPlanAyahs) ~/ n - 1)
        .clamp(startOffset, totalPlanAyahs - 1);
    final sabaqRanges = hasSabaq
        ? _rangesForOffsets(blocks, startOffset, endOffset)
        : const <AyahRange>[];
    final sabaqRange = sabaqRanges.isNotEmpty
        ? sabaqRanges.first
        : const AyahRange(0, -1);

    // 2. Sabqi: previously covered ayahs of current Para (or resumed unfinished Para)
    final currentBlockIdx = _paraIndexAtOffset(blocks, startOffset);
    final currentBlock = blocks[currentBlockIdx];
    final sabaqStartGlobal = _globalAyahAtOffset(blocks, startOffset);
    final normalSabqiRange =
        hasSabqi && sabaqStartGlobal > currentBlock.range.startAyah
            ? AyahRange(currentBlock.range.startAyah, sabaqStartGlobal - 1)
            : AyahRange(
                currentBlock.range.startAyah,
                currentBlock.range.startAyah - 1,
              );

    final useSabqiOverride = hasSabqi &&
        sabqiParaOverride != null &&
        sabqiRangeOverride != null &&
        sabqiRangeOverride.ayahCount > 0 &&
        (normalSabqiRange.ayahCount == 0 ||
            sabqiParaOverride != currentBlock.paraId);

    final effectiveSabqiParaId =
        useSabqiOverride ? sabqiParaOverride : currentBlock.paraId;
    final effectiveSabqiRange = hasSabqi
        ? (useSabqiOverride ? sabqiRangeOverride : normalSabqiRange)
        : const AyahRange(0, -1);

    // 3. Manzil: completed Paras before current Para in chosen order, OR all selected Paras in Manzil-only mode
    final completedParaIds = hasManzil
        ? _completedParaIdsForDay(
            sabaqStep,
            n,
            blocks: blocks,
            totalPlanAyahs: totalPlanAyahs,
            orderedParaIds: orderedParaIds,
            manzilOnly: manzilOnly,
          )
        : const <int>[];
    final effectiveManzilId = hasManzil
        ? ((manzilParaOverride != null &&
                completedParaIds.contains(manzilParaOverride))
            ? manzilParaOverride
            : (completedParaIds.isNotEmpty ? completedParaIds.first : null))
        : null;
    final manzilParaIds =
        effectiveManzilId == null ? const <int>[] : <int>[effectiveManzilId];
    final manzilRanges = manzilParaIds
        .map((id) {
          final p = repo.paraById(id);
          return AyahRange(p.startAyah, p.endAyah);
        })
        .toList(growable: false);

    return DailyTarget(
      dateKey: dateKey,
      isRestDay: false,
      activeDayIndex: activeIdx,
      sabaqRange: sabaqRange,
      sabaqRanges: sabaqRanges,
      sabqiParaId: effectiveSabqiParaId,
      sabqiRange: effectiveSabqiRange,
      completedParaIds: completedParaIds,
      manzilParaIds: manzilParaIds,
      manzilRanges: manzilRanges,
      resumedSections: resumedSections,
    );
  }

  /// Returns the IDs of all Paras eligible for Manzil on [rawActiveIdx]
  /// in the plan's chosen order.
  static List<int> _completedParaIdsForDay(
    int rawActiveIdx,
    int activeDaysTotal, {
    required List<({int paraId, int cumulativeStart, AyahRange range})> blocks,
    required int totalPlanAyahs,
    required List<int> orderedParaIds,
    bool manzilOnly = false,
  }) {
    if (manzilOnly) {
      return orderedParaIds;
    }

    final effectiveDays = activeDaysTotal.clamp(1, totalPlanAyahs);
    final activeIdx = rawActiveIdx % effectiveDays;
    final startOffset = (activeIdx * totalPlanAyahs) ~/ effectiveDays;
    final currentBlockIdx = _paraIndexAtOffset(blocks, startOffset);
    final currentParaId = blocks[currentBlockIdx].paraId;

    if (rawActiveIdx >= effectiveDays) {
      return orderedParaIds
          .where((id) => id != currentParaId)
          .toList(growable: false);
    }

    return orderedParaIds.take(currentBlockIdx).toList(growable: false);
  }

  static int? _nextManzilPara(
    List<int> completed,
    int? lastCompletedParaId,
  ) {
    if (completed.isEmpty) return null;
    if (lastCompletedParaId == null) return completed.first;
    final lastIdx = completed.indexOf(lastCompletedParaId);
    if (lastIdx >= 0 && lastIdx + 1 < completed.length) {
      return completed[lastIdx + 1];
    }
    return completed.first;
  }

  /// Rotates through completed Paras day by day in the plan's chosen direction.
  static int? _rotatedManzilParaForDay(
    int rawActiveIdx,
    int activeDaysTotal,
    QuranRepository repo, {
    required List<({int paraId, int cumulativeStart, AyahRange range})> blocks,
    required int totalPlanAyahs,
    bool manzilOnly = false,
  }) {
    final orderedParaIds = blocks.map((b) => b.paraId).toList(growable: false);
    int? lastParaId;
    for (int day = 0; day <= rawActiveIdx; day++) {
      final completed = _completedParaIdsForDay(
        day,
        activeDaysTotal,
        blocks: blocks,
        totalPlanAyahs: totalPlanAyahs,
        orderedParaIds: orderedParaIds,
        manzilOnly: manzilOnly,
      );
      lastParaId = _nextManzilPara(completed, lastParaId);
    }
    return lastParaId;
  }

  /// Estimates average Ayahs per active day for onboarding preview.
  static int estimatedAyahsPerDay(
    int activeDaysTotal, {
    int? remainingAyahs,
  }) {
    final total = (remainingAyahs ?? totalQuranAyahs).clamp(1, totalQuranAyahs);
    final n = activeDaysTotal.clamp(1, total);
    return (total / n).ceil();
  }

  /// Carries today's newly memorized Sabaq into the Sabqi revision set
  /// once today's Sabaq has been marked completed.
  static DailyTarget applySabqiCarryIn(
    DailyTarget target,
    QuranRepository repo,
  ) {
    if (target.isRestDay || !target.hasAssignmentFor(HifzSection.sabaq)) {
      return target;
    }

    final sabaq = target.sabaqRange;
    final prior = target.sabqiRange;
    final int newSabqiParaId;
    final AyahRange newSabqiRange;

    if (prior.ayahCount <= 0) {
      newSabqiParaId = repo.paraForAyah(sabaq.startAyah).id;
      newSabqiRange = sabaq;
    } else if (sabaq.startAyah <= prior.endAyah + 1 &&
        sabaq.endAyah >= prior.startAyah - 1) {
      final start =
          prior.startAyah < sabaq.startAyah ? prior.startAyah : sabaq.startAyah;
      final end = prior.endAyah > sabaq.endAyah ? prior.endAyah : sabaq.endAyah;
      newSabqiParaId = target.sabqiParaId;
      newSabqiRange = AyahRange(start, end);
    } else {
      newSabqiParaId = repo.paraForAyah(sabaq.startAyah).id;
      newSabqiRange = sabaq;
    }

    return DailyTarget(
      dateKey: target.dateKey,
      isRestDay: target.isRestDay,
      activeDayIndex: target.activeDayIndex,
      sabaqRange: target.sabaqRange,
      sabaqRanges: target.sabaqRanges,
      sabqiParaId: newSabqiParaId,
      sabqiRange: newSabqiRange,
      completedParaIds: target.completedParaIds,
      manzilParaIds: target.manzilParaIds,
      manzilRanges: target.manzilRanges,
      resumedSections: target.resumedSections,
    );
  }
}

/// Mutable pointer tracker used by both [ScheduleEngine.computeResumedTargetForDate]
/// and [AccountabilityEngine.evaluateMissedDays] so historical evaluation and
/// current-day assignment always follow identical pointer semantics.
class ProgressPointerTracker {
  final int activeDaysTotal;
  final QuranRepository repo;
  final List<HifzSection> enabledSections;
  final int priorMemorizedParas;
  final List<int> orderedParaIds;
  late final List<({int paraId, int cumulativeStart, AyahRange range})> _blocks;
  late final int _totalPlanAyahs;

  int sabaqStep = 0;
  int? lastCompletedManzilParaId;
  int? pendingManzilParaId;
  int? pendingSabqiParaId;
  AyahRange? pendingSabqiRange;
  bool _resumedSabaq = false;
  bool _resumedSabqi = false;
  bool _resumedManzil = false;

  ProgressPointerTracker({
    required this.activeDaysTotal,
    required this.repo,
    this.enabledSections = StudyPlan.defaultEnabledSections,
    this.priorMemorizedParas = 0,
    List<int>? selectedParaIds,
    PlanDirection planDirection = PlanDirection.firstToLast,
  }) : orderedParaIds = ScheduleEngine.orderedParas(
          selectedParaIds: selectedParaIds ??
              StudyPlan.parseSelectedParas(null, legacyPriorParas: priorMemorizedParas),
          direction: planDirection,
        ) {
    _blocks = ScheduleEngine._paraBlocks(orderedParaIds, repo);
    _totalPlanAyahs = ScheduleEngine.totalAyahsForParas(orderedParaIds, repo);
  }

  DailyTarget buildTarget(String dateKey) {
    final n = activeDaysTotal.clamp(1, _totalPlanAyahs);
    final hasSabaq = enabledSections.contains(HifzSection.sabaq);
    final hasManzil = enabledSections.contains(HifzSection.manzil);
    final manzilOnly = !hasSabaq && hasManzil;
    final completed = hasManzil
        ? ScheduleEngine._completedParaIdsForDay(
            sabaqStep,
            n,
            blocks: _blocks,
            totalPlanAyahs: _totalPlanAyahs,
            orderedParaIds: orderedParaIds,
            manzilOnly: manzilOnly,
          )
        : const <int>[];
    int? manzilPara;
    if (completed.isNotEmpty) {
      if (pendingManzilParaId != null &&
          completed.contains(pendingManzilParaId)) {
        manzilPara = pendingManzilParaId;
      } else {
        manzilPara = ScheduleEngine._nextManzilPara(
          completed,
          lastCompletedManzilParaId,
        );
      }
    }

    final resumed = <HifzSection>{
      if (_resumedSabaq && hasSabaq) HifzSection.sabaq,
      if (_resumedSabqi && enabledSections.contains(HifzSection.sabqi))
        HifzSection.sabqi,
      if (_resumedManzil && manzilPara != null) HifzSection.manzil,
    };

    return ScheduleEngine._buildTargetForStep(
      dateKey: dateKey,
      sabaqStep: sabaqStep,
      activeDaysTotal: n,
      repo: repo,
      blocks: _blocks,
      totalPlanAyahs: _totalPlanAyahs,
      orderedParaIds: orderedParaIds,
      enabledSections: enabledSections,
      sabqiParaOverride: pendingSabqiParaId,
      sabqiRangeOverride: pendingSabqiRange,
      manzilParaOverride: manzilPara,
      resumedSections: resumed,
    );
  }

  void advanceFromLogs(
    DailyTarget dayTarget,
    Map<HifzSection, SectionLog>? dayLogs, {
    int extraSabaqCompleted = 0,
    int? lastExtraManzilParaId,
  }) {
    if (dayTarget.isRestDay) return;

    if (dayTarget.hasAssignmentFor(HifzSection.sabaq)) {
      final done =
          dayLogs?[HifzSection.sabaq]?.status == DayStatus.completed;
      if (done) {
        sabaqStep += 1 + (extraSabaqCompleted > 0 ? extraSabaqCompleted : 0);
        _resumedSabaq = false;
      } else {
        _resumedSabaq = true;
      }
    }

    if (dayTarget.hasAssignmentFor(HifzSection.sabqi)) {
      final done =
          dayLogs?[HifzSection.sabqi]?.status == DayStatus.completed;
      if (done) {
        pendingSabqiParaId = null;
        pendingSabqiRange = null;
        _resumedSabqi = false;
      } else {
        pendingSabqiParaId = dayTarget.sabqiParaId;
        pendingSabqiRange = dayTarget.sabqiRange;
        _resumedSabqi = true;
      }
    }

    if (dayTarget.hasAssignmentFor(HifzSection.manzil)) {
      final assignedPara = dayTarget.manzilParaIds.first;
      final done =
          dayLogs?[HifzSection.manzil]?.status == DayStatus.completed;
      if (done) {
        lastCompletedManzilParaId = lastExtraManzilParaId ?? assignedPara;
        pendingManzilParaId = null;
        _resumedManzil = false;
      } else {
        pendingManzilParaId = assignedPara;
        _resumedManzil = true;
      }
    }
  }
}
