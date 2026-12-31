import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/hifz_models.dart';
import '../utils/date_utils.dart';
import 'maghrib_calculator.dart';
import 'quran_repository.dart';
import 'schedule_engine.dart';

class NotificationPermissionStatus {
  final bool notificationsEnabled;
  final bool exactAlarmsPermitted;

  const NotificationPermissionStatus({
    required this.notificationsEnabled,
    required this.exactAlarmsPermitted,
  });
}

abstract class NotificationGateway {
  Future<void> initialize();
  Future<void> scheduleMaghribWarning({
    int id = LocalNotificationGateway.maghribNotificationId,
    required DateTime scheduledAt,
    required String title,
    required String body,
    String? payload,
  });
  Future<void> cancelMaghribWarning({int? id});
  Future<String?> showTestNotification();
  Future<void> showUpdateAvailableNotification({
    required String version,
    String? releaseUrl,
  });
  Future<NotificationPermissionStatus> getPermissionStatus();
  Future<void> requestAllPermissions();
  Future<int> getPendingNotificationsCount();
}

class LocalNotificationGateway implements NotificationGateway {
  static const int maghribNotificationId = 9001;
  static const int maxScheduledSlots = 14;
  static const int testNotificationId = 9099;
  static const int updateNotificationId = 9201;
  static const String channelId = 'maghrib_hifz_alert_v4';
  static const String channelName = 'Maghrib Hifz Accountability';
  static const String channelDesc =
      'Daily unique Maghrib reminders when Sabaq, Sabqi, or Manzil is incomplete';
  static const String updateChannelId = 'app_updates_v1';
  static const String updateChannelName = 'App Updates';
  static const String updateChannelDesc =
      'Notifications when a newer version of Muraja\'ah is released on GitHub';
  static const String defaultIconName = 'ic_stat_murajaah';
  static const MethodChannel _deviceChannel =
      MethodChannel('murajaah_hifz/device_info');

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _pluginReady = false;
  bool _tzConfigured = false;
  String? _resolvedIcon = defaultIconName;

  static const Map<String, String> _legacyTimezoneAliases = {
    'Asia/Calcutta': 'Asia/Kolkata',
    'Asia/Dacca': 'Asia/Dhaka',
    'Asia/Katmandu': 'Asia/Kathmandu',
    'Asia/Rangoon': 'Asia/Yangon',
    'Asia/Saigon': 'Asia/Ho_Chi_Minh',
    'Asia/Ujung_Pandang': 'Asia/Makassar',
    'Asia/Thimbu': 'Asia/Thimphu',
    'Asia/Chongqing': 'Asia/Shanghai',
    'Asia/Harbin': 'Asia/Shanghai',
    'Asia/Kashgar': 'Asia/Urumqi',
    'Europe/Kiev': 'Europe/Kyiv',
    'America/Buenos_Aires': 'America/Argentina/Buenos_Aires',
    'GMT': 'Etc/GMT',
    'UTC': 'Etc/UTC',
  };

  @override
  Future<void> initialize() async {
    if (_initialized && _pluginReady) return;
    if (!_tzConfigured) {
      tz_data.initializeTimeZones();
      await _configureLocalTimezone();
      _tzConfigured = true;
    }

    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    bool pluginReady = false;
    String? activeIcon;
    for (final iconRes in const [
      defaultIconName,
      'ic_launcher',
    ]) {
      try {
        final initSettings = InitializationSettings(
          android: AndroidInitializationSettings(iconRes),
          iOS: darwinInit,
        );
        await _plugin.initialize(initSettings);
        pluginReady = true;
        activeIcon = iconRes;
        break;
      } catch (e) {
        debugPrint('LocalNotificationGateway init failed for icon "$iconRes": $e');
      }
    }

    if (pluginReady) {
      _resolvedIcon = activeIcon;
      try {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        if (androidImpl != null) {
          await androidImpl.createNotificationChannel(
            const AndroidNotificationChannel(
              channelId,
              channelName,
              description: channelDesc,
              importance: Importance.max,
              playSound: true,
              enableVibration: true,
              showBadge: true,
            ),
          );
          await androidImpl.createNotificationChannel(
            const AndroidNotificationChannel(
              updateChannelId,
              updateChannelName,
              description: updateChannelDesc,
              importance: Importance.defaultImportance,
              playSound: true,
              showBadge: true,
            ),
          );
        }
      } catch (e) {
        debugPrint('LocalNotificationGateway channel creation failed: $e');
      }
    }

    _pluginReady = pluginReady;
    _initialized = pluginReady;
  }

  Future<void> _configureLocalTimezone() async {
    try {
      final rawId =
          await _deviceChannel.invokeMethod<String>('getLocalTimezone');
      if (rawId != null && rawId.isNotEmpty) {
        final ianaId = _legacyTimezoneAliases[rawId] ?? rawId;
        final loc = tz.timeZoneDatabase.locations[ianaId] ??
            tz.timeZoneDatabase.locations[rawId];
        if (loc != null) {
          tz.setLocalLocation(loc);
          return;
        }
      }
    } catch (_) {
      // Fallback for unit tests / desktop runners
    }

    final offset = DateTime.now().timeZoneOffset;
    if (offset.inMinutes % 60 == 0) {
      final hours = offset.inHours;
      final etcName = hours == 0
          ? 'Etc/UTC'
          : hours > 0
              ? 'Etc/GMT-$hours'
              : 'Etc/GMT+${-hours}';
      final etcLoc = tz.timeZoneDatabase.locations[etcName];
      if (etcLoc != null) {
        tz.setLocalLocation(etcLoc);
        return;
      }
    }

    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == offset.inMilliseconds) {
        tz.setLocalLocation(loc);
        return;
      }
    }
    tz.setLocalLocation(tz.UTC);
  }

  NotificationDetails _detailsForMessage({
    required String title,
    required String body,
  }) {
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      icon: _resolvedIcon,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      ticker: title,
      category: AndroidNotificationCategory.reminder,
      visibility: NotificationVisibility.public,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
        summaryText: 'Muraja\'ah Hifz Accountability',
      ),
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );
    return NotificationDetails(android: androidDetails, iOS: darwinDetails);
  }

  @override
  Future<void> scheduleMaghribWarning({
    int id = maghribNotificationId,
    required DateTime scheduledAt,
    required String title,
    required String body,
    String? payload,
  }) async {
    await initialize();
    if (!_pluginReady) return;
    final tzTime = tz.TZDateTime(
      tz.local,
      scheduledAt.year,
      scheduledAt.month,
      scheduledAt.day,
      scheduledAt.hour,
      scheduledAt.minute,
      scheduledAt.second,
    );
    final tzNow = tz.TZDateTime.now(tz.local);
    if (!tzTime.isAfter(tzNow)) return;
    final details = _detailsForMessage(title: title, body: body);

    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final canExact =
          await androidImpl?.canScheduleExactNotifications() ?? false;

      if (canExact) {
        try {
          await _plugin.zonedSchedule(
            id,
            title,
            body,
            tzTime,
            details,
            payload: payload,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
          return;
        } catch (e) {
          debugPrint('Exact alarm rejected, falling back to inexact: $e');
        }
      }

      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tzTime,
        details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      debugPrint('Failed to schedule Maghrib notification #$id: $e');
    }
  }

  @override
  Future<void> cancelMaghribWarning({int? id}) async {
    await initialize();
    try {
      if (id != null) {
        await _plugin.cancel(id);
      } else {
        for (int i = 0; i < maxScheduledSlots; i++) {
          await _plugin.cancel(maghribNotificationId + i);
        }
      }
    } catch (_) {}
  }

  @override
  Future<String?> showTestNotification() async {
    await initialize();
    if (!_pluginReady) {
      return 'Notification service failed to initialize on this device.';
    }
    final status = await getPermissionStatus();
    if (!status.notificationsEnabled) {
      return 'Notifications are disabled. Tap Grant Permissions first.';
    }
    const title = 'MAGHRIB TEST — OS NOTIFICATIONS ACTIVE';
    const body =
        'System alerts are working. Distinct daily Maghrib reminders will push to your notification tray.';
    try {
      await _plugin.show(
        testNotificationId,
        title,
        body,
        _detailsForMessage(title: title, body: body),
      );
      return null;
    } catch (e) {
      debugPrint('showTestNotification failed: $e');
      return 'Could not post notification: $e';
    }
  }

  @override
  Future<void> showUpdateAvailableNotification({
    required String version,
    String? releaseUrl,
  }) async {
    await initialize();
    if (!_pluginReady) return;
    final status = await getPermissionStatus();
    if (!status.notificationsEnabled) return;

    final title = 'Muraja\'ah v$version Available';
    const body =
        'A newer release is available on GitHub. Open Settings to view and update.';
    final androidDetails = AndroidNotificationDetails(
      updateChannelId,
      updateChannelName,
      channelDescription: updateChannelDesc,
      icon: _resolvedIcon,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      playSound: true,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
        summaryText: 'Muraja\'ah Updates',
      ),
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    try {
      await _plugin.show(
        updateNotificationId,
        title,
        body,
        NotificationDetails(android: androidDetails, iOS: darwinDetails),
        payload: releaseUrl,
      );
    } catch (e) {
      debugPrint('showUpdateAvailableNotification failed: $e');
    }
  }

  @override
  Future<NotificationPermissionStatus> getPermissionStatus() async {
    await initialize();
    if (!_pluginReady) {
      return const NotificationPermissionStatus(
        notificationsEnabled: false,
        exactAlarmsPermitted: false,
      );
    }
    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final enabled = await androidImpl.areNotificationsEnabled() ?? false;
        final exact = await androidImpl.canScheduleExactNotifications() ?? false;
        return NotificationPermissionStatus(
          notificationsEnabled: enabled,
          exactAlarmsPermitted: exact,
        );
      }
      final iosImpl = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iosImpl != null) {
        final iosPerms = await iosImpl.checkPermissions();
        final enabled = iosPerms?.isEnabled ?? false;
        return NotificationPermissionStatus(
          notificationsEnabled: enabled,
          exactAlarmsPermitted: enabled,
        );
      }
    } catch (e) {
      debugPrint('getPermissionStatus failed: $e');
    }
    return const NotificationPermissionStatus(
      notificationsEnabled: true,
      exactAlarmsPermitted: true,
    );
  }

  @override
  Future<void> requestAllPermissions() async {
    await initialize();
    if (!_pluginReady) return;
    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final enabled = await androidImpl.areNotificationsEnabled() ?? false;
        if (!enabled) {
          await androidImpl.requestNotificationsPermission();
        }
        final exact = await androidImpl.canScheduleExactNotifications() ?? false;
        if (!exact) {
          await androidImpl.requestExactAlarmsPermission();
        }
      }
      final iosImpl = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      await iosImpl?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('requestAllPermissions failed: $e');
    }
  }

  @override
  Future<int> getPendingNotificationsCount() async {
    await initialize();
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return pending
          .where((p) =>
              p.id >= maghribNotificationId &&
              p.id < maghribNotificationId + maxScheduledSlots)
          .length;
    } catch (_) {
      return 0;
    }
  }
}

class MaghribAlertService {
  static const String alertTitle = 'MAGHRIB HAS ENTERED — OPEN THE QURAN NOW';

  static const List<String> _titleVariants = [
    'MAGHRIB HAS ENTERED — OPEN THE QURAN NOW',
    'SUNSET CHECK: YOUR HIFZ IS WAITING',
    'DAYLIGHT IS GONE — FINISH YOUR REVISION',
    'MAGHRIB ACCOUNTABILITY ALERT',
    'DON\'T SLEEP ON YOUR MURAJA\'AH TONIGHT',
    'GUARD YOUR HIFZ BEFORE THE NIGHT ENDS',
    'TIME IS UP — COMPLETE YOUR QURAN TARGET',
    'SUNSET REMINDER: PROTECT YOUR MEMORIZATION',
    'MAGHRIB CHECKPOINT — RECITE NOW',
    'FINAL CALL BEFORE ISHA: OPEN THE MUSHAF',
    'DO NOT BREAK YOUR DAILY STREAK TONIGHT',
    'YOUR HAFIZ PORTION IS STILL UNFINISHED',
    'MAGHRIB WARNING: AVOID TONIGHT\'S PENALTY',
    'END THE DAY WITH QURAN — NOT EXCUSES',
  ];

  static int _dayRotationIndex(DateTime date) {
    final anchor = DateTime.utc(2026, 1, 1);
    final d = DateTime.utc(date.year, date.month, date.day);
    final diff = d.difference(anchor).inDays;
    return diff < 0 ? (-diff) : diff;
  }

  static String alertTitleForDate(DateTime date) {
    final idx = _dayRotationIndex(date) % _titleVariants.length;
    return _titleVariants[idx];
  }

  static String buildHardHittingMessage(
    List<HifzSection> incompleteSections, {
    DateTime? date,
    StudyPlan? plan,
  }) {
    final names = incompleteSections.map((s) => s.title).join(', ');
    final penaltiesOn = plan?.penaltiesEnabled ?? true;
    final perSection = plan?.penaltyAmount ?? 30.0;
    final currency = plan?.penaltyCurrency ?? PenaltyCurrency.pkr;
    final potentialFine = currency.formatAmount(incompleteSections.length * perSection);

    if (!penaltiesOn || perSection <= 0) {
      final penaltyFreeTemplates = <String>[
        'Daylight is gone and you STILL have not finished: $names. '
            'Stay faithful to your covenant with the Quran — open the Mushaf and recite right now!',
        'The sun has set while $names sit untouched. '
            'Every missed day weakens retention. Open your target and revise now.',
        'Maghrib is here and $names remain incomplete. '
            'Consistency builds a Hafiz — pick up your Mushaf and finish before Isha.',
        'Another sunset without completing $names. '
            'Skipped revision turns into forgotten pages. Drop the distractions and finish your portion.',
        'Warning: $names are still pending at Maghrib. '
            'Leave them undone and your progress pauses. Start reciting now.',
        'Your Quran is waiting. Incomplete at Maghrib: $names. '
            'Give a few focused minutes tonight to keep your memorization strong.',
        'Time check at Maghrib: $names need your voice tonight. '
            'Recite your scheduled portion now and keep your record clean.',
      ];
      final idx = date == null
          ? 0
          : (_dayRotationIndex(date) % penaltyFreeTemplates.length);
      return penaltyFreeTemplates[idx];
    }

    final templates = <String>[
      'Daylight is gone and you STILL have not finished: $names. '
          'Do not let laziness steal your Hifz and cost you $potentialFine tonight. '
          'Put down everything and recite right now!',
      'The sun has set while $names sit untouched. '
          'Every missed day weakens retention and locks in a $potentialFine fine. '
          'Open the Mushaf right now — no excuses.',
      'Maghrib is here and $names remain incomplete. '
          'Will you protect the verses in your chest or hand over $potentialFine to neglect? '
          'Recite immediately.',
      'Another sunset without completing $names. '
          'Skipped revision turns into forgotten pages — and $potentialFine tonight. '
          'Drop the distractions and finish your portion.',
      'Warning: $names are still pending at Maghrib. '
          'Leave them undone and you stall your progress plus take a $potentialFine penalty. '
          'Start reciting now.',
      'Your Quran is waiting. Incomplete at Maghrib: $names. '
          'Comfort fades, but losing Hifz stings far worse than $potentialFine. '
          'Open your target and clear it tonight.',
      'No delay tonight — $names are unfinished. '
          'Consistency builds a Hafiz; skipping costs retention and $potentialFine. '
          'Finish before Isha.',
      'Maghrib check failed for $names. '
          'Stop scrolling, pick up your Mushaf, and save both your memorization and $potentialFine right now.',
      'The day is closing and $names are still pending. '
          'Do not carry yesterday\'s regret and a $potentialFine fine into tomorrow. '
          'Recite with focus now.',
      'Protect what Allah placed in your heart: $names remain incomplete at Maghrib. '
          'Finish tonight or accept the $potentialFine penalty and pause your momentum.',
      'Sunset has arrived and $names are still open. '
          'You made a covenant with the Quran — honor it right now instead of paying $potentialFine.',
      'Time check at Maghrib: $names need your voice tonight. '
          'Twenty minutes of focus now saves hours of re-memorizing later and avoids $potentialFine.',
      'Do not let tonight end in a miss for $names. '
          'Stand firm in your Muraja\'ah right now before midnight locks in $potentialFine.',
      'Your daily accountability bell is ringing for $names. '
          'Recite your scheduled portion right now and keep your record clean without $potentialFine.',
    ];

    final idx = date == null ? 0 : (_dayRotationIndex(date) % templates.length);
    return templates[idx];
  }

  /// Determines if an in-app urgent Maghrib alert should be displayed right now.
  static bool shouldShowUrgentBanner({
    required StudyPlan plan,
    required DateTime now,
    required Map<HifzSection, DayStatus> todayStatuses,
    DailyTarget? target,
  }) {
    if (now.weekday == plan.restWeekday) return false;
    final activeSections = target == null
        ? plan.enabledSections
        : plan.enabledSections
            .where(target.hasAssignmentFor)
            .toList(growable: false);
    if (activeSections.isEmpty) return false;
    final allDone = activeSections.every(
      (s) => todayStatuses[s] == DayStatus.completed,
    );
    if (allDone) return false;
    final maghribToday = MaghribCalculator.maghribTimeForPlan(plan, now);
    return !now.isBefore(maghribToday);
  }

  /// Schedules up to 14 unique, non-repeating one-shot daily OS notifications
  /// across upcoming active days so distinct alerts push at Maghrib even when
  /// the app remains closed.
  static Future<void> syncDailyNotification({
    required NotificationGateway gateway,
    required StudyPlan plan,
    required DateTime now,
    required Map<HifzSection, DayStatus> todayStatuses,
    DailyTarget? target,
    QuranRepository? repo,
  }) async {
    final activeToday = target == null
        ? plan.enabledSections
        : plan.enabledSections
            .where(target.hasAssignmentFor)
            .toList(growable: false);
    final incompleteToday = activeToday
        .where((s) => todayStatuses[s] != DayStatus.completed)
        .toList(growable: false);

    List<HifzSection> sectionsForFutureDay(DateTime day) {
      if (repo != null && target != null) {
        final projected = ScheduleEngine.computeTargetForDate(
          plan: plan,
          date: day,
          repo: repo,
        );
        final list = plan.enabledSections
            .where(projected.hasAssignmentFor)
            .toList(growable: false);
        if (list.isNotEmpty) return list;
      }
      return plan.enabledSections;
    }

    // Schedule upcoming active days (slots 1..13) as distinct one-shot notifications
    final todayDate = DateTime(now.year, now.month, now.day);
    int scheduledFutureSlots = 0;
    for (int lookahead = 1;
        lookahead <= 28 &&
            scheduledFutureSlots <
                LocalNotificationGateway.maxScheduledSlots - 1;
        lookahead++) {
      final candidate = todayDate.add(Duration(days: lookahead));
      if (candidate.weekday == plan.restWeekday) continue;
      scheduledFutureSlots++;
      final slotId =
          LocalNotificationGateway.maghribNotificationId + scheduledFutureSlots;
      final maghribAt = MaghribCalculator.maghribTimeForPlan(plan, candidate);
      await gateway.scheduleMaghribWarning(
        id: slotId,
        scheduledAt: maghribAt,
        title: alertTitleForDate(candidate),
        body: buildHardHittingMessage(
          sectionsForFutureDay(candidate),
          date: candidate,
          plan: plan,
        ),
        payload: 'maghrib_${AppDateUtils.toDateKey(candidate)}',
      );
    }

    // Today's slot (9001): cancel if rest day, completed, or Maghrib already passed
    final maghribToday = MaghribCalculator.maghribTimeForPlan(plan, now);
    if (now.weekday == plan.restWeekday ||
        incompleteToday.isEmpty ||
        !maghribToday.isAfter(now)) {
      await gateway.cancelMaghribWarning(
        id: LocalNotificationGateway.maghribNotificationId,
      );
      return;
    }

    await gateway.scheduleMaghribWarning(
      id: LocalNotificationGateway.maghribNotificationId,
      scheduledAt: maghribToday,
      title: alertTitleForDate(now),
      body: buildHardHittingMessage(
        incompleteToday,
        date: now,
        plan: plan,
      ),
      payload: 'maghrib_${AppDateUtils.toDateKey(now)}',
    );
  }
}
