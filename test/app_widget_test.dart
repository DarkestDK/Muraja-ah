import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:murajaah_hifz/main.dart';
import 'package:murajaah_hifz/models/hifz_models.dart';
import 'package:murajaah_hifz/models/quran_models.dart';
import 'package:murajaah_hifz/screens/quran_reader_screen.dart';
import 'package:murajaah_hifz/services/app_state.dart';
import 'package:murajaah_hifz/services/database_service.dart';
import 'package:murajaah_hifz/services/update_service.dart';
import 'package:murajaah_hifz/theme/app_theme.dart';
import 'package:murajaah_hifz/widgets/section_progress_chart.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'quran_repository_test.dart';
import 'schedule_and_accountability_test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  testWidgets('Full onboarding -> dashboard -> script switch -> section completion -> notes flow',
      (WidgetTester tester) async {
    final repo = loadRepoFromDisk();
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 13, 0),
      releaseFetcher: () async => null,
    );
    addTearDown(state.dispose);
    await state.initialize();

    await tester.pumpWidget(MurajaahApp(state: state));
    await tester.pumpAndSettle();

    // 1. First launch opens step-by-step Onboarding Wizard (no login/sign-up)
    expect(find.text('Select Paras'), findsOneWidget);
    expect(find.text('Step 1 of 6'), findsOneWidget);
    expect(find.text('First Para'), findsOneWidget);
    expect(find.text('Last Para'), findsOneWidget);

    // Step 1 -> Step 2 (Revision Tracks)
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Choose Revision Tracks'), findsOneWidget);

    // Step 2 -> Step 3 (Track Order)
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Daily Track Order'), findsOneWidget);

    // Step 3 -> Step 4 (Duration & Rest Day)
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Duration & Rest Day'), findsOneWidget);
    expect(find.text('3 mo'), findsOneWidget);
    expect(find.text('18 mo'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);

    // Step 4 -> Step 5 (Script & Reminder)
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Script & Reminder'), findsOneWidget);

    // Step 5 -> Step 6 (Accountability & Plan Summary with daily target)
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Accountability'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Daily Target'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Daily Target'), findsOneWidget);

    await tester.tap(find.text('Start Plan'));
    await tester.pumpAndSettle();

    // 2. Dashboard: no script switcher, no Notes card, Revision Ratio visible for multi-track
    expect(find.text('Muraja\'ah'), findsOneWidget);
    expect(find.text('Uthmani Script'), findsNothing);
    expect(find.text('16-Line IndoPak'), findsNothing);
    expect(find.text('Hifz Notes & Mutashabihat'), findsNothing);
    expect(find.text('Revision Ratio'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Starts after completing your first Para'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Starts after completing your first Para'),
      findsOneWidget,
    );

    // 3. Switch script from Settings (default Quran selection lives in Settings only)
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.textContaining('Notifications & exact alarms enabled'), findsNothing);
    await tester.tap(find.text('Uthmani Script'));
    await tester.pumpAndSettle();
    expect(state.selectedScript, QuranScript.uthmani);
    await tester.scrollUntilVisible(
      find.text('About Me'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('https://github.com/DarkestDK'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 4. Navigate to Sabaq dedicated tab
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Sabaq'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Read Sabaq'), findsOneWidget);
    expect(find.text('Sabaq Fine'), findsOneWidget);

    // Jump to Quran Reader and mark Sabaq Completed via confirmation dialog
    await tester.tap(find.text('Read Sabaq'));
    await tester.pumpAndSettle();
    expect(find.text('Sabaq Reader'), findsOneWidget);

    await tester.tap(find.text('Mark Sabaq Done'));
    await tester.pumpAndSettle();
    expect(find.text('Complete Sabaq?'), findsOneWidget);
    expect(find.textContaining('cannot be undone'), findsOneWidget);
    await tester.tap(find.text('Don\'t show this again'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark Complete'));
    await tester.pumpAndSettle();
    expect(state.statusForToday(HifzSection.sabaq), DayStatus.completed);
    expect(state.skipCompleteConfirm, isTrue);
    expect(state.completedSabaqAyahsTotal, greaterThan(0));

    // Return to Sabaq tab -> locked complete (no undo button)
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Completed Today'), findsOneWidget);
    expect(find.textContaining('Undo'), findsNothing);

    // 5. Navigate to Notes tab: renamed, no Transition chip, create note
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Notes'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Muraja\'ah Notes'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Transition'), findsNothing);
    expect(find.text('No Notes Yet'), findsOneWidget);

    await tester.tap(find.text('New Note'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Title'),
      'Surah Al-Fatihah Check',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Note'),
      'Verify madd on wa lad-daalleen.',
    );
    await tester.tap(find.text('Save Note'));
    await tester.pumpAndSettle();

    expect(find.text('Surah Al-Fatihah Check'), findsOneWidget);
  });

  testWidgets('Missed fine display, Maghrib urgent banner, and 1st-Friday unlock UI flow',
      (WidgetTester tester) async {
    final repo = loadRepoFromDisk();
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    // Start plan on Tue Dec 1, 2026; current time = Thu Dec 3, 2026 at 20:00 (after Maghrib)
    await db.saveStudyPlan(
      const StudyPlan(
        targetDays: 30,
        restWeekday: DateTime.sunday,
        startDateKey: '2026-12-01',
        activeDaysTotal: 26,
        cityId: 'karachi',
      ),
    );

    DateTime fakeNow = DateTime(2026, 12, 3, 20, 0);
    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => fakeNow,
      releaseFetcher: () async => null,
    );
    addTearDown(state.dispose);
    await state.initialize();

    await tester.pumpWidget(MurajaahApp(state: state));
    await tester.pumpAndSettle();

    // Maghrib urgent banner should be visible on dashboard
    expect(
      find.textContaining('MAGHRIB').evaluate().isNotEmpty ||
          find.textContaining('SUNSET').evaluate().isNotEmpty ||
          find.textContaining('DAYLIGHT').evaluate().isNotEmpty ||
          find.textContaining('HAFIZ').evaluate().isNotEmpty ||
          find.textContaining('ISHA').evaluate().isNotEmpty ||
          find.textContaining('MURAJA').evaluate().isNotEmpty ||
          find.textContaining('QURAN').evaluate().isNotEmpty ||
          find.textContaining('STREAK').evaluate().isNotEmpty,
      isTrue,
    );
    expect(find.text('Open Sabaq'), findsOneWidget);
    // Pointer-based resume: Dec 1 Sabaq missed (30 PKR), Dec 2 Sabaq missed (30 PKR) -> 60 PKR total
    expect(find.text('Total Fine: 60 PKR'), findsOneWidget);

    // Open Sabaq tab -> Clear Fine button must be locked on Thu Dec 3
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Sabaq'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('60 PKR'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('60 PKR'), findsOneWidget);
    expect(find.textContaining('Unlocks'), findsOneWidget);

    // Advance clock to 1st Friday (Dec 4, 2026 at 10:00) and refresh
    fakeNow = DateTime(2026, 12, 4, 10, 0);
    await state.refreshState();
    await tester.pumpAndSettle();

    // Now Dec 1, 2, 3 missed -> 90 PKR; 1st Friday unlock active!
    final clearBtnFinder = find.text('Reset Fine · 90 PKR');
    await tester.scrollUntilVisible(
      clearBtnFinder,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(clearBtnFinder, findsOneWidget);
    await tester.tap(clearBtnFinder);
    await tester.pumpAndSettle();

    // Fine reset message encourages charity/voluntary support + Contact option
    expect(find.textContaining('charity'), findsOneWidget);
    expect(find.text('Contact'), findsOneWidget);
    await tester.tap(find.text('Reset Fine'));
    await tester.pumpAndSettle();
    expect(state.unpaidFines[HifzSection.sabaq], 0);
  });

  testWidgets('Home hides (offline), Settings cleans alert preview & adds Backup, Notes chips use crisp white in Light Mode',
      (WidgetTester tester) async {
    final repo = loadRepoFromDisk();
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    await db.saveStudyPlan(
      const StudyPlan(
        targetDays: 30,
        restWeekday: DateTime.sunday,
        startDateKey: '2026-12-08',
        activeDaysTotal: 26,
      ),
    );

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 13, 0),
      releaseFetcher: () async => null,
    );
    addTearDown(state.dispose);
    await state.initialize();
    await state.saveNote(
      title: 'Note One',
      content: 'Content One',
      category: NoteCategory.mutashabihat,
    );
    await state.saveNote(
      title: 'Note Two',
      content: 'Content Two',
      category: NoteCategory.transition,
    );

    await tester.pumpWidget(MurajaahApp(state: state));
    await tester.pumpAndSettle();

    // 1. Home has no Notes card and no offline copy
    expect(find.textContaining('offline'), findsNothing);
    expect(find.text('Hifz Notes & Mutashabihat'), findsNothing);

    // 2. Settings displays reorganized sections & Backup & Restore
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Quran & Display'), findsOneWidget);
    expect(find.textContaining('Today\'s Alert'), findsNothing);
    expect(find.text('Test Alert'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Backup & Restore'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Auto Backup'), findsOneWidget);
    expect(find.text('Choose Folder'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(find.text('Import'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // 3. Notes Light Mode chip contrast: unselected chips use pure white bg & dark text
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Notes'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Mutashabihat'));
    await tester.pumpAndSettle();

    final allChip = tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'All'));
    final mutaChip = tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Mutashabihat'));
    expect(allChip.selected, isFalse);
    expect(allChip.backgroundColor, Colors.white);
    expect(allChip.labelStyle?.color, AppColors.light.ink);
    expect(mutaChip.selected, isTrue);
    expect(mutaChip.selectedColor, AppColors.light.emeraldButton);
    expect(mutaChip.labelStyle?.color, Colors.white);

    // Total count on Home must remain 2 even while Notes tab is filtered
    expect(state.totalNotesCount, 2);
  });

  testWidgets('Consistency label fits cleanly inside SectionProgressChart on narrow screens',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: SectionProgressChart(
              section: HifzSection.manzil,
              logs: const [
                SectionLog(
                  dateKey: '2026-12-03',
                  section: HifzSection.manzil,
                  status: DayStatus.completed,
                  ayahCount: 148,
                ),
              ],
              today: DateTime(2026, 12, 4),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final cardBox = tester.getRect(find.byType(Card));
    final consistencyBox = tester.getRect(find.text('100% Consistency'));
    expect(consistencyBox.right, lessThanOrEqualTo(cardBox.right));
    expect(consistencyBox.left, greaterThanOrEqualTo(cardBox.left));
  });

  testWidgets('Dark mode toggle persists and applies high-contrast Quran reader colors',
      (WidgetTester tester) async {
    final repo = loadRepoFromDisk();
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    await db.saveStudyPlan(
      const StudyPlan(
        targetDays: 30,
        restWeekday: DateTime.sunday,
        startDateKey: '2026-12-08',
        activeDaysTotal: 26,
      ),
    );

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 13, 0),
      releaseFetcher: () async => null,
    );
    addTearDown(state.dispose);
    await state.initialize();

    await tester.pumpWidget(MurajaahApp(state: state));
    await tester.pumpAndSettle();

    // Open Settings and switch to Dark theme
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(state.themePreference, AppThemePreference.dark);
    expect(await db.getPref('theme_mode'), 'dark');
    final matApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(matApp.themeMode, ThemeMode.dark);
    expect(Theme.of(tester.element(find.text('Settings'))).brightness,
        Brightness.dark);

    // Go back, open Sabaq tab and verify high-contrast dark Quran surface/text
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Sabaq'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read Sabaq'));
    await tester.pumpAndSettle();

    final readerCtx = tester.element(find.text('Sabaq Reader'));
    final colors = AppColors.of(readerCtx);
    expect(colors.quranPageBg, AppColors.dark.quranPageBg);
    expect(colors.quranText, AppColors.dark.quranText);
  });

  testWidgets('Back button returns to Home from non-Home tabs and shows Confirm Exit dialog on Home',
      (WidgetTester tester) async {
    final repo = loadRepoFromDisk();
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    await db.saveStudyPlan(
      const StudyPlan(
        targetDays: 30,
        restWeekday: DateTime.sunday,
        startDateKey: '2026-12-08',
        activeDaysTotal: 26,
        enabledSections: [HifzSection.manzil],
        penaltiesEnabled: false,
      ),
    );

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 13, 0),
      releaseFetcher: () async => null,
    );
    addTearDown(state.dispose);
    await state.initialize();

    await tester.pumpWidget(MurajaahApp(state: state));
    await tester.pumpAndSettle();

    // Manzil-only plan shows only Home, Manzil, Notes in bottom NavigationBar
    final navBar = find.byType(NavigationBar);
    expect(find.descendant(of: navBar, matching: find.text('Home')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('Manzil')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('Notes')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('Sabaq')), findsNothing);
    expect(find.descendant(of: navBar, matching: find.text('Sabqi')), findsNothing);
    expect(find.text('Penalty-Free'), findsOneWidget);
    // Revision Ratio is hidden when plan only has Manzil
    expect(find.text('Revision Ratio'), findsNothing);

    // Open Manzil tab -> fine UI completely hidden in penalty-free mode
    await tester.tap(find.descendant(of: navBar, matching: find.text('Manzil')));
    await tester.pumpAndSettle();
    expect(find.text('Manzil Fine'), findsNothing);

    // Navigate to Notes tab
    await tester.tap(find.descendant(of: navBar, matching: find.text('Notes')));
    await tester.pumpAndSettle();
    expect(find.text('Muraja\'ah Notes'), findsOneWidget);

    // System back on Notes tab returns to Home tab (no exit dialog)
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Muraja\'ah'), findsOneWidget);
    expect(find.text('Exit Muraja\'ah?'), findsNothing);

    // System back on Home tab opens Confirm Exit dialog
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Exit Muraja\'ah?'), findsOneWidget);

    // Tapping Stay dismisses cleanly
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.text('Exit Muraja\'ah?'), findsNothing);
  });

  testWidgets('Mushaf reader preserves exact single-line boundaries when scaled down on narrow screens',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = loadRepoFromDisk();
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    await db.saveStudyPlan(
      const StudyPlan(
        targetDays: 30,
        restWeekday: DateTime.sunday,
        startDateKey: '2026-12-08',
        activeDaysTotal: 26,
        selectedScript: QuranScript.indopak16,
      ),
    );

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 13, 0),
      releaseFetcher: () async => null,
    );
    addTearDown(state.dispose);
    await state.initialize();

    // Start on Page 4 (Al-Baqarah full 16-line IndoPak page & 15-line Uthmani page, ayahIdx 24)
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: QuranReaderScreen(
          state: state,
          section: HifzSection.sabaq,
          initialAyah: 24,
          highlightStartAyah: 24,
          highlightEndAyah: 30,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scale down below standard (15pt) and verify every Mushaf line is strictly 1 line
    await tester.tap(find.byTooltip('Font Size'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extra Small (15pt)'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final mushafRichTextFinder = find.descendant(
      of: find.descendant(
        of: find.byType(PageView),
        matching: find.byType(FittedBox),
      ),
      matching: find.byType(RichText),
    );
    final indoRichTexts = tester
        .widgetList<RichText>(mushafRichTextFinder)
        .where((rt) => !rt.softWrap)
        .toList();
    expect(indoRichTexts.length, greaterThanOrEqualTo(16));
    for (final rt in indoRichTexts) {
      expect(rt.softWrap, isFalse);
      expect(rt.maxLines, 1);
      final rp = tester.renderObject(find.byWidget(rt)) as RenderParagraph;
      expect(rp.didExceedMaxLines, isFalse);
      expect(rp.size.height, lessThan(45));
    }

    // Switch to Uthmani Script (Page 3 = 15 lines) and verify Compact (19pt)
    await tester.tap(find.text('Uthmani Script'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Font Size'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compact (19pt)'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final uthRichTexts = tester
        .widgetList<RichText>(mushafRichTextFinder)
        .where((rt) => !rt.softWrap)
        .toList();
    expect(uthRichTexts.length, greaterThanOrEqualTo(15));
    for (final rt in uthRichTexts) {
      expect(rt.softWrap, isFalse);
      expect(rt.maxLines, 1);
      final rp = tester.renderObject(find.byWidget(rt)) as RenderParagraph;
      expect(rp.didExceedMaxLines, isFalse);
      expect(rp.size.height, lessThan(50));
    }
  });

  testWidgets('History shows 7 records with Previous button and startup prompts restore if backup exists',
      (WidgetTester tester) async {
    final repo = loadRepoFromDisk();
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    await db.saveStudyPlan(
      const StudyPlan(
        targetDays: 30,
        restWeekday: DateTime.sunday,
        startDateKey: '2026-12-01',
        activeDaysTotal: 26,
        enabledSections: [HifzSection.sabaq],
        penaltiesEnabled: false,
      ),
    );
    for (int d = 1; d <= 10; d++) {
      await db.upsertSectionLog(
        SectionLog(
          dateKey: '2026-12-${d.toString().padLeft(2, '0')}',
          section: HifzSection.sabaq,
          status: DayStatus.completed,
          ayahCount: 20,
        ),
      );
    }

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 11, 10, 0),
      releaseFetcher: () async => null,
    );
    addTearDown(state.dispose);
    await state.initialize();

    await tester.pumpWidget(MurajaahApp(state: state));
    await tester.pumpAndSettle();

    // Sabaq-only hides Revision Ratio
    expect(find.text('Revision Ratio'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Sabaq'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Previous'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('Previous'), findsOneWidget);
    // Tap Previous to load older records beyond 7
    await tester.tap(find.text('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('Previous'), findsNothing);

    // Startup restore prompt on a completely separate fresh DB
    await tester.runAsync(() async {
      final tempDir =
          await Directory.systemTemp.createTemp('murajaah_restore_ui_');
      final freshDb = DatabaseService(customPath: '${tempDir.path}/fresh.db');
      addTearDown(() async {
        await freshDb.close();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final backupJson = await state.exportBackupJson();
      final freshState = AppState(
        db: freshDb,
        repo: repo,
        notifications: FakeNotificationGateway(),
        clock: () => DateTime(2026, 12, 11, 10, 0),
        releaseFetcher: () async => null,
        backupFinder: () async => (
          content: backupJson,
          location: "Documents/Muraja'ah/murajaah_auto_backup.json",
        ),
      );
      addTearDown(freshState.dispose);
      await freshState.initialize();
      expect(freshState.hasOnboarded, isFalse);
      expect(freshState.pendingRestoreBackup, isNotNull);
      await tester.pumpWidget(MurajaahApp(state: freshState));
    });
    await tester.pumpAndSettle();

    expect(find.text('Restore Previous Backup?'), findsOneWidget);
    expect(
      find.textContaining(
        'Kya aap apna previous backup restore karke wahin se apna learning progress continue karna chahte hain?',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Restore'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('Muraja\'ah'), findsOneWidget);
  });

  testWidgets('Automatic Update toggle, update banner, and chained extra lesson UI work seamlessly',
      (WidgetTester tester) async {
    final repo = loadRepoFromDisk();
    final db = DatabaseService(customPath: inMemoryDatabasePath);
    addTearDown(() async => db.close());

    await db.saveStudyPlan(
      const StudyPlan(
        targetDays: 30,
        restWeekday: DateTime.sunday,
        startDateKey: '2026-12-08',
        activeDaysTotal: 26,
        enabledSections: [HifzSection.sabaq],
        penaltiesEnabled: false,
      ),
    );

    final state = AppState(
      db: db,
      repo: repo,
      notifications: FakeNotificationGateway(),
      clock: () => DateTime(2026, 12, 8, 13, 0),
      currentAppVersion: '1.0.0',
      releaseFetcher: () async => const GithubReleaseInfo(
        tagName: 'v1.5.0',
        version: '1.5.0',
        htmlUrl: 'https://github.com/DarkestDK/Muraja-ah/releases/tag/v1.5.0',
        name: 'v1.5.0',
      ),
    );
    addTearDown(state.dispose);
    await state.initialize();
    await state.checkForUpdates();

    await tester.pumpWidget(MurajaahApp(state: state));
    await tester.pumpAndSettle();

    // Update banner shows on Home
    expect(find.textContaining('Update Available'), findsOneWidget);
    expect(find.textContaining('v1.5.0'), findsOneWidget);

    // Settings has Automatic Update toggle
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Automatic Update'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Automatic Update'), findsOneWidget);
    expect(find.text('Check Now'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Complete daily target -> offers Extra Lesson #1 -> #2
    expect(find.text('Daily Target Complete!'), findsNothing);
    await state.markTodayCompleted(HifzSection.sabaq);
    await tester.pumpAndSettle();

    expect(find.text('Daily Target Complete!'), findsOneWidget);
    expect(find.textContaining('Extra Lesson #1'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Mark Done'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Mark Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark Done'));
    await tester.pumpAndSettle();

    expect(find.text('1 Extra Lesson Done Today'), findsOneWidget);
    expect(find.textContaining('Extra Lesson #2'), findsOneWidget);
  });
}
