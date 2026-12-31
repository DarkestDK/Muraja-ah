import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/hifz_models.dart';
import '../models/quran_models.dart';
import '../services/accountability_engine.dart';
import '../services/backup_service.dart';
import '../services/database_service.dart';
import '../services/maghrib_calculator.dart';
import '../services/notification_service.dart';
import '../services/quran_repository.dart';
import '../services/schedule_engine.dart';
import '../services/update_service.dart';
import '../utils/date_utils.dart';

typedef AutoBackupWriter = Future<AutoBackupResult> Function({
  required String jsonContent,
});

typedef BackupFinder = Future<({String content, String location})?> Function();

class AppState extends ChangeNotifier {
  static const MethodChannel _deviceChannel =
      MethodChannel('murajaah_hifz/device_info');
  static const String developerGithubUrl = 'https://github.com/DarkestDK';

  final DatabaseService db;
  final QuranRepository repo;
  final NotificationGateway notifications;
  final AutoBackupWriter _autoBackupWriter;
  final BackupFinder _backupFinder;
  final LatestReleaseFetcher? _releaseFetcher;
  final String? _currentAppVersionOverride;
  final Duration _autoBackupDebounce;
  DateTime Function() clock;

  bool _loading = true;
  bool _promptedPermissions = false;
  StudyPlan? _plan;
  DailyTarget? _todayTarget;
  int _todayBaseSabaqStep = 0;
  int? _todayLastManzilParaId;
  Map<HifzSection, SectionLog> _todayLogs = {};
  List<ExtraLessonLog> _allExtraLessons = [];
  List<ExtraLessonLog> _todayExtraLessons = [];
  Map<HifzSection, double> _unpaidFineAmounts = {
    for (final s in HifzSection.values) s: 0.0,
  };
  List<SectionLog> _allLogs = [];
  Map<HifzSection, List<SectionLog>> _logsBySection = {
    for (final s in HifzSection.values) s: const [],
  };
  List<HifzNote> _allNotes = [];
  List<HifzNote> _notes = [];
  String _activeNoteQuery = '';
  NoteCategory? _activeNoteCategory;
  int? _activeNoteParaId;
  int? _activeNoteSurahId;
  int? _activeNoteAyahNumber;
  AppThemePreference _themePreference = AppThemePreference.system;
  bool _skipCompleteConfirm = false;

  // Startup restore prompt state
  ParsedBackup? _pendingRestoreBackup;
  String? _pendingRestoreLocation;

  // Automatic backup state
  Timer? _autoBackupDebounceTimer;
  bool _autoBackupPending = false;
  bool _autoBackupRunning = false;
  bool _autoBackupQueued = false;
  String? _autoBackupLastAt;
  String? _autoBackupLastLocation;
  String? _autoBackupLastError;
  bool _autoBackupPermissionError = false;
  bool _disposed = false;
  AutoBackupFolderInfo _autoBackupFolder =
      const AutoBackupFolderInfo(hasCustomFolder: false);

  // Automatic update state
  bool _autoUpdateEnabled = true;
  bool _updateChecking = false;
  String _currentAppVersion = UpdateService.defaultCurrentVersion;
  String? _updateLastCheckedAt;
  String? _updateLastError;
  String? _updateDismissedVersion;
  String? _updateNotifiedVersion;
  GithubReleaseInfo? _availableUpdate;
  Timer? _weeklyUpdateTimer;

  @override
  void dispose() {
    _disposed = true;
    _autoBackupDebounceTimer?.cancel();
    _autoBackupDebounceTimer = null;
    _weeklyUpdateTimer?.cancel();
    _weeklyUpdateTimer = null;
    super.dispose();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  AppState({
    required this.db,
    required this.repo,
    required this.notifications,
    DateTime Function()? clock,
    AutoBackupWriter? autoBackupWriter,
    BackupFinder? backupFinder,
    LatestReleaseFetcher? releaseFetcher,
    String? currentAppVersion,
    Duration autoBackupDebounce = const Duration(milliseconds: 500),
  })  : clock = clock ?? DateTime.now,
        _autoBackupWriter = autoBackupWriter ??
            (({required String jsonContent}) =>
                BackupService.saveAutoBackup(jsonContent: jsonContent)),
        _backupFinder = backupFinder ?? (() => BackupService.findExistingBackup()),
        _releaseFetcher = releaseFetcher,
        _currentAppVersionOverride = currentAppVersion,
        _autoBackupDebounce = autoBackupDebounce;

  bool get isLoading => _loading;
  bool get hasOnboarded => _plan != null;
  StudyPlan? get plan => _plan;
  DailyTarget? get todayTarget => _todayTarget;
  QuranScript get selectedScript =>
      _plan?.selectedScript ?? QuranScript.indopak16;
  Map<HifzSection, SectionLog> get todayLogs => _todayLogs;
  List<HifzSection> get enabledSections =>
      _plan?.enabledSections ?? StudyPlan.defaultEnabledSections;
  bool hasSection(HifzSection section) => enabledSections.contains(section);
  bool get penaltiesEnabled => _plan?.penaltiesEnabled ?? true;
  PenaltyCurrency get penaltyCurrency =>
      _plan?.penaltyCurrency ?? PenaltyCurrency.pkr;
  double get penaltyAmount => _plan?.penaltyAmount ?? 30.0;
  bool get canChangePenaltyThisMonth =>
      _plan?.canChangePenaltyInMonth(now) ?? true;
  DateTime get nextPenaltyChangeDate =>
      _plan?.nextPenaltyChangeDate(now) ?? DateTime(now.year, now.month + 1, 1);

  Map<HifzSection, double> get unpaidFineAmounts => _unpaidFineAmounts;
  Map<HifzSection, int> get unpaidFines => {
        for (final e in _unpaidFineAmounts.entries) e.key: e.value.round(),
      };
  double get totalUnpaidFineAmount =>
      _unpaidFineAmounts.values.fold<double>(0.0, (sum, v) => sum + v);
  int get totalUnpaidFinePkr => totalUnpaidFineAmount.round();
  String formatFine(double amount) => penaltyCurrency.formatAmount(amount);
  String formatFineCompact(double amount) =>
      penaltyCurrency.formatCompact(amount);

  List<HifzNote> get notes => _notes;
  int get totalNotesCount => _allNotes.length;
  AppThemePreference get themePreference => _themePreference;
  bool get skipCompleteConfirm => _skipCompleteConfirm;
  int get priorMemorizedParas => _plan?.priorMemorizedParas ?? 0;
  ParsedBackup? get pendingRestoreBackup => _pendingRestoreBackup;
  String? get pendingRestoreLocation => _pendingRestoreLocation;

  bool get autoBackupRunning => _autoBackupRunning;
  bool get autoBackupPending => _autoBackupPending;
  String? get autoBackupLastAt => _autoBackupLastAt;
  String? get autoBackupLastLocation => _autoBackupLastLocation;
  String? get autoBackupLastError => _autoBackupLastError;
  bool get autoBackupPermissionError => _autoBackupPermissionError;
  AutoBackupFolderInfo get autoBackupFolder => _autoBackupFolder;

  bool get autoUpdateEnabled => _autoUpdateEnabled;
  bool get updateChecking => _updateChecking;
  String get currentAppVersion => _currentAppVersion;
  String? get updateLastCheckedAt => _updateLastCheckedAt;
  String? get updateLastError => _updateLastError;
  GithubReleaseInfo? get availableUpdate => _availableUpdate;
  GithubReleaseInfo? get visibleUpdateBanner =>
      (_availableUpdate != null &&
              _availableUpdate!.version != _updateDismissedVersion)
          ? _availableUpdate
          : null;
  DateTime get nextUpdateCheckAt => UpdateService.nextMondayMidnight(now);

  List<ExtraLessonLog> get allExtraLessons =>
      List<ExtraLessonLog>.unmodifiable(_allExtraLessons);
  List<ExtraLessonLog> get todayExtraLessons =>
      List<ExtraLessonLog>.unmodifiable(_todayExtraLessons);
  int get extraLessonsCompletedTodayCount => _todayExtraLessons.length;

  /// True when every assigned regular track for today is completed.
  bool get isDailyTargetCompleted {
    final target = _todayTarget;
    final p = _plan;
    if (target == null || p == null || target.isRestDay) return false;
    final assigned =
        p.enabledSections.where(target.hasAssignmentFor).toList(growable: false);
    if (assigned.isEmpty) return false;
    return assigned.every((s) => statusForToday(s) == DayStatus.completed);
  }

  /// Next chained extra lesson offer after completing today's daily target.
  ExtraLessonOffer? get nextExtraLessonOffer {
    final p = _plan;
    final target = _todayTarget;
    if (p == null || target == null || !isDailyTargetCompleted) return null;
    final todayExtraSabaqCount = _todayExtraLessons
        .where((e) => e.section == HifzSection.sabaq)
        .length;
    final todayExtraManzilLogs = _todayExtraLessons
        .where((e) => e.section == HifzSection.manzil)
        .toList(growable: false);
    return ScheduleEngine.computeNextExtraLessonOffer(
      plan: p,
      repo: repo,
      todayTarget: target,
      baseSabaqStep: _todayBaseSabaqStep,
      todayExtraSabaqCount: todayExtraSabaqCount,
      lastCompletedManzilParaId: _todayLastManzilParaId,
      todayExtraManzilLogs: todayExtraManzilLogs,
    );
  }

  bool get allPlanLessonsCompleted =>
      isDailyTargetCompleted &&
      hasSection(HifzSection.sabaq) &&
      nextExtraLessonOffer == null;

  static Future<bool> openExternalUrl(String url) async {
    try {
      final ok = await _deviceChannel.invokeMethod<bool>(
        'openUrl',
        {'url': url},
      );
      return ok == true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  DateTime get now => clock();

  bool hasTargetToday(HifzSection section) {
    final target = _todayTarget;
    if (target == null || !hasSection(section)) return false;
    return target.hasAssignmentFor(section);
  }

  /// Strict daily sequential gating following the user's chosen track order
  /// in [enabledSections].
  bool isSectionUnlocked(HifzSection section) {
    final target = _todayTarget;
    if (target == null || target.isRestDay || !hasSection(section)) {
      return false;
    }
    final order = enabledSections;
    final idx = order.indexOf(section);
    if (idx <= 0) return true;
    for (int i = 0; i < idx; i++) {
      final prev = order[i];
      if (!target.hasAssignmentFor(prev)) continue;
      if (statusForToday(prev) != DayStatus.completed) {
        return false;
      }
    }
    return true;
  }

  String? sectionLockReason(HifzSection section) {
    if (isSectionUnlocked(section)) return null;
    final target = _todayTarget;
    if (target == null || target.isRestDay || !hasSection(section)) {
      return null;
    }
    final order = enabledSections;
    final idx = order.indexOf(section);
    final pendingPrereqs = <String>[];
    for (int i = 0; i < idx; i++) {
      final prev = order[i];
      if (target.hasAssignmentFor(prev) &&
          statusForToday(prev) != DayStatus.completed) {
        pendingPrereqs.add(prev.title);
      }
    }
    if (pendingPrereqs.isEmpty) return null;
    final prereqText = pendingPrereqs.length == 1
        ? pendingPrereqs.first
        : pendingPrereqs.join(' and ');
    return 'Complete today\'s $prereqText to unlock ${section.title}.';
  }

  bool isResumedToday(HifzSection section) {
    final target = _todayTarget;
    if (target == null || target.isRestDay) return false;
    return target.isResumed(section) && hasTargetToday(section);
  }

  DayStatus statusForToday(HifzSection section) {
    final target = _todayTarget;
    if (target != null && target.isRestDay) return DayStatus.restDay;
    return _todayLogs[section]?.status ?? DayStatus.pending;
  }

  Map<HifzSection, DayStatus> get todayStatusMap => {
        for (final s in enabledSections) s: statusForToday(s),
      };

  bool get showMaghribUrgentBanner {
    final p = _plan;
    if (p == null) return false;
    return MaghribAlertService.shouldShowUrgentBanner(
      plan: p,
      now: now,
      todayStatuses: todayStatusMap,
      target: _todayTarget,
    );
  }

  DateTime? get todayMaghribTime {
    final p = _plan;
    if (p == null) return null;
    return MaghribCalculator.maghribTimeForPlan(p, now);
  }

  bool get isFirstFridayToday => AccountabilityEngine.isFirstFridayOfMonth(now);

  DateTime get nextFirstFriday => AccountabilityEngine.nextFirstFriday(now);

  /// Prior ayahs counted toward the overall Quran completion ring when running
  /// a Sabaq plan with partial prior memorization (1..29 Paras).
  int get priorMemorizedAyahsTotal {
    if (!hasSection(HifzSection.sabaq)) return 0;
    final prior = priorMemorizedParas;
    if (prior <= 0 || prior >= QuranRepository.totalParas) return 0;
    return ScheduleEngine.priorMemorizedAyahCount(prior, repo);
  }

  int get totalPlanAyahs {
    final p = _plan;
    if (p == null) return QuranRepository.totalAyahs;
    return ScheduleEngine.totalAyahsForParas(p.selectedParaIds, repo);
  }

  /// Overall Quran completion percentage (0.0 to 1.0) based on completed
  /// Sabaq Ayahs (or Manzil Ayahs when running a Manzil-only plan) over selected Paras.
  double get overallQuranCompletionRatio {
    final total = totalPlanAyahs;
    if (total <= 0) return 0.0;
    return (completedPrimaryAyahsTotal / total).clamp(0.0, 1.0);
  }

  int get completedPrimaryAyahsTotal => hasSection(HifzSection.sabaq)
      ? completedSabaqAyahsTotal.clamp(0, totalPlanAyahs)
      : completedManzilAyahsTotal.clamp(0, totalPlanAyahs);

  int get completedSabaqAyahsTotal {
    final regular = _allLogs
        .where(
          (l) =>
              l.section == HifzSection.sabaq && l.status == DayStatus.completed,
        )
        .fold<int>(0, (sum, l) => sum + l.ayahCount);
    final extra = _allExtraLessons
        .where((e) => e.section == HifzSection.sabaq)
        .fold<int>(0, (sum, e) => sum + e.ayahCount);
    return regular + extra;
  }

  int get completedManzilAyahsTotal {
    final regular = _allLogs
        .where(
          (l) =>
              l.section == HifzSection.manzil && l.status == DayStatus.completed,
        )
        .fold<int>(0, (sum, l) => sum + l.ayahCount);
    final extra = _allExtraLessons
        .where((e) => e.section == HifzSection.manzil)
        .fold<int>(0, (sum, e) => sum + e.ayahCount);
    return regular + extra;
  }

  /// Total Ayahs completed per enabled section across history (for Revision Ratio display).
  Map<HifzSection, int> get completedAyahsBySection {
    final result = <HifzSection, int>{
      for (final s in enabledSections) s: 0,
    };
    for (final log in _allLogs) {
      if (log.status == DayStatus.completed && result.containsKey(log.section)) {
        result[log.section] = (result[log.section] ?? 0) + log.ayahCount;
      }
    }
    for (final extra in _allExtraLessons) {
      if (result.containsKey(extra.section)) {
        result[extra.section] = (result[extra.section] ?? 0) + extra.ayahCount;
      }
    }
    return result;
  }

  /// Ratio shares (0..1) of today's workload or overall revised volume across enabled sections.
  Map<HifzSection, double> get revisionBalanceRatios {
    final active = enabledSections;
    if (active.isEmpty) return const {};
    final bySec = completedAyahsBySection;
    final total = bySec.values.fold<int>(0, (a, b) => a + b);
    if (total > 0) {
      return {
        for (final s in active) s: (bySec[s] ?? 0) / total,
      };
    }
    final target = _todayTarget;
    if (target != null && !target.isRestDay) {
      final sum = active.fold<int>(0, (acc, s) => acc + target.ayahCountFor(s));
      if (sum > 0) {
        return {
          for (final s in active) s: target.ayahCountFor(s) / sum,
        };
      }
    }
    final evenShare = 1.0 / active.length;
    return {for (final s in active) s: evenShare};
  }

  List<SectionLog> logsForSection(HifzSection section) {
    return _logsBySection[section] ?? const [];
  }

  void _rebuildLogsCache() {
    final grouped = <HifzSection, List<SectionLog>>{
      for (final s in HifzSection.values) s: [],
    };
    for (final l in _allLogs) {
      grouped[l.section]!.add(l);
    }
    for (final list in grouped.values) {
      list.sort((a, b) => b.dateKey.compareTo(a.dateKey));
    }
    _logsBySection = {
      for (final e in grouped.entries) e.key: List<SectionLog>.unmodifiable(e.value),
    };
  }

  Future<void> initialize() async {
    _loading = true;
    notifyListeners();

    await notifications.initialize();
    _plan = await db.getStudyPlan();
    final savedTheme = await db.getPref('theme_mode');
    _themePreference = AppThemePreference.fromId(savedTheme);
    _skipCompleteConfirm = (await db.getPref('skip_complete_confirm')) == '1';
    await _loadAutoBackupPrefs();
    await _loadUpdatePrefs();
    _currentAppVersion = _currentAppVersionOverride ??
        await UpdateService.resolveCurrentVersion();
    unawaited(BackupService.ensureBackupFolder());
    _autoBackupFolder = await BackupService.getAutoBackupFolder();

    if (_plan == null) {
      try {
        final found = await _backupFinder();
        if (found != null) {
          _pendingRestoreBackup = BackupService.parseAndValidate(found.content);
          _pendingRestoreLocation = found.location;
        }
      } catch (_) {
        _pendingRestoreBackup = null;
        _pendingRestoreLocation = null;
      }
    }

    await refreshState();
    _scheduleWeeklyUpdateTimer();

    _loading = false;
    notifyListeners();
  }

  Future<void> _loadUpdatePrefs() async {
    final rawEnabled = await db.getPref('auto_update_enabled');
    _autoUpdateEnabled = rawEnabled == null ? true : rawEnabled == '1';
    _updateLastCheckedAt = await db.getPref('update_last_checked_at');
    _updateLastError = await db.getPref('update_last_error');
    _updateNotifiedVersion = await db.getPref('update_notified_version');
    _updateDismissedVersion = await db.getPref('update_dismissed_version');
    final availVersion = await db.getPref('update_available_version');
    final availUrl = await db.getPref('update_available_url');
    if (availVersion != null && availVersion.isNotEmpty) {
      _availableUpdate = GithubReleaseInfo(
        tagName: 'v$availVersion',
        version: availVersion,
        htmlUrl: (availUrl != null && availUrl.isNotEmpty)
            ? availUrl
            : UpdateService.releasesPageUrl,
        name: await db.getPref('update_available_name'),
      );
    } else {
      _availableUpdate = null;
    }
  }

  void _scheduleWeeklyUpdateTimer() {
    _weeklyUpdateTimer?.cancel();
    _weeklyUpdateTimer = null;
    if (!_autoUpdateEnabled || _disposed) return;
    final current = now;
    final nextCheck = UpdateService.nextMondayMidnight(current);
    final delay = nextCheck.difference(current);
    if (delay.isNegative) return;
    _weeklyUpdateTimer = Timer(delay, () {
      if (_disposed || !_autoUpdateEnabled) return;
      unawaited(checkForUpdates());
      _scheduleWeeklyUpdateTimer();
    });
  }

  Future<void> _checkWeeklyUpdateIfDue() async {
    if (!_autoUpdateEnabled || _updateChecking || _disposed) return;
    final last = _updateLastCheckedAt != null
        ? DateTime.tryParse(_updateLastCheckedAt!)
        : null;
    if (UpdateService.isWeeklyCheckDue(now: now, lastCheckedAt: last)) {
      unawaited(checkForUpdates());
    }
  }

  Future<void> setAutoUpdateEnabled(bool enabled) async {
    _autoUpdateEnabled = enabled;
    await db.setPref('auto_update_enabled', enabled ? '1' : '0');
    if (enabled) {
      _scheduleWeeklyUpdateTimer();
    } else {
      _weeklyUpdateTimer?.cancel();
      _weeklyUpdateTimer = null;
    }
    notifyListeners();
    scheduleAutoBackup();
  }

  void dismissAvailableUpdate() {
    final avail = _availableUpdate;
    if (avail == null) return;
    _updateDismissedVersion = avail.version;
    unawaited(db.setPref('update_dismissed_version', avail.version));
    notifyListeners();
  }

  Future<UpdateCheckResult> checkForUpdates({bool manual = false}) async {
    if (_updateChecking) {
      return UpdateCheckResult(
        status: _availableUpdate != null
            ? UpdateCheckStatus.updateAvailable
            : UpdateCheckStatus.upToDate,
        currentVersion: _currentAppVersion,
        release: _availableUpdate,
        checkedAt: now,
      );
    }
    _updateChecking = true;
    if (manual) {
      _updateLastError = null;
    }
    _safeNotify();

    final result = await UpdateService.checkForUpdate(
      now: now,
      currentVersion: _currentAppVersion,
      fetcher: _releaseFetcher,
    );

    try {
      final checkedIso = result.checkedAt.toIso8601String();
      _updateLastCheckedAt = checkedIso;
      await db.setPref('update_last_checked_at', checkedIso);

      if (result.status == UpdateCheckStatus.updateAvailable &&
          result.release != null) {
        final release = result.release!;
        _availableUpdate = release;
        _updateLastError = null;
        if (manual) {
          _updateDismissedVersion = null;
          await db.setPref('update_dismissed_version', '');
        }
        await db.setPref('update_available_version', release.version);
        await db.setPref('update_available_url', release.htmlUrl);
        await db.setPref('update_available_name', release.name ?? '');
        await db.setPref('update_last_error', '');

        if (_updateNotifiedVersion != release.version) {
          _updateNotifiedVersion = release.version;
          await db.setPref('update_notified_version', release.version);
          await notifications.showUpdateAvailableNotification(
            version: release.version,
            releaseUrl: release.htmlUrl,
          );
        }
      } else if (result.status == UpdateCheckStatus.upToDate) {
        _availableUpdate = null;
        _updateLastError = null;
        await db.setPref('update_available_version', '');
        await db.setPref('update_available_url', '');
        await db.setPref('update_available_name', '');
        await db.setPref('update_last_error', '');
      } else {
        _updateLastError = result.errorMessage;
        await db.setPref('update_last_error', result.errorMessage ?? '');
      }
    } catch (_) {
      // Ignore DB write errors if closed during test teardown
    } finally {
      _updateChecking = false;
      _safeNotify();
    }

    return result;
  }

  Future<void> setSkipCompleteConfirm(bool skip) async {
    _skipCompleteConfirm = skip;
    await db.setPref('skip_complete_confirm', skip ? '1' : '0');
    notifyListeners();
    scheduleAutoBackup();
  }

  void dismissPendingRestore() {
    _pendingRestoreBackup = null;
    _pendingRestoreLocation = null;
    notifyListeners();
  }

  Future<void> applyPendingRestore() async {
    final backup = _pendingRestoreBackup;
    if (backup == null) return;
    _pendingRestoreBackup = null;
    _pendingRestoreLocation = null;
    await restoreFromBackup(backup);
  }

  Future<void> _loadAutoBackupPrefs() async {
    _autoBackupLastAt = await db.getPref('auto_backup_last_at');
    _autoBackupLastLocation = await db.getPref('auto_backup_last_location');
    _autoBackupLastError = await db.getPref('auto_backup_last_error');
    _autoBackupPermissionError =
        (await db.getPref('auto_backup_permission_error')) == '1';
  }

  Future<void> setThemePreference(AppThemePreference pref) async {
    _themePreference = pref;
    await db.setPref('theme_mode', pref.id);
    notifyListeners();
    scheduleAutoBackup();
  }

  Future<NotificationPermissionStatus> getNotificationPermissionStatus() =>
      notifications.getPermissionStatus();

  Future<int> getPendingNotificationsCount() =>
      notifications.getPendingNotificationsCount();

  Future<void> requestNotificationPermissionsIfNeeded() async {
    if (_promptedPermissions) return;
    _promptedPermissions = true;
    final status = await notifications.getPermissionStatus();
    if (!status.notificationsEnabled) {
      await notifications.requestAllPermissions();
      await refreshState();
    }
  }

  Future<void> requestNotificationPermissions() async {
    await notifications.requestAllPermissions();
    await refreshState();
  }

  Future<String?> sendTestNotification() => notifications.showTestNotification();

  Map<String, Map<HifzSection, SectionLog>> _groupLogsByDate(
    List<SectionLog> logs,
  ) {
    final map = <String, Map<HifzSection, SectionLog>>{};
    for (final log in logs) {
      (map[log.dateKey] ??= {})[log.section] = log;
    }
    return map;
  }

  Map<String, List<ExtraLessonLog>> _groupExtraLessonsByDate(
    List<ExtraLessonLog> extras,
  ) {
    final map = <String, List<ExtraLessonLog>>{};
    for (final e in extras) {
      (map[e.dateKey] ??= []).add(e);
    }
    return map;
  }

  Future<void> refreshState() async {
    final p = _plan;
    if (p != null) {
      await AccountabilityEngine.evaluateMissedDays(
        db: db,
        plan: p,
        repo: repo,
        now: now,
      );
      final todayKey = AppDateUtils.toDateKey(now);
      _allLogs = await db.getAllLogs();
      _rebuildLogsCache();
      _allExtraLessons = await db.getAllExtraLessons();
      _todayExtraLessons = _allExtraLessons
          .where((e) => e.dateKey == todayKey)
          .toList(growable: false);
      _todayLogs = await db.getLogsForDate(todayKey);
      _unpaidFineAmounts = await db.getAllUnpaidFineAmounts();
      final computed = ScheduleEngine.computeTargetStateForDate(
        plan: p,
        date: now,
        repo: repo,
        logsByDate: _groupLogsByDate(_allLogs),
        extraLessonsByDate: _groupExtraLessonsByDate(_allExtraLessons),
      );
      _todayBaseSabaqStep = computed.sabaqStep;
      _todayLastManzilParaId = computed.lastManzilParaId;
      final baseTarget = computed.target;
      final sabaqCompletedToday = p.hasSection(HifzSection.sabaq) &&
          p.hasSection(HifzSection.sabqi) &&
          _todayLogs[HifzSection.sabaq]?.status == DayStatus.completed;
      _todayTarget = sabaqCompletedToday
          ? ScheduleEngine.applySabqiCarryIn(baseTarget, repo)
          : baseTarget;

      await MaghribAlertService.syncDailyNotification(
        gateway: notifications,
        plan: p,
        now: now,
        todayStatuses: todayStatusMap,
        target: _todayTarget,
        repo: repo,
      );
    }
    _allNotes = await db.getNotes();
    _notes = _hasActiveNoteFilters
        ? await db.getNotes(
            query: _activeNoteQuery,
            category: _activeNoteCategory,
            paraId: _activeNoteParaId,
            surahId: _activeNoteSurahId,
            ayahNumber: _activeNoteAyahNumber,
          )
        : _allNotes;
    if (!_loading && _autoUpdateEnabled && !kIsWeb) {
      unawaited(_checkWeeklyUpdateIfDue());
    }
    notifyListeners();
  }

  bool get _hasActiveNoteFilters =>
      _activeNoteQuery.trim().isNotEmpty ||
      _activeNoteCategory != null ||
      _activeNoteParaId != null ||
      _activeNoteSurahId != null ||
      _activeNoteAyahNumber != null;

  Future<void> completeOnboarding({
    required int targetDays,
    required int restWeekday,
    required QuranScript script,
    required MaghribMode maghribMode,
    required String cityId,
    required int manualMaghribMinutes,
    List<HifzSection> enabledSections = StudyPlan.defaultEnabledSections,
    bool penaltiesEnabled = true,
    PenaltyCurrency penaltyCurrency = PenaltyCurrency.pkr,
    double? penaltyAmount,
    int priorMemorizedParas = 0,
    List<int> selectedParaIds = StudyPlan.allParaIds,
    PlanDirection planDirection = PlanDirection.firstToLast,
  }) async {
    final start = AppDateUtils.dateOnly(now);
    final activeTotal = ScheduleEngine.countActiveDays(
      startDate: start,
      targetDays: targetDays,
      restWeekday: restWeekday,
    );
    final safeSections = enabledSections.isEmpty
        ? StudyPlan.defaultEnabledSections
        : List<HifzSection>.unmodifiable(enabledSections);
    final effectiveAmount = penaltyAmount ?? penaltyCurrency.defaultAmount;
    final normalizedParas = StudyPlan.normalizeSelectedParas(selectedParaIds);
    final newPlan = StudyPlan(
      targetDays: targetDays,
      restWeekday: restWeekday,
      startDateKey: AppDateUtils.toDateKey(start),
      activeDaysTotal: activeTotal,
      selectedScript: script,
      maghribMode: maghribMode,
      cityId: cityId,
      manualMaghribMinutes: manualMaghribMinutes,
      enabledSections: safeSections,
      penaltiesEnabled: penaltiesEnabled,
      penaltyCurrency: penaltyCurrency,
      penaltyAmount: effectiveAmount < 0 ? 0.0 : effectiveAmount,
      penaltyLastChangedAt: now.toIso8601String(),
      priorMemorizedParas:
          priorMemorizedParas.clamp(0, QuranRepository.totalParas),
      selectedParaIds: normalizedParas,
      planDirection: planDirection,
    );
    await db.saveStudyPlan(newPlan);
    _plan = newPlan;
    _pendingRestoreBackup = null;
    _pendingRestoreLocation = null;
    await notifications.requestAllPermissions();
    await refreshState();
    unawaited(runAutoBackup());
  }

  /// Updates penalty settings, enforcing the once-per-month lock.
  Future<void> updatePenaltySettings({
    required bool penaltiesEnabled,
    required PenaltyCurrency currency,
    required double amount,
  }) async {
    final current = _plan;
    if (current == null) return;
    if (!current.canChangePenaltyInMonth(now)) {
      final nextDate = current.nextPenaltyChangeDate(now);
      throw StateError(
        'Penalty settings can only be changed once per month (next unlock: ${AppDateUtils.formatShortDate(nextDate)}).',
      );
    }
    final updated = current.copyWith(
      penaltiesEnabled: penaltiesEnabled,
      penaltyCurrency: currency,
      penaltyAmount: amount < 0 ? 0.0 : amount,
      penaltyLastChangedAt: now.toIso8601String(),
    );
    await db.saveStudyPlan(updated);
    _plan = updated;
    await refreshState();
    scheduleAutoBackup();
  }

  Future<void> updatePlanSettings({
    int? targetDays,
    int? restWeekday,
    QuranScript? script,
    MaghribMode? maghribMode,
    String? cityId,
    int? manualMaghribMinutes,
  }) async {
    final current = _plan;
    if (current == null) return;
    final newTargetDays = targetDays ?? current.targetDays;
    final newRest = restWeekday ?? current.restWeekday;
    final start = AppDateUtils.fromDateKey(current.startDateKey);
    final newActive = (targetDays != null || restWeekday != null)
        ? ScheduleEngine.countActiveDays(
            startDate: start,
            targetDays: newTargetDays,
            restWeekday: newRest,
          )
        : current.activeDaysTotal;

    final updated = current.copyWith(
      targetDays: newTargetDays,
      restWeekday: newRest,
      activeDaysTotal: newActive,
      selectedScript: script,
      maghribMode: maghribMode,
      cityId: cityId,
      manualMaghribMinutes: manualMaghribMinutes,
    );
    await db.saveStudyPlan(updated);
    _plan = updated;
    await refreshState();
    scheduleAutoBackup();
  }

  Future<void> switchScript(QuranScript script) async {
    await updatePlanSettings(script: script);
  }

  /// Marks today's [section] completed. Once completed, it is locked and cannot be undone.
  Future<bool> toggleTodayCompletion(HifzSection section) async {
    final target = _todayTarget;
    final p = _plan;
    if (target == null || p == null || !target.hasAssignmentFor(section)) {
      return false;
    }

    final current = statusForToday(section);
    // Completion lock: cannot undo a completed section
    if (current == DayStatus.completed) {
      return false;
    }

    if (!isSectionUnlocked(section)) {
      return false;
    }

    final dateKey = AppDateUtils.toDateKey(now);

    await db.upsertSectionLog(
      SectionLog(
        dateKey: dateKey,
        section: section,
        status: DayStatus.completed,
        completedAt: now.toIso8601String(),
        ayahCount: target.ayahCountFor(section),
      ),
    );

    await refreshState();
    unawaited(runAutoBackup());
    return false;
  }

  /// Records completion of the next chained extra/bonus lesson after today's
  /// regular daily target is completed. Does NOT skip or mark tomorrow's
  /// regular scheduled lesson as completed.
  Future<ExtraLessonLog?> completeNextExtraLesson() async {
    final offer = nextExtraLessonOffer;
    if (offer == null) return null;
    final dateKey = AppDateUtils.toDateKey(now);
    final log = await db.insertExtraLesson(
      ExtraLessonLog(
        dateKey: dateKey,
        section: offer.section,
        stepIndex: offer.stepIndex,
        ayahCount: offer.ayahCount,
        completedAt: now.toIso8601String(),
        paraId: offer.paraId,
      ),
    );
    await refreshState();
    unawaited(runAutoBackup());
    return log;
  }

  Future<bool> markTodayCompleted(HifzSection section) async {
    final target = _todayTarget;
    if (target == null || !target.hasAssignmentFor(section)) return false;
    if (statusForToday(section) == DayStatus.completed) return true;
    if (!isSectionUnlocked(section)) return false;
    await toggleTodayCompletion(section);
    return statusForToday(section) == DayStatus.completed;
  }

  Future<int> clearFinesForSection(HifzSection section) async {
    final cleared = await AccountabilityEngine.clearFines(
      db: db,
      section: section,
      now: now,
    );
    await refreshState();
    unawaited(runAutoBackup());
    return cleared;
  }

  // --- Backup & Restore ---

  Future<String> exportBackupJson() async {
    final data = await db.exportAllData();
    return BackupService.encodeBackup(dbData: data, now: now);
  }

  /// Schedules a debounced automatic backup after a user-made mutation so
  /// rapid consecutive edits coalesce into a single write without UI lag.
  /// Guards against overwriting an existing backup before onboarding completes.
  void scheduleAutoBackup({bool immediate = false}) {
    if (_disposed || _plan == null) return;
    _autoBackupDebounceTimer?.cancel();
    _autoBackupDebounceTimer = null;
    if (immediate) {
      _autoBackupPending = false;
      unawaited(runAutoBackup());
      return;
    }
    _autoBackupPending = true;
    _autoBackupDebounceTimer = Timer(_autoBackupDebounce, () {
      _autoBackupDebounceTimer = null;
      _autoBackupPending = false;
      if (!_disposed && _plan != null) {
        unawaited(runAutoBackup());
      }
    });
  }

  /// Flushes any pending debounced automatic backup immediately (e.g., when
  /// the app moves to background/paused).
  Future<void> flushPendingAutoBackup() async {
    if (!_autoBackupPending && _autoBackupDebounceTimer == null) return;
    _autoBackupDebounceTimer?.cancel();
    _autoBackupDebounceTimer = null;
    _autoBackupPending = false;
    if (_plan != null) {
      await runAutoBackup();
    }
  }

  /// Runs a serialized background automatic backup into the `Muraja'ah` folder.
  /// Gracefully captures storage/permission errors without blocking user actions.
  Future<AutoBackupResult?> runAutoBackup({bool allowWithoutPlan = false}) async {
    if (_plan == null && !allowWithoutPlan) return null;
    if (_autoBackupRunning) {
      _autoBackupQueued = true;
      return null;
    }
    _autoBackupDebounceTimer?.cancel();
    _autoBackupDebounceTimer = null;
    _autoBackupPending = false;
    _autoBackupRunning = true;
    _safeNotify();
    AutoBackupResult? lastResult;

    try {
      do {
        _autoBackupQueued = false;
        try {
          final jsonStr = await exportBackupJson();
          final result = await _autoBackupWriter(jsonContent: jsonStr);
          lastResult = result;

          _autoBackupPermissionError = result.permissionError;
          if (result.success) {
            final ts = now.toIso8601String();
            _autoBackupLastAt = ts;
            _autoBackupLastLocation = result.location;
            _autoBackupLastError = result.errorMessage;
            await db.setPref('auto_backup_last_at', ts);
            await db.setPref(
              'auto_backup_last_location',
              result.location ?? '',
            );
            await db.setPref(
              'auto_backup_last_error',
              result.errorMessage ?? '',
            );
            await db.setPref(
              'auto_backup_permission_error',
              result.permissionError ? '1' : '0',
            );
          } else {
            _autoBackupLastError =
                result.errorMessage ?? 'Automatic backup failed.';
            await db.setPref('auto_backup_last_error', _autoBackupLastError!);
            await db.setPref(
              'auto_backup_permission_error',
              result.permissionError ? '1' : '0',
            );
          }
          if (result.permissionError) {
            _autoBackupFolder = await BackupService.getAutoBackupFolder();
          }
        } catch (e) {
          _autoBackupLastError = 'Automatic backup failed: $e';
          lastResult = AutoBackupResult(
            success: false,
            errorMessage: _autoBackupLastError,
          );
          try {
            await db.setPref('auto_backup_last_error', _autoBackupLastError!);
          } catch (_) {
            // DB may already be closed during test teardown
          }
        }
      } while (_autoBackupQueued);
    } finally {
      _autoBackupRunning = false;
      _safeNotify();
    }
    return lastResult;
  }

  Future<void> refreshAutoBackupFolder() async {
    _autoBackupFolder = await BackupService.getAutoBackupFolder();
    notifyListeners();
  }

  Future<String?> selectAutoBackupFolder() async {
    final picked = await BackupService.pickAutoBackupFolder();
    if (picked == null) return null;
    _autoBackupFolder = await BackupService.getAutoBackupFolder();
    _autoBackupPermissionError = false;
    _autoBackupLastError = null;
    notifyListeners();
    await runAutoBackup();
    return picked;
  }

  Future<void> resetAutoBackupFolder() async {
    await BackupService.clearAutoBackupFolder();
    _autoBackupFolder = await BackupService.getAutoBackupFolder();
    _autoBackupPermissionError = false;
    _autoBackupLastError = null;
    notifyListeners();
    await runAutoBackup();
  }

  Future<ParsedBackup> restoreFromBackup(ParsedBackup backup) async {
    await db.restoreAllData(
      studyPlan: backup.studyPlan,
      sectionLogs: backup.sectionLogs,
      fines: backup.fines,
      notes: backup.notes,
      appPrefs: backup.appPrefs,
      extraLessons: backup.extraLessons,
    );
    _plan = await db.getStudyPlan();
    final savedTheme = await db.getPref('theme_mode');
    _themePreference = AppThemePreference.fromId(savedTheme);
    _skipCompleteConfirm = (await db.getPref('skip_complete_confirm')) == '1';
    await _loadAutoBackupPrefs();
    await _loadUpdatePrefs();
    _scheduleWeeklyUpdateTimer();
    _activeNoteQuery = '';
    _activeNoteCategory = null;
    _activeNoteParaId = null;
    _activeNoteSurahId = null;
    _activeNoteAyahNumber = null;
    await refreshState();
    return backup;
  }

  // --- Notes CRUD ---

  Future<void> searchNotes({
    String? query,
    NoteCategory? category,
    int? paraId,
    int? surahId,
    int? ayahNumber,
  }) async {
    _activeNoteQuery = query ?? '';
    _activeNoteCategory = category;
    _activeNoteParaId = paraId;
    _activeNoteSurahId = surahId;
    _activeNoteAyahNumber = ayahNumber;
    _notes = _hasActiveNoteFilters
        ? await db.getNotes(
            query: _activeNoteQuery,
            category: _activeNoteCategory,
            paraId: _activeNoteParaId,
            surahId: _activeNoteSurahId,
            ayahNumber: _activeNoteAyahNumber,
          )
        : _allNotes;
    notifyListeners();
  }

  Future<void> saveNote({
    int? id,
    required String title,
    required String content,
    required NoteCategory category,
    int? surahId,
    int? ayahNumber,
    int? paraId,
  }) async {
    final iso = now.toIso8601String();
    if (id == null) {
      await db.insertNote(
        HifzNote(
          title: title.trim(),
          content: content.trim(),
          category: category,
          surahId: surahId,
          ayahNumber: ayahNumber,
          paraId: paraId,
          createdAt: iso,
          updatedAt: iso,
        ),
      );
    } else {
      final existing = _allNotes.firstWhere(
        (n) => n.id == id,
        orElse: () => _notes.firstWhere((n) => n.id == id),
      );
      await db.updateNote(
        HifzNote(
          id: existing.id,
          title: title.trim(),
          content: content.trim(),
          category: category,
          surahId: surahId,
          ayahNumber: ayahNumber,
          paraId: paraId,
          createdAt: existing.createdAt,
          updatedAt: iso,
        ),
      );
    }
    _allNotes = await db.getNotes();
    _notes = _hasActiveNoteFilters
        ? await db.getNotes(
            query: _activeNoteQuery,
            category: _activeNoteCategory,
            paraId: _activeNoteParaId,
            surahId: _activeNoteSurahId,
            ayahNumber: _activeNoteAyahNumber,
          )
        : _allNotes;
    notifyListeners();
    scheduleAutoBackup();
  }

  Future<void> deleteNote(int id) async {
    await db.deleteNote(id);
    _allNotes = await db.getNotes();
    _notes = _hasActiveNoteFilters
        ? await db.getNotes(
            query: _activeNoteQuery,
            category: _activeNoteCategory,
            paraId: _activeNoteParaId,
            surahId: _activeNoteSurahId,
            ayahNumber: _activeNoteAyahNumber,
          )
        : _allNotes;
    notifyListeners();
    scheduleAutoBackup();
  }
}
