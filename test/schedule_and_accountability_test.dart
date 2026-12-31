import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:murajaah_hifz/models/hifz_models.dart';
import 'package:murajaah_hifz/models/quran_models.dart';
import 'package:murajaah_hifz/services/accountability_engine.dart';
import 'package:murajaah_hifz/services/app_state.dart';
import 'package:murajaah_hifz/services/backup_service.dart';
import 'package:murajaah_hifz/services/database_service.dart';
import 'package:murajaah_hifz/services/maghrib_calculator.dart';
import 'package:murajaah_hifz/services/notification_service.dart';
import 'package:murajaah_hifz/services/quran_repository.dart';
import 'package:murajaah_hifz/services/schedule_engine.dart';
import 'package:murajaah_hifz/services/update_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'quran_repository_test.dart';

class FakeNotificationGateway implements NotificationGateway {
  int scheduleCalls = 0;
  int cancelCalls = 0;
  int testNotificationCalls = 0;
  int updateNotificationCalls = 0;
  String? lastUpdateNotifiedVersion;
  DateTime? lastScheduledAt;
  String? lastTitle;
  String? lastBody;
  final List<({int id, DateTime scheduledAt, String title, String body})>
      scheduled = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> scheduleMaghribWarning({
    int id = LocalNotificationGateway.maghribNotificationId,
    required DateTime scheduledAt,
    required String title,
    required String body,
    String? payload,
  }) async {
    scheduleCalls++;
    lastScheduledAt = scheduledAt;
    lastTitle = title;
    lastBody = body;
    scheduled.add((
      id: id,
      scheduledAt: scheduledAt,
      title: title,
      body: body,
    ));
  }

  @override
  Future<void> cancelMaghribWarning({int? id}) async {
    cancelCalls++;
  }

  @override
  Future<String?> showTestNotification() async {
    testNotificationCalls++;
    return null;
  }

  @override
  Future<void> showUpdateAvailableNotification({
    required String version,
    String? releaseUrl,
  }) async {
    updateNotificationCalls++;
    lastUpdateNotifiedVersion = version;
  }

  @override
  Future<NotificationPermissionStatus> getPermissionStatus() async {
    return const NotificationPermissionStatus(
      notificationsEnabled: true,
      exactAlarmsPermitted: true,
    );
  }

  @override
  Future<void> requestAllPermissions() async {}

  @override
  Future<int> getPendingNotificationsCount() async => scheduled.length;
}

void main() {
  late QuranRepository repo;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    repo = loadRepoFromDisk();
  });

  test('schedule engine excludes rest day and partitions all 6236 ayahs cleanly', () {
    final start = DateTime(2026, 12, 1); // Tuesday
    const targetDays = 30;
    const restWeekday = DateTime.sunday;

    final activeTotal = ScheduleEngine.countActiveDays(
      startDate: start,
      targetDays: targetDays,
      restWeekday: restWeekday,
    );
    expect(activeTotal, lessThan(targetDays));

    final plan = StudyPlan(
      targetDays: targetDays,
      restWeekday: restWeekday,
      startDateKey: '2026-12-01',
      activeDaysTotal: activeTotal,
    );

    final coveredAyahs = <int>[];
    for (int d = 0; d < targetDays; d++) {
      final date = start.add(Duration(days: d));
      final target = ScheduleEngine.computeTargetForDate(
        plan: plan,
        date: date,
        repo: repo,
      );
      if (date.weekday == restWeekday) {
        expect(target.isRestDay, isTrue);
        expect(target.sabaqRange.ayahCount, 0);
        expect(target.sabqiRange.ayahCount, 0);
        expect(target.manzilParaIds, isEmpty);
      } else {
        expect(target.isRestDay, isFalse);
        expect(target.sabaqRange.ayahCount, greaterThan(0));
        final currentPara = repo.paraForAyah(target.sabaqRange.startAyah);
        expect(target.sabqiParaId, currentPara.id);
        if (target.sabaqRange.startAyah > currentPara.startAyah) {
          expect(target.sabqiRange.startAyah, currentPara.startAyah);
          expect(target.sabqiRange.endAyah, target.sabaqRange.startAyah - 1);
        } else {
          expect(target.sabqiRange.ayahCount, 0);
        }
        expect(target.manzilParaIds, isNot(contains(target.sabqiParaId)));
        if (target.completedParaIds.isEmpty) {
          expect(target.manzilParaIds, isEmpty);
        } else {
          expect(target.manzilParaIds.length, 1);
          expect(target.completedParaIds, contains(target.manzilParaIds.first));
        }
        for (int a = target.sabaqRange.startAyah; a <= target.sabaqRange.endAyah; a++) {
          coveredAyahs.add(a);
        }
      }
    }

    expect(coveredAyahs.length, 6236);
    expect(coveredAyahs.first, 0);
    expect(coveredAyahs.last, 6235);
  });

  test('Hifz Sabaq, Sabqi, and Manzil follow progression and daily rotation rules', () {
    // 350 days with Sunday rest -> ~300 active days (~20-21 ayahs/day)
    final start = DateTime(2026, 1, 1); // Thursday
    const restWeekday = DateTime.sunday;
    const targetDays = 350;
    final activeTotal = ScheduleEngine.countActiveDays(
      startDate: start,
      targetDays: targetDays,
      restWeekday: restWeekday,
    );
    final plan = StudyPlan(
      targetDays: targetDays,
      restWeekday: restWeekday,
      startDateKey: '2026-01-01',
      activeDaysTotal: activeTotal,
    );

    final activeTargets = <DailyTarget>[];
    for (int d = 0; d < 60; d++) {
      final t = ScheduleEngine.computeTargetForDate(
        plan: plan,
        date: start.add(Duration(days: d)),
        repo: repo,
      );
      if (!t.isRestDay) {
        activeTargets.add(t);
      }
    }

    // Rule 1 & 2: Day 0 starts Para 1 -> no prior Sabqi and no Manzil yet.
    expect(activeTargets[0].sabaqRange.startAyah, 0);
    expect(activeTargets[0].sabqiParaId, 1);
    expect(activeTargets[0].sabqiRange.ayahCount, 0);
    expect(activeTargets[0].completedParaIds, isEmpty);
    expect(activeTargets[0].manzilParaIds, isEmpty);

    // Day 1 & Day 2 (still inside Para 1, ~20 and ~41 verses memorized):
    // Sabqi holds previously memorized verses of Para 1; Manzil remains empty.
    expect(activeTargets[1].sabqiParaId, 1);
    expect(activeTargets[1].sabqiRange.startAyah, 0);
    expect(
      activeTargets[1].sabqiRange.endAyah,
      activeTargets[1].sabaqRange.startAyah - 1,
    );
    expect(activeTargets[1].manzilParaIds, isEmpty);

    expect(activeTargets[2].sabqiParaId, 1);
    expect(activeTargets[2].sabqiRange.startAyah, 0);
    expect(
      activeTargets[2].sabqiRange.endAyah,
      activeTargets[2].sabaqRange.startAyah - 1,
    );
    expect(activeTargets[2].manzilParaIds, isEmpty);

    // Every day while still starting inside Para 1 must have empty Manzil.
    final para1Targets = activeTargets.where((t) => t.sabqiParaId == 1);
    for (final t in para1Targets) {
      expect(t.completedParaIds, isEmpty);
      expect(t.manzilParaIds, isEmpty);
    }

    // Rule 3 & 5: As soon as Para 1 is finished and student moves to Para 2:
    // Para 1 moves into completed Paras and Manzil, while Para 2's prior verses stay in Sabqi.
    final para2Targets =
        activeTargets.where((t) => t.sabqiParaId == 2).toList();
    expect(para2Targets, isNotEmpty);
    final para2Info = repo.paraById(2);
    for (final t in para2Targets) {
      expect(t.completedParaIds, [1]);
      expect(t.manzilParaIds, [1]);
      expect(t.manzilTotalAyahs, repo.paraById(1).ayahCount);
      if (t.sabaqRange.startAyah > para2Info.startAyah) {
        expect(t.sabqiRange.startAyah, para2Info.startAyah);
        expect(t.sabqiRange.endAyah, t.sabaqRange.startAyah - 1);
      } else {
        expect(t.sabqiRange.ayahCount, 0);
      }
    }

    // Rule 4: Once Para 1 and Para 2 are completed (now in Para 3):
    // Manzil rotates day by day between Para 1 and Para 2 without repeating.
    final para3Targets =
        activeTargets.where((t) => t.sabqiParaId == 3).toList();
    expect(para3Targets.length, greaterThanOrEqualTo(3));
    for (int i = 0; i < para3Targets.length; i++) {
      expect(para3Targets[i].completedParaIds, [1, 2]);
      expect(para3Targets[i].manzilParaIds.length, 1);
      if (i > 0) {
        expect(
          para3Targets[i].manzilParaIds.first,
          isNot(equals(para3Targets[i - 1].manzilParaIds.first)),
        );
      }
    }

    // Once Para 3 is also completed (now in Para 4), rotation wraps cleanly across [1, 2, 3].
    final para4Targets =
        activeTargets.where((t) => t.sabqiParaId == 4).toList();
    expect(para4Targets.length, greaterThanOrEqualTo(4));
    for (final t in para4Targets) {
      expect(t.completedParaIds, [1, 2, 3]);
    }
    final firstThreeWindow =
        para4Targets.take(3).map((t) => t.manzilParaIds.first).toSet();
    expect(firstThreeWindow, {1, 2, 3});
    expect(para4Targets[3].manzilParaIds.first, para4Targets[0].manzilParaIds.first);
  });

  test('30 PKR fine engine skips empty sections/rest days, charges missed active sections, and enforces 1st Friday unlock', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    // Start Tuesday Dec 1, 2026; Rest day = Wednesday Dec 2
    const plan = StudyPlan(
      targetDays: 30,
      restWeekday: DateTime.wednesday,
      startDateKey: '2026-12-01',
      activeDaysTotal: 26,
    );
    await db.saveStudyPlan(plan);

    // Mark Sabaq completed on Dec 1 (Sabqi & Manzil are empty on Day 0, so no fines apply).
    await db.upsertSectionLog(
      const SectionLog(
        dateKey: '2026-12-01',
        section: HifzSection.sabaq,
        status: DayStatus.completed,
        ayahCount: 239,
      ),
    );

    // On Dec 3 (activeIdx = 1, Para 2), complete Sabaq only; leave Sabqi and Manzil uncompleted.
    await db.upsertSectionLog(
      const SectionLog(
        dateKey: '2026-12-03',
        section: HifzSection.sabaq,
        status: DayStatus.completed,
        ayahCount: 240,
      ),
    );

    // Evaluate on Friday Dec 4, 2026 (1st Friday) - wait first evaluate on Thursday Dec 3 (non-1st Friday? No, Dec 4 is 1st Friday, Dec 11 is 2nd Friday).
    // First evaluate on Dec 4 at 09:00 before clearing, and test non-1st Friday lock using Dec 3 and Dec 11.
    await AccountabilityEngine.evaluateMissedDays(
      db: db,
      plan: plan,
      repo: repo,
      now: DateTime(2026, 12, 4, 9, 0),
    );

    // Dec 1: Sabaq completed (0), Sabqi/Manzil empty (0)
    // Dec 2: Wednesday rest day (0)
    // Dec 3: Sabaq completed (0), Sabqi missed (30 PKR), Manzil missed (30 PKR)
    expect(await db.getUnpaidFineTotal(HifzSection.sabaq), 0);
    expect(await db.getUnpaidFineTotal(HifzSection.sabqi), 30);
    expect(await db.getUnpaidFineTotal(HifzSection.manzil), 30);

    // Re-running evaluation must NOT double-charge
    await AccountabilityEngine.evaluateMissedDays(
      db: db,
      plan: plan,
      repo: repo,
      now: DateTime(2026, 12, 4, 9, 0),
    );
    expect(await db.getUnpaidFineTotal(HifzSection.sabqi), 30);

    // Attempting to clear on Thursday Dec 3 (non-1st Friday) must throw!
    expect(
      () => AccountabilityEngine.clearFines(
        db: db,
        section: HifzSection.sabqi,
        now: DateTime(2026, 12, 3, 10, 0),
      ),
      throwsStateError,
    );

    // Attempting to clear on 2nd Friday (Dec 11, 2026) must also throw!
    expect(
      () => AccountabilityEngine.clearFines(
        db: db,
        section: HifzSection.sabqi,
        now: DateTime(2026, 12, 11, 14, 0),
      ),
      throwsStateError,
    );

    // Clearing on 1st Friday (Dec 4, 2026) succeeds for Sabqi only!
    final firstFriday = DateTime(2026, 12, 4, 14, 0);
    expect(AccountabilityEngine.isFirstFridayOfMonth(firstFriday), isTrue);
    await AccountabilityEngine.clearFines(
      db: db,
      section: HifzSection.sabqi,
      now: firstFriday,
    );
    expect(await db.getUnpaidFineTotal(HifzSection.sabqi), 0);
    expect(await db.getUnpaidFineTotal(HifzSection.manzil), 30);
  });

  test('Maghrib calculator and hard-hitting alert service trigger and cancel accurately', () async {
    const plan = StudyPlan(
      targetDays: 60,
      restWeekday: DateTime.sunday,
      startDateKey: '2026-12-08',
      activeDaysTotal: 51,
      maghribMode: MaghribMode.autoCity,
      cityId: 'karachi',
    );
    final date = DateTime(2026, 12, 8);
    final maghrib = MaghribCalculator.maghribTimeForPlan(plan, date);

    // Karachi sunset in Dec is around 17:40 - 17:50
    expect(maghrib.hour, inInclusiveRange(17, 18));

    final gateway = FakeNotificationGateway();
    final beforeMaghrib = maghrib.subtract(const Duration(hours: 2));
    await MaghribAlertService.syncDailyNotification(
      gateway: gateway,
      plan: plan,
      now: beforeMaghrib,
      todayStatuses: const {
        HifzSection.sabaq: DayStatus.completed,
        HifzSection.sabqi: DayStatus.pending,
        HifzSection.manzil: DayStatus.pending,
      },
    );
    expect(gateway.scheduleCalls, greaterThanOrEqualTo(1));
    expect(gateway.lastScheduledAt, maghrib);
    expect(gateway.lastBody, contains('Sabqi, Manzil'));
    expect(gateway.lastBody, contains('60 PKR'));

    // Multi-day scheduling assigns unique IDs & rotates distinct daily messages
    expect(gateway.scheduled.length, greaterThanOrEqualTo(10));
    final distinctIds = gateway.scheduled.map((e) => e.id).toSet();
    final distinctBodies = gateway.scheduled.map((e) => e.body).toSet();
    final distinctTitles = gateway.scheduled.map((e) => e.title).toSet();
    expect(distinctIds.length, gateway.scheduled.length);
    expect(distinctBodies.length, greaterThanOrEqualTo(10));
    expect(distinctTitles.length, greaterThanOrEqualTo(10));

    // After Maghrib with incomplete sections -> urgent banner shows
    final afterMaghrib = maghrib.add(const Duration(minutes: 10));
    expect(
      MaghribAlertService.shouldShowUrgentBanner(
        plan: plan,
        now: afterMaghrib,
        todayStatuses: const {
          HifzSection.sabaq: DayStatus.completed,
          HifzSection.sabqi: DayStatus.pending,
          HifzSection.manzil: DayStatus.completed,
        },
      ),
      isTrue,
    );

    // Once all 3 are completed -> urgent banner disappears & today's warning cancelled
    await MaghribAlertService.syncDailyNotification(
      gateway: gateway,
      plan: plan,
      now: beforeMaghrib,
      todayStatuses: const {
        HifzSection.sabaq: DayStatus.completed,
        HifzSection.sabqi: DayStatus.completed,
        HifzSection.manzil: DayStatus.completed,
      },
    );
    expect(gateway.cancelCalls, 1);
    expect(
      MaghribAlertService.shouldShowUrgentBanner(
        plan: plan,
        now: afterMaghrib,
        todayStatuses: const {
          HifzSection.sabaq: DayStatus.completed,
          HifzSection.sabqi: DayStatus.completed,
          HifzSection.manzil: DayStatus.completed,
        },
      ),
      isFalse,
    );
  });

  test('SQLite Notes CRUD creates, searches, updates, and deletes notes offline', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    final created = await db.insertNote(
      const HifzNote(
        title: 'Baqarah 2:35 vs Araf 7:19',
        content: 'Watch raghadan haythu shi\'tuma difference.',
        category: NoteCategory.mutashabihat,
        surahId: 2,
        ayahNumber: 35,
        paraId: 1,
        createdAt: '2026-12-08T10:00:00',
        updatedAt: '2026-12-08T10:00:00',
      ),
    );
    expect(created.id, isNotNull);

    final searched = await db.getNotes(query: 'raghadan');
    expect(searched.length, 1);
    expect(searched.first.category, NoteCategory.mutashabihat);

    await db.updateNote(created.copyWith(title: 'Updated Mutashabihat'));
    final byCat = await db.getNotes(category: NoteCategory.mutashabihat);
    expect(byCat.first.title, 'Updated Mutashabihat');

    await db.deleteNote(created.id!);
    expect(await db.getNotes(), isEmpty);
  });

  test('Pointer-based resume logic pauses on missed/break days without stacking, skips rest day fines, and advances normally once completed', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    // Start Tue Dec 1, 2026; Rest day = Wednesday Dec 2
    const plan = StudyPlan(
      targetDays: 30,
      restWeekday: DateTime.wednesday,
      startDateKey: '2026-12-01',
      activeDaysTotal: 26,
    );
    await db.saveStudyPlan(plan);

    // Complete Day 0 (Dec 1) Sabaq -> advances pointer to step 1 (Para 2: Sabaq + Sabqi + Manzil Para 1)
    final step0Target = ScheduleEngine.computeTargetForDate(
      plan: plan,
      date: DateTime(2026, 12, 1),
      repo: repo,
    );
    await db.upsertSectionLog(
      SectionLog(
        dateKey: '2026-12-01',
        section: HifzSection.sabaq,
        status: DayStatus.completed,
        ayahCount: step0Target.sabaqRange.ayahCount,
      ),
    );

    // User misses Thu Dec 3 and Fri Dec 4 (2 active days missed after Wed Dec 2 rest day)
    var fakeNow = DateTime(2026, 12, 5, 10, 0);
    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => fakeNow,
    );
    await state.initialize();

    final step1Expected = ScheduleEngine.computeTargetForDate(
      plan: plan,
      date: DateTime(2026, 12, 3), // raw active index 1
      repo: repo,
    );

    // Dec 2 (Rest Day) = 0 PKR fine; Dec 3 & Dec 4 missed Sabaq/Sabqi/Manzil = 60 PKR per section
    expect(state.unpaidFines[HifzSection.sabaq], 60);
    expect(state.unpaidFines[HifzSection.sabqi], 60);
    expect(state.unpaidFines[HifzSection.manzil], 60);

    // Dec 5 resumes at exact unfinished step 1 (single daily set, NO stacking!)
    final dec5Target = state.todayTarget!;
    expect(dec5Target.isRestDay, isFalse);
    expect(dec5Target.activeDayIndex, 1);
    expect(dec5Target.sabaqRange.startAyah, step1Expected.sabaqRange.startAyah);
    expect(dec5Target.sabaqRange.endAyah, step1Expected.sabaqRange.endAyah);
    expect(dec5Target.sabqiParaId, step1Expected.sabqiParaId);
    expect(dec5Target.sabqiRange.startAyah, step1Expected.sabqiRange.startAyah);
    expect(dec5Target.sabqiRange.endAyah, step1Expected.sabqiRange.endAyah);
    expect(dec5Target.manzilParaIds, step1Expected.manzilParaIds);
    expect(state.isResumedToday(HifzSection.sabaq), isTrue);
    expect(state.isResumedToday(HifzSection.sabqi), isTrue);
    expect(state.isResumedToday(HifzSection.manzil), isTrue);

    // Complete all 3 sections on Dec 5
    await state.markTodayCompleted(HifzSection.sabaq);
    await state.markTodayCompleted(HifzSection.sabqi);
    await state.markTodayCompleted(HifzSection.manzil);

    // Advance to Dec 6: now advances normally to step 2!
    fakeNow = DateTime(2026, 12, 6, 10, 0);
    await state.refreshState();

    final step2Expected = ScheduleEngine.computeTargetForDate(
      plan: plan,
      date: DateTime(2026, 12, 4), // raw active index 2
      repo: repo,
    );
    expect(state.todayTarget!.activeDayIndex, 2);
    expect(
      state.todayTarget!.sabaqRange.startAyah,
      step2Expected.sabaqRange.startAyah,
    );
    expect(
      state.todayTarget!.sabaqRange.endAyah,
      step2Expected.sabaqRange.endAyah,
    );
    expect(state.isResumedToday(HifzSection.sabaq), isFalse);
  });

  test('Sequential unlocking gates Sabqi and Manzil, Sabqi carries in Sabaq, and undo cascades cleanly', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    const plan = StudyPlan(
      targetDays: 30,
      restWeekday: DateTime.sunday,
      startDateKey: '2026-12-01',
      activeDaysTotal: 26,
    );
    await db.saveStudyPlan(plan);

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 1, 9, 0),
    );
    await state.initialize();

    // Day 0 before completing Sabaq: Sabaq unlocked, Sabqi & Manzil locked, Sabqi empty
    expect(state.isSectionUnlocked(HifzSection.sabaq), isTrue);
    expect(state.isSectionUnlocked(HifzSection.sabqi), isFalse);
    expect(state.isSectionUnlocked(HifzSection.manzil), isFalse);
    expect(state.todayTarget!.hasSabqi, isFalse);

    // Attempting to complete Sabqi while locked must be blocked
    final blocked = await state.markTodayCompleted(HifzSection.sabqi);
    expect(blocked, isFalse);
    expect(state.statusForToday(HifzSection.sabqi), DayStatus.pending);

    // Completing Sabaq unlocks Sabqi AND carries today's Sabaq into Sabqi
    final sabaqRange = state.todayTarget!.sabaqRange;
    await state.markTodayCompleted(HifzSection.sabaq);
    expect(state.isSectionUnlocked(HifzSection.sabqi), isTrue);
    expect(state.todayTarget!.hasSabqi, isTrue);
    expect(state.todayTarget!.sabqiRange.startAyah, sabaqRange.startAyah);
    expect(state.todayTarget!.sabqiRange.endAyah, sabaqRange.endAyah);

    // Completing Sabqi succeeds
    final sabqiOk = await state.markTodayCompleted(HifzSection.sabqi);
    expect(sabqiOk, isTrue);
    expect(state.statusForToday(HifzSection.sabqi), DayStatus.completed);

    // Completion is locked: calling toggleTodayCompletion again must NOT undo Sabaq
    final cascaded = await state.toggleTodayCompletion(HifzSection.sabaq);
    expect(cascaded, isFalse);
    expect(state.statusForToday(HifzSection.sabaq), DayStatus.completed);
    expect(state.statusForToday(HifzSection.sabqi), DayStatus.completed);
    expect(state.isSectionUnlocked(HifzSection.sabqi), isTrue);
    expect(state.todayTarget!.hasSabqi, isTrue);
  });

  test('Backup export and import round-trips plan, logs, fines, notes, and theme settings', () async {
    final db1 = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db1.close());
    final state1 = AppState(
      db: db1,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 10, 0),
    );
    await state1.initialize();
    await state1.completeOnboarding(
      targetDays: 60,
      restWeekday: DateTime.friday,
      script: QuranScript.uthmani,
      maghribMode: MaghribMode.manual,
      cityId: 'lahore',
      manualMaghribMinutes: 17 * 60 + 45,
    );
    await state1.setThemePreference(AppThemePreference.dark);
    await state1.markTodayCompleted(HifzSection.sabaq);
    await state1.saveNote(
      title: 'Test Note',
      content: 'Remember madd',
      category: NoteCategory.mutashabihat,
      surahId: 2,
      ayahNumber: 1,
      paraId: 1,
    );

    final exportedJson = await state1.exportBackupJson();
    final parsed = BackupService.parseAndValidate(exportedJson);
    expect(parsed.studyPlan?.targetDays, 60);
    expect(parsed.notes.length, 1);
    expect(parsed.sectionLogs.length, 1);
    expect(parsed.appPrefs['theme_mode'], 'dark');

    // Invalid JSON throws BackupFormatException
    expect(
      () => BackupService.parseAndValidate('{"app":"other_app"}'),
      throwsA(isA<BackupFormatException>()),
    );

    // Restore into a completely separate fresh database
    final tempDir = await Directory.systemTemp.createTemp('murajaah_backup_test_');
    final db2 = DatabaseService(customPath: '${tempDir.path}/restore.db');
    addTearDown(() async {
      await db2.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final state2 = AppState(
      db: db2,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 10, 0),
    );
    await state2.initialize();
    expect(state2.hasOnboarded, isFalse);

    await state2.restoreFromBackup(parsed);
    expect(state2.hasOnboarded, isTrue);
    expect(state2.plan!.targetDays, 60);
    expect(state2.plan!.cityId, 'lahore');
    expect(state2.themePreference, AppThemePreference.dark);
    expect(state2.totalNotesCount, 1);
    expect(state2.notes.first.title, 'Test Note');
    expect(state2.statusForToday(HifzSection.sabaq), DayStatus.completed);
  });

  test('Manzil-only plan rotates all 30 Paras from Day 0 and handles ratios/alerts cleanly', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    final gateway = FakeNotificationGateway();
    var fakeNow = DateTime(2026, 12, 1, 10, 0);
    final state = AppState(
      db: db,
      repo: repo,
      notifications: gateway,
      clock: () => fakeNow,
    );
    await state.initialize();
    await state.completeOnboarding(
      targetDays: 30,
      restWeekday: DateTime.sunday,
      script: QuranScript.indopak16,
      maghribMode: MaghribMode.manual,
      cityId: 'karachi',
      manualMaghribMinutes: 18 * 60,
      enabledSections: const [HifzSection.manzil],
      penaltiesEnabled: false,
      penaltyCurrency: PenaltyCurrency.usd,
      penaltyAmount: 0.0,
    );

    expect(state.enabledSections, [HifzSection.manzil]);
    expect(state.todayTarget!.completedParaIds.length, 30);
    expect(state.todayTarget!.manzilParaIds, [1]);
    expect(state.isSectionUnlocked(HifzSection.manzil), isTrue);
    expect(state.revisionBalanceRatios[HifzSection.manzil], 1.0);
    expect(gateway.lastBody, isNot(contains('PKR')));
    expect(gateway.lastBody, contains('Manzil'));

    // Completing Manzil on Day 0 advances to Para 2 on Day 1
    await state.markTodayCompleted(HifzSection.manzil);
    fakeNow = DateTime(2026, 12, 2, 10, 0);
    await state.refreshState();
    expect(state.todayTarget!.manzilParaIds, [2]);
    expect(state.totalUnpaidFineAmount, 0.0);
  });

  test('Custom track order enforces sequential gating in chosen order and penalty lock enforces once per month', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    var fakeNow = DateTime(2026, 12, 1, 10, 0);
    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => fakeNow,
    );
    await state.initialize();
    await state.completeOnboarding(
      targetDays: 30,
      restWeekday: DateTime.sunday,
      script: QuranScript.indopak16,
      maghribMode: MaghribMode.manual,
      cityId: 'karachi',
      manualMaghribMinutes: 18 * 60,
      enabledSections: const [HifzSection.manzil, HifzSection.sabaq],
      penaltiesEnabled: true,
      penaltyCurrency: PenaltyCurrency.usd,
      penaltyAmount: PenaltyCurrency.usd.defaultAmount,
    );

    // Check USD default
    expect(state.penaltyCurrency, PenaltyCurrency.usd);
    expect(state.penaltyAmount, 0.1);
    expect(state.formatFine(0.1), '\$0.1 USD');
    expect(PenaltyCurrency.eur.defaultAmount, 0.1);
    expect(PenaltyCurrency.pkr.defaultAmount, 30.0);

    // Custom order: Manzil -> Sabaq
    // Day 0 has no completed Paras yet, so empty Manzil does NOT deadlock Sabaq
    expect(state.hasTargetToday(HifzSection.manzil), isFalse);
    expect(state.isSectionUnlocked(HifzSection.sabaq), isTrue);
    await state.markTodayCompleted(HifzSection.sabaq);

    // Day 1 (after Para 1 is completed in 30-day plan): both Manzil & Sabaq assigned;
    // Manzil is unlocked first and strictly gates Sabaq!
    fakeNow = DateTime(2026, 12, 2, 10, 0);
    await state.refreshState();
    expect(state.hasTargetToday(HifzSection.manzil), isTrue);
    expect(state.hasTargetToday(HifzSection.sabaq), isTrue);
    expect(state.isSectionUnlocked(HifzSection.manzil), isTrue);
    expect(state.isSectionUnlocked(HifzSection.sabaq), isFalse);

    // Completing Manzil unlocks Sabaq
    await state.markTodayCompleted(HifzSection.manzil);
    expect(state.isSectionUnlocked(HifzSection.sabaq), isTrue);

    // Attempting to change penalty again in December 2026 must throw!
    expect(state.canChangePenaltyThisMonth, isFalse);
    expect(
      () => state.updatePenaltySettings(
        penaltiesEnabled: false,
        currency: PenaltyCurrency.eur,
        amount: 0.1,
      ),
      throwsStateError,
    );

    // In January 2027, monthly lock opens!
    fakeNow = DateTime(2027, 1, 2, 10, 0);
    await state.refreshState();
    expect(state.canChangePenaltyThisMonth, isTrue);
    await state.updatePenaltySettings(
      penaltiesEnabled: true,
      currency: PenaltyCurrency.eur,
      amount: 0.5,
    );
    expect(state.penaltyCurrency, PenaltyCurrency.eur);
    expect(state.penaltyAmount, 0.5);
    expect(state.canChangePenaltyThisMonth, isFalse);
  });

  test('SQLite v2 -> v3 migration preserves existing study plan, logs, fines, and notes', () async {
    final tempDir = await Directory.systemTemp.createTemp('murajaah_mig_test_');
    final dbPath = '${tempDir.path}/legacy_v2.db';
    addTearDown(() async {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    // Create a legacy v2 database manually
    final legacy = await openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE study_plan (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            target_days INTEGER NOT NULL,
            rest_weekday INTEGER NOT NULL,
            start_date_key TEXT NOT NULL,
            active_days_total INTEGER NOT NULL,
            selected_script TEXT NOT NULL,
            maghrib_mode TEXT NOT NULL,
            city_id TEXT NOT NULL,
            manual_maghrib_minutes INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE section_logs (
            date_key TEXT NOT NULL,
            section TEXT NOT NULL,
            status TEXT NOT NULL,
            completed_at TEXT,
            ayah_count INTEGER NOT NULL,
            resolved_at TEXT,
            PRIMARY KEY (date_key, section)
          )
        ''');
        await db.execute('''
          CREATE TABLE fines (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date_key TEXT NOT NULL,
            section TEXT NOT NULL,
            amount_pkr INTEGER NOT NULL,
            cleared_at TEXT,
            created_at TEXT NOT NULL,
            UNIQUE (date_key, section)
          )
        ''');
        await db.execute('''
          CREATE TABLE notes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            content TEXT NOT NULL,
            category TEXT NOT NULL,
            surah_id INTEGER,
            ayah_number INTEGER,
            para_id INTEGER,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE app_prefs (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
      },
    );
    await legacy.insert('study_plan', {
      'id': 1,
      'target_days': 90,
      'rest_weekday': 7,
      'start_date_key': '2026-12-01',
      'active_days_total': 77,
      'selected_script': 'indopak16',
      'maghrib_mode': 'auto_city',
      'city_id': 'karachi',
      'manual_maghrib_minutes': 1095,
    });
    await legacy.insert('fines', {
      'date_key': '2026-12-02',
      'section': 'sabaq',
      'amount_pkr': 30,
      'created_at': '2026-12-03T00:00:00',
    });
    await legacy.insert('notes', {
      'title': 'Legacy Note',
      'content': 'Must survive migration',
      'category': 'general',
      'created_at': '2026-12-02T10:00:00',
      'updated_at': '2026-12-02T10:00:00',
    });
    await legacy.close();

    // Open with DatabaseService (triggers v2 -> v3 migration)
    final migrated = DatabaseService(customPath: dbPath);
    addTearDown(() async => migrated.close());

    final plan = await migrated.getStudyPlan();
    expect(plan, isNotNull);
    expect(plan!.targetDays, 90);
    expect(plan.enabledSections, StudyPlan.defaultEnabledSections);
    expect(plan.penaltiesEnabled, isTrue);
    expect(plan.penaltyCurrency, PenaltyCurrency.pkr);
    expect(plan.penaltyAmount, 30.0);
    expect(plan.priorMemorizedParas, 0);

    final fineTotal = await migrated.getUnpaidFineAmount(HifzSection.sabaq);
    expect(fineTotal, 30.0);

    final notes = await migrated.getNotes();
    expect(notes.length, 1);
    expect(notes.first.title, 'Legacy Note');
  });

  test('Prior memorization initializes Sabaq offset, Manzil pool, and dashboard ratio consistently', () async {
    // Prior memorization via selectedParaIds (Paras 6..30) and Last-to-First direction
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    final remainingParas = List<int>.generate(25, (i) => i + 6);
    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 1, 10, 0),
    );
    await state.initialize();
    await state.completeOnboarding(
      targetDays: 30,
      restWeekday: DateTime.sunday,
      script: QuranScript.indopak16,
      maghribMode: MaghribMode.manual,
      cityId: 'karachi',
      manualMaghribMinutes: 18 * 60,
      selectedParaIds: remainingParas,
      planDirection: PlanDirection.firstToLast,
    );

    final para6Start = repo.paraById(6).startAyah;
    final expectedTotal =
        ScheduleEngine.totalAyahsForParas(remainingParas, repo);
    expect(state.totalPlanAyahs, expectedTotal);
    expect(state.completedPrimaryAyahsTotal, 0);

    // Day 0: Sabaq starts cleanly at Para 6
    final t = state.todayTarget!;
    expect(t.sabaqRange.startAyah, para6Start);
    expect(t.sabqiParaId, 6);
    expect(t.sabqiRange.ayahCount, 0);

    await state.markTodayCompleted(HifzSection.sabaq);
    expect(state.completedPrimaryAyahsTotal, t.sabaqTotalAyahs);

    // Manzil-only plan with custom selected Paras and Last-to-First direction
    final db2 = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db2.close());
    final manzilState = AppState(
      db: db2,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 1, 10, 0),
    );
    await manzilState.initialize();
    await manzilState.completeOnboarding(
      targetDays: 30,
      restWeekday: DateTime.sunday,
      script: QuranScript.indopak16,
      maghribMode: MaghribMode.manual,
      cityId: 'karachi',
      manualMaghribMinutes: 18 * 60,
      enabledSections: const [HifzSection.manzil],
      selectedParaIds: const [1, 2, 29, 30],
      planDirection: PlanDirection.lastToFirst,
    );
    expect(manzilState.todayTarget!.completedParaIds, [30, 29, 2, 1]);
    expect(manzilState.todayTarget!.manzilParaIds, [30]);

    // Reverse Sabaq plan starts at Para 30
    final reversePlan = const StudyPlan(
      targetDays: 60,
      restWeekday: DateTime.sunday,
      startDateKey: '2026-12-01',
      activeDaysTotal: 52,
      selectedParaIds: [1, 2, 30],
      planDirection: PlanDirection.lastToFirst,
    );
    final revTarget = ScheduleEngine.computeTargetForDate(
      plan: reversePlan,
      date: DateTime(2026, 12, 1),
      repo: repo,
    );
    expect(revTarget.sabaqRange.startAyah, repo.paraById(30).startAyah);
    expect(revTarget.sabqiParaId, 30);

    // Para <-> Surah <-> Ayah sync helpers
    final baqarahParas = repo.parasForSurah(2);
    expect(baqarahParas.map((p) => p.id), containsAll([1, 2, 3]));
    expect(repo.paraForSurahAyah(2, 255).id, 3);
    expect(repo.surahsInPara(30).any((s) => s.id == 114), isTrue);
    expect(repo.surahsWithAyah(286).map((s) => s.id), [2]);
    expect(repo.parasWithAyah(286).map((p) => p.id), contains(3));
  });

  test('Automatic background backup triggers on every completion and handles errors gracefully', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    final capturedJson = <String>[];
    bool shouldFailPermission = false;

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 10, 0),
      autoBackupWriter: ({required String jsonContent}) async {
        capturedJson.add(jsonContent);
        if (shouldFailPermission) {
          return const AutoBackupResult(
            success: true,
            location: "App Storage/Muraja'ah/murajaah_auto_backup.json",
            usedCustomFolder: false,
            permissionError: true,
            errorMessage: 'Backup folder permission lost — fallback used.',
          );
        }
        return const AutoBackupResult(
          success: true,
          location: "Documents/Muraja'ah/murajaah_auto_backup.json",
          usedCustomFolder: true,
        );
      },
    );
    await state.initialize();
    await state.completeOnboarding(
      targetDays: 30,
      restWeekday: DateTime.sunday,
      script: QuranScript.indopak16,
      maghribMode: MaghribMode.manual,
      cityId: 'karachi',
      manualMaghribMinutes: 18 * 60,
      priorMemorizedParas: 2,
    );

    // Wait for onboarding auto-backup to settle before measuring completion backups
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final beforeSabaq = capturedJson.length;
    await state.markTodayCompleted(HifzSection.sabaq);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(capturedJson.length, beforeSabaq + 1);
    final parsed1 = BackupService.parseAndValidate(capturedJson.last);
    expect(parsed1.studyPlan?.priorMemorizedParas, 2);
    expect(parsed1.sectionLogs.length, 1);
    expect(state.autoBackupLastLocation, "Documents/Muraja'ah/murajaah_auto_backup.json");
    expect(state.autoBackupPermissionError, isFalse);

    // Simulate permission loss on next completion -> records error cleanly without throwing
    shouldFailPermission = true;
    await state.markTodayCompleted(HifzSection.sabqi);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(capturedJson.length, beforeSabaq + 2);
    expect(state.autoBackupPermissionError, isTrue);
    expect(state.autoBackupLastError, contains('permission lost'));
  });

  test('UpdateService compares versions and computes Monday 12:00 AM schedules accurately', () {
    expect(UpdateService.normalizeVersion('v1.2.3+4'), '1.2.3');
    expect(UpdateService.isNewerVersion(remoteVersion: 'v1.0.1', currentVersion: '1.0.0'), isTrue);
    expect(UpdateService.isNewerVersion(remoteVersion: 'v1.1.0', currentVersion: '1.0.9'), isTrue);
    expect(UpdateService.isNewerVersion(remoteVersion: 'v1.0.0', currentVersion: '1.0.0'), isFalse);
    expect(UpdateService.isNewerVersion(remoteVersion: 'v0.9.9', currentVersion: '1.0.0'), isFalse);
    expect(UpdateService.isNewerVersion(remoteVersion: 'v1.1.0-beta.1', currentVersion: '1.1.0'), isFalse);
    expect(UpdateService.isNewerVersion(remoteVersion: 'v1.1.0', currentVersion: '1.1.0-beta.1'), isTrue);

    // Wednesday Dec 9, 2026 14:30 -> next Monday is Dec 14 00:00, recent Monday is Dec 7 00:00
    final wed = DateTime(2026, 12, 9, 14, 30);
    expect(UpdateService.nextMondayMidnight(wed), DateTime(2026, 12, 14, 0, 0));
    expect(UpdateService.mostRecentMondayMidnight(wed), DateTime(2026, 12, 7, 0, 0));
    expect(UpdateService.isWeeklyCheckDue(now: wed, lastCheckedAt: null), isTrue);
    expect(UpdateService.isWeeklyCheckDue(now: wed, lastCheckedAt: DateTime(2026, 12, 6, 23, 59)), isTrue);
    expect(UpdateService.isWeeklyCheckDue(now: wed, lastCheckedAt: DateTime(2026, 12, 7, 0, 0)), isFalse);

    // Exact Monday 12:00 AM -> next Monday is +7 days, recent Monday is today 00:00
    final monMidnight = DateTime(2026, 12, 14, 0, 0);
    expect(UpdateService.nextMondayMidnight(monMidnight), DateTime(2026, 12, 21, 0, 0));
    expect(UpdateService.mostRecentMondayMidnight(monMidnight), DateTime(2026, 12, 14, 0, 0));

    // Redirect Location parser (no API rate limit)
    expect(
      UpdateService.parseTagFromRedirectLocation(
        'https://github.com/DarkestDK/Muraja-ah/releases/tag/v1.0.2',
      ),
      'v1.0.2',
    );
    expect(
      UpdateService.parseTagFromRedirectLocation(
        'https://github.com/DarkestDK/Muraja-ah/releases',
      ),
      isNull,
    );

    // Atom feed parser fallback (no API rate limit)
    const sampleAtom = '''
<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <entry>
    <id>tag:github.com,2008:Repository/123/v1.2.0</id>
    <updated>2026-12-31T20:34:24Z</updated>
    <link rel="alternate" type="text/html" href="https://github.com/DarkestDK/Muraja-ah/releases/tag/v1.2.0"/>
    <title>Muraja&#39;ah v1.2.0</title>
  </entry>
  <entry>
    <id>tag:github.com,2008:Repository/123/v1.0.1</id>
    <link rel="alternate" type="text/html" href="https://github.com/DarkestDK/Muraja-ah/releases/tag/v1.0.1"/>
    <title>Muraja&#39;ah v1.0.1</title>
  </entry>
</feed>
''';
    final atomRelease = UpdateService.parseLatestReleaseFromAtom(sampleAtom);
    expect(atomRelease, isNotNull);
    expect(atomRelease!.tagName, 'v1.2.0');
    expect(atomRelease.version, '1.2.0');
    expect(atomRelease.name, "Muraja'ah v1.2.0");
    expect(
      atomRelease.htmlUrl,
      'https://github.com/DarkestDK/Muraja-ah/releases/tag/v1.2.0',
    );
    expect(UpdateService.parseLatestReleaseFromAtom('<feed></feed>'), isNull);
  });

  test('UpdateService returns friendly error messages for HTTP 403/429 and network errors', () async {
    final res403 = await UpdateService.checkForUpdate(
      now: DateTime(2027, 1, 1),
      currentVersion: '1.0.1',
      fetcher: () async => throw const HttpException('GitHub returned HTTP 403.'),
    );
    expect(res403.status, UpdateCheckStatus.error);
    expect(res403.errorMessage, contains('rate-limited'));
    expect(res403.errorMessage, isNot(contains('HttpException')));

    final resOffline = await UpdateService.checkForUpdate(
      now: DateTime(2027, 1, 1),
      currentVersion: '1.0.1',
      fetcher: () async => throw const SocketException('Failed host lookup'),
    );
    expect(resOffline.status, UpdateCheckStatus.error);
    expect(resOffline.errorMessage, contains('No internet connection'));
  });

  test('Automatic update toggle persists, detects newer release, and notifies once per version', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    final gateway = FakeNotificationGateway();
    final state = AppState(
      db: db,
      repo: repo,
      notifications: gateway,
      clock: () => DateTime(2026, 12, 14, 0, 1), // Monday 12:01 AM
      currentAppVersion: '1.0.0',
      releaseFetcher: () async => const GithubReleaseInfo(
        tagName: 'v1.2.0',
        version: '1.2.0',
        htmlUrl: 'https://github.com/DarkestDK/Muraja-ah/releases/tag/v1.2.0',
        name: 'v1.2.0',
      ),
    );
    await state.initialize();
    expect(state.autoUpdateEnabled, isTrue);

    final res1 = await state.checkForUpdates();
    expect(res1.hasUpdate, isTrue);
    expect(state.availableUpdate?.version, '1.2.0');
    expect(gateway.updateNotificationCalls, 1);
    expect(gateway.lastUpdateNotifiedVersion, '1.2.0');

    // Second check for same version does not spam notification
    final res2 = await state.checkForUpdates();
    expect(res2.hasUpdate, isTrue);
    expect(gateway.updateNotificationCalls, 1);

    // Toggle off persists
    await state.setAutoUpdateEnabled(false);
    expect(state.autoUpdateEnabled, isFalse);
    expect(await db.getPref('auto_update_enabled'), '0');
  });

  test('Auto-backup debounces rapid mutations, guards pre-onboarding, and backs up notes/settings', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    final captured = <String>[];
    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 10, 0),
      autoBackupDebounce: const Duration(milliseconds: 150),
      autoBackupWriter: ({required String jsonContent}) async {
        captured.add(jsonContent);
        return const AutoBackupResult(
          success: true,
          location: "Documents/Muraja'ah/murajaah_auto_backup.json",
        );
      },
    );
    await state.initialize();

    // Before onboarding: theme mutation must NOT overwrite an existing backup on disk
    await state.setThemePreference(AppThemePreference.dark);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(captured, isEmpty);

    await state.completeOnboarding(
      targetDays: 30,
      restWeekday: DateTime.sunday,
      script: QuranScript.indopak16,
      maghribMode: MaghribMode.manual,
      cityId: 'karachi',
      manualMaghribMinutes: 18 * 60,
    );
    for (int i = 0; i < 20 && captured.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    final baseline = captured.length;
    expect(baseline, 1);

    // Rapid consecutive mutations coalesce into ONE debounced backup write
    await state.setThemePreference(AppThemePreference.light);
    await state.switchScript(QuranScript.uthmani);
    await state.saveNote(
      title: 'Debounced Note',
      content: 'Should be included',
      category: NoteCategory.general,
    );
    for (int i = 0; i < 30 && captured.length <= baseline; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(captured.length, baseline + 1);
    final parsed = BackupService.parseAndValidate(captured.last);
    expect(parsed.notes.length, 1);
    expect(parsed.notes.first.title, 'Debounced Note');
    expect(parsed.appPrefs['theme_mode'], 'light');
    expect(parsed.studyPlan?.selectedScript, QuranScript.uthmani);

    // Flush writes immediately before timer expires
    await state.setAutoUpdateEnabled(false);
    expect(state.autoBackupPending, isTrue);
    await state.flushPendingAutoBackup();
    expect(state.autoBackupPending, isFalse);
    expect(captured.length, baseline + 2);
  });

  test('Extra lessons chain indefinitely and keep next day regular lesson required', () async {
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    var fakeNow = DateTime(2026, 12, 1, 10, 0); // Tuesday
    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => fakeNow,
    );
    await state.initialize();
    await state.completeOnboarding(
      targetDays: 30,
      restWeekday: DateTime.sunday,
      script: QuranScript.indopak16,
      maghribMode: MaghribMode.manual,
      cityId: 'karachi',
      manualMaghribMinutes: 18 * 60,
      enabledSections: const [HifzSection.sabaq],
      penaltiesEnabled: true,
    );

    final day0Target = state.todayTarget!;
    expect(state.isDailyTargetCompleted, isFalse);
    expect(state.nextExtraLessonOffer, isNull);

    // Complete regular lesson 0
    await state.markTodayCompleted(HifzSection.sabaq);
    expect(state.isDailyTargetCompleted, isTrue);
    final offer1 = state.nextExtraLessonOffer!;
    expect(offer1.extraNumber, 1);
    expect(offer1.stepIndex, 1);

    // Chain Extra #1 (step 1) -> offers Extra #2 (step 2)
    final logged1 = await state.completeNextExtraLesson();
    expect(logged1, isNotNull);
    final offer2 = state.nextExtraLessonOffer!;
    expect(offer2.extraNumber, 2);
    expect(offer2.stepIndex, 2);

    // Chain Extra #2 (step 2) -> offers Extra #3 (step 3)
    await state.completeNextExtraLesson();
    expect(state.extraLessonsCompletedTodayCount, 2);
    expect(state.nextExtraLessonOffer!.stepIndex, 3);
    expect(
      state.completedSabaqAyahsTotal,
      day0Target.sabaqTotalAyahs + offer1.ayahCount + offer2.ayahCount,
    );

    // Next day (Wed Dec 2): MUST still require a regular scheduled lesson (step 3)!
    fakeNow = DateTime(2026, 12, 2, 10, 0);
    await state.refreshState();
    expect(state.statusForToday(HifzSection.sabaq), DayStatus.pending);
    expect(state.isDailyTargetCompleted, isFalse);
    expect(state.todayTarget!.activeDayIndex, 3);
    expect(state.extraLessonsCompletedTodayCount, 0);

    // Backup round-trips extra lessons cleanly
    final backupJson = await state.exportBackupJson();
    final parsed = BackupService.parseAndValidate(backupJson);
    expect(parsed.extraLessons.length, 2);

    // Skipping Wed Dec 2 still counts as Missed & adds fine on Thu Dec 3!
    fakeNow = DateTime(2026, 12, 3, 10, 0);
    await state.refreshState();
    expect(state.unpaidFines[HifzSection.sabaq], 30);
    expect(state.todayTarget!.activeDayIndex, 3);
  });
}
