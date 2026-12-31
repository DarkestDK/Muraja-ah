import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/hifz_models.dart';
import '../services/app_state.dart';
import '../services/backup_service.dart';
import '../services/maghrib_calculator.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/script_switcher.dart';

class SettingsScreen extends StatefulWidget {
  final AppState state;

  const SettingsScreen({super.key, required this.state});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  NotificationPermissionStatus? _permStatus;
  bool _backupBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPermissions();
    widget.state.refreshAutoBackupFolder();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadPermissions();
      widget.state.refreshAutoBackupFolder();
    }
  }

  Future<void> _loadPermissions() async {
    final status = await widget.state.getNotificationPermissionStatus();
    if (mounted) {
      setState(() {
        _permStatus = status;
      });
    }
  }

  Future<void> _pickManualTime(StudyPlan plan) async {
    final initial = TimeOfDay(
      hour: plan.manualMaghribMinutes ~/ 60,
      minute: plan.manualMaghribMinutes % 60,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      await widget.state.updatePlanSettings(
        manualMaghribMinutes: picked.hour * 60 + picked.minute,
      );
    }
  }

  Future<void> _grantPermissions() async {
    await widget.state.requestNotificationPermissions();
    await _loadPermissions();
  }

  Future<void> _openPenaltyEditor() async {
    final plan = widget.state.plan!;
    final c = AppColors.of(context);
    bool enabled = plan.penaltiesEnabled;
    PenaltyCurrency currency = plan.penaltyCurrency;
    final amountCtrl = TextEditingController(
      text: currency == PenaltyCurrency.pkr &&
              (plan.penaltyAmount - plan.penaltyAmount.roundToDouble()).abs() <
                  0.001
          ? plan.penaltyAmount.round().toString()
          : plan.penaltyAmount.toString(),
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final unselectedBg = isDark ? c.surfaceMuted : Colors.white;
          return AlertDialog(
            title: const Text('Penalty Settings'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Enabled',
                              style: TextStyle(
                                color: enabled ? Colors.white : c.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          selected: enabled,
                          selectedColor: c.emeraldButton,
                          backgroundColor: unselectedBg,
                          surfaceTintColor: Colors.transparent,
                          onSelected: (_) =>
                              setDialogState(() => enabled = true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Penalty-Free',
                              style: TextStyle(
                                color: !enabled ? Colors.white : c.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          selected: !enabled,
                          selectedColor: c.emeraldButton,
                          backgroundColor: unselectedBg,
                          surfaceTintColor: Colors.transparent,
                          onSelected: (_) =>
                              setDialogState(() => enabled = false),
                        ),
                      ),
                    ],
                  ),
                  if (enabled) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: PenaltyCurrency.values.map((curr) {
                        final selected = currency == curr;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: curr == PenaltyCurrency.eur ? 0 : 6,
                            ),
                            child: ChoiceChip(
                              label: Center(
                                child: Text(
                                  curr.code,
                                  style: TextStyle(
                                    color: selected ? Colors.white : c.ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              selected: selected,
                              selectedColor: c.emeraldButton,
                              backgroundColor: unselectedBg,
                              surfaceTintColor: Colors.transparent,
                              onSelected: (_) {
                                setDialogState(() {
                                  currency = curr;
                                  amountCtrl.text = curr == PenaltyCurrency.pkr
                                      ? curr.defaultAmount.round().toString()
                                      : curr.defaultAmount.toString();
                                });
                              },
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Amount · ${currency.code}',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    'Changes lock until next month.',
                    style: TextStyle(fontSize: 11, color: c.inkMuted),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    final rawText = amountCtrl.text.trim();
    amountCtrl.dispose();
    if (saved != true || !mounted) return;
    final parsed = double.tryParse(rawText);
    final amt = enabled
        ? ((parsed != null && parsed >= 0) ? parsed : currency.defaultAmount)
        : 0.0;
    try {
      await widget.state.updatePenaltySettings(
        penaltiesEnabled: enabled,
        currency: currency,
        amount: amt,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('Penalty settings saved.'),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _exportBackup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final jsonStr = await widget.state.exportBackupJson();
      final fileName = BackupService.defaultFileName(widget.state.now);
      final result = await BackupService.exportToFile(
        fileName: fileName,
        jsonContent: jsonStr,
      );
      if (!mounted || result.cancelled) return;
      if (result.savedViaSystem) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 3),
              content: Text('Backup saved: ${result.location ?? fileName}'),
            ),
          );
      } else {
        await Clipboard.setData(ClipboardData(text: jsonStr));
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 3),
              content: Text('Backup saved to ${result.location}.'),
            ),
          );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('Export failed: $e')));
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _importBackup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      String? rawJson;
      try {
        rawJson = await BackupService.pickBackupFile();
      } on MissingPluginException {
        if (!mounted) return;
        rawJson = await _promptPasteBackupJson();
      }
      if (rawJson == null || !mounted) return;

      final parsed = BackupService.parseAndValidate(rawJson);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore Backup?'),
          content: Text(
            'This replaces your current data with:\n\n'
            '${parsed.summaryText}'
            '${parsed.exportedAt.isNotEmpty ? '\n\nSaved: ${parsed.exportedAt.split('T').first}' : ''}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      await widget.state.restoreFromBackup(parsed);
      await _loadPermissions();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text('Backup restored: ${parsed.summaryText}'),
          ),
        );
    } on BackupFormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('Import failed: $e')));
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<String?> _promptPasteBackupJson() async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste Backup JSON'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Paste backup JSON...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return (result == null || result.trim().isEmpty) ? null : result;
  }

  Future<void> _chooseAutoBackupFolder() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final picked = await widget.state.selectAutoBackupFolder();
      if (!mounted || picked == null) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text('Backup folder set to $picked.'),
          ),
        );
    } on MissingPluginException {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Folder picker unavailable.'),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('Could not set folder: $e')));
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _resetAutoBackupFolder() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      await widget.state.resetAutoBackupFolder();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text("Backup folder reset to Documents/Muraja'ah."),
          ),
        );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _openGithubProfile() async {
    final launched = await AppState.openExternalUrl(AppState.developerGithubUrl);
    if (!launched && mounted) {
      await Clipboard.setData(
        const ClipboardData(text: AppState.developerGithubUrl),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('GitHub link copied to clipboard.'),
          ),
        );
    }
  }

  Future<void> _checkForUpdatesNow() async {
    final result = await widget.state.checkForUpdates(manual: true);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    switch (result.status) {
      case UpdateCheckStatus.updateAvailable:
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            content: Text('New version v${result.release!.version} available!'),
            action: SnackBarAction(
              label: 'View',
              onPressed: () => _openReleaseUrl(result.release!.htmlUrl),
            ),
          ),
        );
      case UpdateCheckStatus.upToDate:
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text('You are up to date (v${result.currentVersion}).'),
          ),
        );
      case UpdateCheckStatus.error:
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(result.errorMessage ?? 'Could not check for updates.'),
          ),
        );
    }
  }

  Future<void> _openReleaseUrl(String url) async {
    final launched = await AppState.openExternalUrl(url);
    if (!launched && mounted) {
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('Release link copied to clipboard.'),
          ),
        );
    }
  }

  String _formatBackupTimestamp(String? iso) {
    if (iso == null || iso.isEmpty) return 'Not yet saved';
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final datePart = AppDateUtils.formatShortDate(parsed);
    final timePart =
        AppDateUtils.formatTimeOfDayMinutes(parsed.hour * 60 + parsed.minute);
    return '$datePart, $timePart';
  }

  String _selectedParasLabel(StudyPlan plan) {
    final ordered = plan.orderedParaIds;
    if (ordered.length == 30) {
      return plan.planDirection == PlanDirection.firstToLast
          ? 'All 30 Paras · 1 to 30'
          : 'All 30 Paras · 30 to 1';
    }
    return '${ordered.length} Paras · ${plan.planDirection.label}';
  }

  Widget _sectionLabel(String text, AppColors c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: c.emerald,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final plan = widget.state.plan!;
        final maghribToday = widget.state.todayMaghribTime!;
        final maghribMins = maghribToday.hour * 60 + maghribToday.minute;
        final perm = _permStatus;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final unselectedChipBg = isDark ? c.surfaceMuted : Colors.white;
        final needsPermissions = perm == null || !perm.notificationsEnabled;

        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              // 1. Quran & Display
              _sectionLabel('Quran & Display', c),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Default Quran Script',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ScriptSwitcher(
                        selected: plan.selectedScript,
                        onChanged: widget.state.switchScript,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Theme',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: AppThemePreference.values.map((pref) {
                          final selected = widget.state.themePreference == pref;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: pref == AppThemePreference.dark ? 0 : 8,
                              ),
                              child: ChoiceChip(
                                label: Center(
                                  child: Text(
                                    pref.label,
                                    style: TextStyle(
                                      color: selected ? Colors.white : c.ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                selected: selected,
                                selectedColor: c.emeraldButton,
                                backgroundColor: unselectedChipBg,
                                surfaceTintColor: Colors.transparent,
                                onSelected: (_) =>
                                    widget.state.setThemePreference(pref),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 2. Schedule & Plan
              _sectionLabel('Schedule & Plan', c),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.enabledSections.map((s) => s.title).join(' → '),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _selectedParasLabel(plan),
                        style: TextStyle(fontSize: 13, color: c.inkMuted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Started ${plan.startDateKey} · ${plan.targetDays} days · ${plan.activeDaysTotal} active',
                        style: TextStyle(fontSize: 12, color: c.inkMuted),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: plan.restWeekday,
                        decoration:
                            const InputDecoration(labelText: 'Weekly Rest Day'),
                        items: List.generate(
                          7,
                          (i) => DropdownMenuItem(
                            value: i + 1,
                            child: Text(AppDateUtils.weekdayName(i + 1)),
                          ),
                        ),
                        onChanged: (v) async {
                          if (v != null) {
                            await widget.state.updatePlanSettings(restWeekday: v);
                            await _loadPermissions();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 3. Reminders
              _sectionLabel('Reminders', c),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: Center(
                                child: Text(
                                  'City Sunset',
                                  style: TextStyle(
                                    color:
                                        plan.maghribMode == MaghribMode.autoCity
                                            ? Colors.white
                                            : c.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              selected:
                                  plan.maghribMode == MaghribMode.autoCity,
                              selectedColor: c.emeraldButton,
                              backgroundColor: unselectedChipBg,
                              surfaceTintColor: Colors.transparent,
                              onSelected: (_) =>
                                  widget.state.updatePlanSettings(
                                maghribMode: MaghribMode.autoCity,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ChoiceChip(
                              label: Center(
                                child: Text(
                                  'Manual Time',
                                  style: TextStyle(
                                    color:
                                        plan.maghribMode == MaghribMode.manual
                                            ? Colors.white
                                            : c.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              selected: plan.maghribMode == MaghribMode.manual,
                              selectedColor: c.emeraldButton,
                              backgroundColor: unselectedChipBg,
                              surfaceTintColor: Colors.transparent,
                              onSelected: (_) =>
                                  widget.state.updatePlanSettings(
                                maghribMode: MaghribMode.manual,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (plan.maghribMode == MaghribMode.autoCity)
                        DropdownButtonFormField<String>(
                          initialValue: plan.cityId,
                          decoration: const InputDecoration(labelText: 'City'),
                          items: MaghribCalculator.presets
                              .map(
                                (city) => DropdownMenuItem(
                                  value: city.id,
                                  child: Text(city.name),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              widget.state.updatePlanSettings(cityId: v);
                            }
                          },
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: () => _pickManualTime(plan),
                          icon: const Icon(Icons.access_time),
                          label: Text(
                            AppDateUtils.formatTimeOfDayMinutes(
                              plan.manualMaghribMinutes,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Text(
                        'Maghrib reminder today: ${AppDateUtils.formatTimeOfDayMinutes(maghribMins)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.emerald,
                        ),
                      ),
                      if (needsPermissions) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _grantPermissions,
                            icon: const Icon(
                              Icons.notifications_active_outlined,
                              size: 17,
                            ),
                            label: const Text('Allow Notifications'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 4. Accountability
              _sectionLabel('Accountability', c),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.penaltiesEnabled
                            ? '${plan.formatPenalty(plan.penaltyAmount)} per missed section'
                            : 'Penalty-free mode',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.state.canChangePenaltyThisMonth
                            ? 'Changes are allowed once per month.'
                            : 'Unlocks ${AppDateUtils.formatShortDate(widget.state.nextPenaltyChangeDate)}.',
                        style: TextStyle(fontSize: 12, color: c.inkMuted),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: widget.state.canChangePenaltyThisMonth
                              ? _openPenaltyEditor
                              : null,
                          icon: Icon(
                            widget.state.canChangePenaltyThisMonth
                                ? Icons.tune_rounded
                                : Icons.lock_outline,
                            size: 17,
                          ),
                          label: Text(
                            widget.state.canChangePenaltyThisMonth
                                ? 'Edit Penalty'
                                : 'Locked This Month',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 5. Backup & Restore
              _sectionLabel('Backup & Restore', c),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            widget.state.autoBackupPermissionError ||
                                    (widget.state.autoBackupLastError != null &&
                                        widget.state.autoBackupLastError!
                                            .isNotEmpty)
                                ? Icons.warning_amber_rounded
                                : Icons.cloud_done_outlined,
                            size: 18,
                            color: widget.state.autoBackupPermissionError ||
                                    (widget.state.autoBackupLastError != null &&
                                        widget.state.autoBackupLastError!
                                            .isNotEmpty)
                                ? c.amber
                                : c.emerald,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.state.autoBackupRunning
                                  ? 'Saving backup...'
                                  : 'Auto Backup',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: c.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.state.autoBackupFolder.displayName ??
                            "Documents/${BackupService.autoBackupFolderName}",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.emerald,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Last saved: ${_formatBackupTimestamp(widget.state.autoBackupLastAt)}',
                        style: TextStyle(fontSize: 11, color: c.inkMuted),
                      ),
                      if (widget.state.autoBackupLastError != null &&
                          widget.state.autoBackupLastError!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          widget.state.autoBackupLastError!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: widget.state.autoBackupPermissionError
                                ? c.amber
                                : c.crimson,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed:
                                  _backupBusy ? null : _chooseAutoBackupFolder,
                              icon: const Icon(
                                Icons.folder_open_outlined,
                                size: 17,
                              ),
                              label: Text(
                                widget.state.autoBackupFolder.hasCustomFolder
                                    ? 'Change Folder'
                                    : 'Choose Folder',
                              ),
                            ),
                          ),
                          if (widget.state.autoBackupFolder.hasCustomFolder) ...[
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed:
                                  _backupBusy ? null : _resetAutoBackupFolder,
                              child: const Text('Reset'),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _backupBusy ? null : _exportBackup,
                              icon: const Icon(
                                Icons.upload_file_outlined,
                                size: 18,
                              ),
                              label: const Text('Export'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _backupBusy ? null : _importBackup,
                              icon: const Icon(
                                Icons.download_outlined,
                                size: 18,
                              ),
                              label: const Text('Import'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 6. App Updates
              _sectionLabel('App Updates', c),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Automatic Update',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                          ),
                        ),
                        subtitle: Text(
                          widget.state.autoUpdateEnabled
                              ? 'Checks GitHub Releases every Monday at 12:00 AM'
                              : 'Weekly automatic update checks disabled',
                          style: TextStyle(fontSize: 12, color: c.inkMuted),
                        ),
                        value: widget.state.autoUpdateEnabled,
                        activeThumbColor: c.emeraldButton,
                        onChanged: widget.state.setAutoUpdateEnabled,
                      ),
                      const Divider(height: 16),
                      Text(
                        'Current version: v${widget.state.currentAppVersion}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Last checked: ${_formatBackupTimestamp(widget.state.updateLastCheckedAt)}',
                        style: TextStyle(fontSize: 11, color: c.inkMuted),
                      ),
                      if (widget.state.autoUpdateEnabled) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Next check: ${AppDateUtils.formatShortDate(widget.state.nextUpdateCheckAt)}, 12:00 AM',
                          style: TextStyle(fontSize: 11, color: c.inkMuted),
                        ),
                      ],
                      if (widget.state.availableUpdate != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: c.emeraldLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.system_update_rounded,
                                size: 18,
                                color: c.emerald,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Update available: v${widget.state.availableUpdate!.version}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: c.emerald,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (widget.state.updateLastError != null &&
                          widget.state.updateLastError!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          widget.state.updateLastError!,
                          style: TextStyle(fontSize: 11, color: c.crimson),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: widget.state.updateChecking
                                  ? null
                                  : _checkForUpdatesNow,
                              icon: widget.state.updateChecking
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.refresh_rounded, size: 17),
                              label: Text(
                                widget.state.updateChecking
                                    ? 'Checking...'
                                    : 'Check Now',
                              ),
                            ),
                          ),
                          if (widget.state.availableUpdate != null) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => _openReleaseUrl(
                                  widget.state.availableUpdate!.htmlUrl,
                                ),
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 16,
                                ),
                                label: const Text('Update'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 7. About Me
              _sectionLabel('About Me', c),
              Card(
                child: ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.emeraldLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.code_rounded, color: c.emerald),
                  ),
                  title: Text(
                    'DarkestDK',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  subtitle: Text(
                    AppState.developerGithubUrl,
                    style: TextStyle(fontSize: 12, color: c.inkMuted),
                  ),
                  trailing: Icon(Icons.open_in_new_rounded, color: c.inkMuted),
                  onTap: _openGithubProfile,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
