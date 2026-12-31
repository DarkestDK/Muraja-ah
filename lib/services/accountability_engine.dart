import '../models/hifz_models.dart';
import '../utils/date_utils.dart';
import 'database_service.dart';
import 'quran_repository.dart';
import 'schedule_engine.dart';

class AccountabilityEngine {
  static const int finePerMissedSectionPkr = 30;

  /// First Friday of the month ALWAYS falls on day 1..7.
  static bool isFirstFridayOfMonth(DateTime date) {
    return date.weekday == DateTime.friday && date.day <= 7;
  }

  /// Returns the next First Friday (or today if today IS the First Friday).
  static DateTime nextFirstFriday(DateTime from) {
    final d = AppDateUtils.dateOnly(from);
    if (isFirstFridayOfMonth(d)) return d;

    DateTime candidate = d.add(const Duration(days: 1));
    while (!isFirstFridayOfMonth(candidate)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  /// Evaluates all past dates from [plan.startDateKey] through yesterday relative to [now]
  /// using pointer-based progression:
  /// - On rest day: records Rest Day with 0 PKR fine and leaves pointers unchanged.
  /// - On active day: any assigned section not marked Completed becomes Missed, adds
  ///   30 PKR fine, and keeps that section's pointer pinned to the unfinished item.
  static Future<int> evaluateMissedDays({
    required DatabaseService db,
    required StudyPlan plan,
    required QuranRepository repo,
    required DateTime now,
  }) async {
    final today = AppDateUtils.dateOnly(now);
    final yesterday = today.subtract(const Duration(days: 1));
    final start = AppDateUtils.fromDateKey(plan.startDateKey);
    if (yesterday.isBefore(start)) return 0;

    int newFinesCount = 0;
    final createdAtIso = now.toIso8601String();
    final tracker = ProgressPointerTracker(
      activeDaysTotal: plan.activeDaysTotal,
      repo: repo,
      enabledSections: plan.enabledSections,
      priorMemorizedParas: plan.priorMemorizedParas,
      selectedParaIds: plan.selectedParaIds,
      planDirection: plan.planDirection,
    );

    final allExtras = await db.getAllExtraLessons();
    final extrasByDate = <String, List<ExtraLessonLog>>{};
    for (final e in allExtras) {
      (extrasByDate[e.dateKey] ??= []).add(e);
    }

    DateTime cursor = start;
    while (!cursor.isAfter(yesterday)) {
      final dateKey = AppDateUtils.toDateKey(cursor);
      final existingLogs = Map<HifzSection, SectionLog>.from(
        await db.getLogsForDate(dateKey),
      );

      if (cursor.weekday == plan.restWeekday) {
        for (final section in plan.enabledSections) {
          if (!existingLogs.containsKey(section)) {
            await db.upsertSectionLog(
              SectionLog(
                dateKey: dateKey,
                section: section,
                status: DayStatus.restDay,
                ayahCount: 0,
              ),
            );
          }
        }
      } else {
        final target = tracker.buildTarget(dateKey);
        for (final section in plan.enabledSections) {
          if (!target.hasAssignmentFor(section)) {
            continue;
          }
          final existing = existingLogs[section];
          if (existing == null || existing.status == DayStatus.pending) {
            final missedLog = SectionLog(
              dateKey: dateKey,
              section: section,
              status: DayStatus.missed,
              ayahCount: target.ayahCountFor(section),
            );
            await db.upsertSectionLog(missedLog);
            existingLogs[section] = missedLog;
            if (plan.penaltiesEnabled && plan.penaltyAmount > 0) {
              await db.insertFineIfAbsent(
                FineRecord(
                  dateKey: dateKey,
                  section: section,
                  amount: plan.penaltyAmount,
                  currency: plan.penaltyCurrency,
                  createdAt: createdAtIso,
                ),
              );
              newFinesCount++;
            }
          } else if (existing.status == DayStatus.missed &&
              plan.penaltiesEnabled &&
              plan.penaltyAmount > 0) {
            await db.insertFineIfAbsent(
              FineRecord(
                dateKey: dateKey,
                section: section,
                amount: plan.penaltyAmount,
                currency: plan.penaltyCurrency,
                createdAt: createdAtIso,
              ),
            );
          }
        }
        final dayExtras = extrasByDate[dateKey] ?? const [];
        final extraSabaqCount =
            dayExtras.where((e) => e.section == HifzSection.sabaq).length;
        final extraManzil = dayExtras
            .where((e) => e.section == HifzSection.manzil && e.paraId != null)
            .toList(growable: false);
        tracker.advanceFromLogs(
          target,
          existingLogs,
          extraSabaqCompleted: extraSabaqCount,
          lastExtraManzilParaId:
              extraManzil.isNotEmpty ? extraManzil.last.paraId : null,
        );
      }

      cursor = cursor.add(const Duration(days: 1));
    }

    return newFinesCount;
  }

  /// Clears unpaid fines only if [now] is the 1st Friday of the month.
  static Future<int> clearFines({
    required DatabaseService db,
    HifzSection? section,
    required DateTime now,
  }) async {
    if (!isFirstFridayOfMonth(now)) {
      final next = nextFirstFriday(now);
      throw StateError(
        'Fine clearance is locked. You can only clear fines on the 1st Friday of the month (next: ${AppDateUtils.formatFullDate(next)}).',
      );
    }
    return db.markFinesCleared(
      section: section,
      clearedAtIso: now.toIso8601String(),
    );
  }
}
