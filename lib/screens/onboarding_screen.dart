import 'package:flutter/material.dart';
import '../models/hifz_models.dart';
import '../models/quran_models.dart';
import '../services/app_state.dart';
import '../services/maghrib_calculator.dart';
import '../services/schedule_engine.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/script_switcher.dart';

enum _TrackPreset {
  all('Sabaq + Sabqi + Manzil', 'New lesson, current Para, and prior Paras', [
    HifzSection.sabaq,
    HifzSection.sabqi,
    HifzSection.manzil,
  ]),
  sabaqSabqi('Sabaq + Sabqi', 'New lesson with current Para review', [
    HifzSection.sabaq,
    HifzSection.sabqi,
  ]),
  sabaqManzil('Sabaq + Manzil', 'New lesson with prior Paras rotation', [
    HifzSection.sabaq,
    HifzSection.manzil,
  ]),
  sabaqOnly('Sabaq only', 'Focused daily re-memorization', [
    HifzSection.sabaq,
  ]),
  manzilOnly('Manzil only', 'Daily rotation through selected Paras', [
    HifzSection.manzil,
  ]);

  final String title;
  final String subtitle;
  final List<HifzSection> sections;

  const _TrackPreset(this.title, this.subtitle, this.sections);
}

enum _WizardStep { paraSelection, tracks, order, schedule, scriptMaghrib, penalty }

class OnboardingScreen extends StatefulWidget {
  final AppState state;

  const OnboardingScreen({super.key, required this.state});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const List<int> _presetMonths = [3, 5, 7, 9, 11, 13, 15, 18];

  _WizardStep _currentStep = _WizardStep.paraSelection;
  bool _movingForward = true;
  bool _checkedRestorePrompt = false;

  // Step 1: Para selection & start direction
  final Set<int> _selectedParas = Set<int>.from(StudyPlan.allParaIds);
  PlanDirection _direction = PlanDirection.firstToLast;

  // Step 2: Tracks
  _TrackPreset _selectedPreset = _TrackPreset.all;

  // Step 3: Order
  List<HifzSection> _orderedSections = List<HifzSection>.from(
    _TrackPreset.all.sections,
  );

  // Step 4: Duration & Rest Day
  bool _isCustomDuration = false;
  int _selectedPresetMonth = 3;
  bool _customUseMonths = true;
  int _customDurationValue = 3;
  final TextEditingController _durationController =
      TextEditingController(text: '3');
  int _restWeekday = DateTime.sunday;

  // Step 5: Script & Maghrib
  QuranScript _script = QuranScript.indopak16;
  MaghribMode _maghribMode = MaghribMode.autoCity;
  String _cityId = 'karachi';
  int _manualMaghribMinutes = 18 * 60 + 15;

  // Step 6: Penalty & Summary
  bool _penaltiesEnabled = true;
  PenaltyCurrency _currency = PenaltyCurrency.pkr;
  final TextEditingController _amountController =
      TextEditingController(text: '30');

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowRestorePrompt());
  }

  Future<void> _maybeShowRestorePrompt() async {
    if (_checkedRestorePrompt || !mounted) return;
    _checkedRestorePrompt = true;
    final backup = widget.state.pendingRestoreBackup;
    if (backup == null) return;
    final loc = widget.state.pendingRestoreLocation ?? "Muraja'ah";

    final shouldRestore = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Previous Backup?'),
        content: Text(
          'Kya aap apna previous backup restore karke wahin se apna learning progress continue karna chahte hain?\n\n'
          'Location: $loc\n'
          '${backup.summaryText}'
          '${backup.exportedAt.isNotEmpty ? '\nSaved: ${backup.exportedAt.split('T').first}' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Start Fresh'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (shouldRestore == true) {
      try {
        await widget.state.applyPendingRestore();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text('Could not restore backup: $e')),
          );
      }
    } else {
      widget.state.dismissPendingRestore();
    }
  }

  List<_WizardStep> get _activeSteps => [
        _WizardStep.paraSelection,
        _WizardStep.tracks,
        if (_orderedSections.length > 1) _WizardStep.order,
        _WizardStep.schedule,
        _WizardStep.scriptMaghrib,
        _WizardStep.penalty,
      ];

  int get _stepIndex {
    final steps = _activeSteps;
    final idx = steps.indexOf(_currentStep);
    return idx < 0 ? 0 : idx;
  }

  bool get _isLastStep => _stepIndex == _activeSteps.length - 1;

  List<int> get _sortedSelectedParas {
    final list = _selectedParas.toList()..sort();
    return list;
  }

  List<int> get _orderedSelectedParas => _direction == PlanDirection.lastToFirst
      ? _sortedSelectedParas.reversed.toList(growable: false)
      : _sortedSelectedParas;

  int get _selectedTotalAyahs => _selectedParas.isEmpty
      ? 0
      : ScheduleEngine.totalAyahsForParas(
          _sortedSelectedParas,
          widget.state.repo,
        );

  int get _targetDays {
    if (!_isCustomDuration) {
      return _selectedPresetMonth * 30;
    }
    final v = _customDurationValue.clamp(1, _customUseMonths ? 60 : 1825);
    return _customUseMonths ? v * 30 : v;
  }

  int get _activeDays => ScheduleEngine.countActiveDays(
        startDate: widget.state.now,
        targetDays: _targetDays,
        restWeekday: _restWeekday,
      );

  int get _dailyAyahTarget {
    if (_selectedTotalAyahs <= 0) return 0;
    return ScheduleEngine.estimatedAyahsPerDay(
      _activeDays,
      remainingAyahs: _selectedTotalAyahs,
    );
  }

  double get _parsedPenaltyAmount {
    final parsed = double.tryParse(_amountController.text.trim());
    if (parsed == null || parsed < 0) return _currency.defaultAmount;
    return parsed;
  }

  @override
  void dispose() {
    _durationController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _togglePara(int paraId) {
    setState(() {
      if (_selectedParas.contains(paraId)) {
        _selectedParas.remove(paraId);
      } else {
        _selectedParas.add(paraId);
      }
    });
  }

  void _selectPreset(_TrackPreset preset) {
    setState(() {
      _selectedPreset = preset;
      _orderedSections = List<HifzSection>.from(preset.sections);
    });
  }

  void _moveSection(int from, int to) {
    if (to < 0 || to >= _orderedSections.length) return;
    setState(() {
      final item = _orderedSections.removeAt(from);
      _orderedSections.insert(to, item);
    });
  }

  void _selectCurrency(PenaltyCurrency currency) {
    setState(() {
      _currency = currency;
      _amountController.text = currency == PenaltyCurrency.pkr
          ? currency.defaultAmount.round().toString()
          : currency.defaultAmount.toString();
    });
  }

  void _goNext() {
    if (_currentStep == _WizardStep.paraSelection && _selectedParas.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('Select at least one Para to continue.'),
          ),
        );
      return;
    }
    final steps = _activeSteps;
    final nextIdx = _stepIndex + 1;
    if (nextIdx >= steps.length) {
      _submit();
      return;
    }
    setState(() {
      _movingForward = true;
      _currentStep = steps[nextIdx];
    });
  }

  void _goBack() {
    final steps = _activeSteps;
    final prevIdx = _stepIndex - 1;
    if (prevIdx < 0) return;
    setState(() {
      _movingForward = false;
      _currentStep = steps[prevIdx];
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    final selected = _sortedSelectedParas;
    await widget.state.completeOnboarding(
      targetDays: _targetDays,
      restWeekday: _restWeekday,
      script: _script,
      maghribMode: _maghribMode,
      cityId: _cityId,
      manualMaghribMinutes: _manualMaghribMinutes,
      enabledSections: _orderedSections,
      penaltiesEnabled: _penaltiesEnabled,
      penaltyCurrency: _currency,
      penaltyAmount: _penaltiesEnabled ? _parsedPenaltyAmount : 0.0,
      selectedParaIds: selected,
      planDirection: _direction,
    );
    if (mounted) {
      setState(() => _saving = false);
    }
  }

  Future<void> _pickManualTime() async {
    final initial = TimeOfDay(
      hour: _manualMaghribMinutes ~/ 60,
      minute: _manualMaghribMinutes % 60,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() {
        _manualMaghribMinutes = picked.hour * 60 + picked.minute;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final steps = _activeSteps;
    final currentIdx = _stepIndex;
    final progress = (currentIdx + 1) / steps.length;

    return PopScope(
      canPop: currentIdx == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && currentIdx > 0) {
          _goBack();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'MURAJA\'AH',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.8,
                            color: c.emerald,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          'Step ${currentIdx + 1} of ${steps.length}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: c.inkMuted,
                          ),
                        ),
                        const SizedBox(width: 4),
                        PopupMenuButton<AppThemePreference>(
                          tooltip: 'Theme',
                          icon: Icon(
                            widget.state.themePreference ==
                                    AppThemePreference.dark
                                ? Icons.dark_mode_rounded
                                : widget.state.themePreference ==
                                        AppThemePreference.light
                                    ? Icons.light_mode_rounded
                                    : Icons.brightness_auto_rounded,
                            color: c.inkMuted,
                            size: 20,
                          ),
                          onSelected: widget.state.setThemePreference,
                          itemBuilder: (_) => AppThemePreference.values
                              .map(
                                (pref) => PopupMenuItem(
                                  value: pref,
                                  child: Text(pref.label),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: progress),
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          builder: (_, value, __) => LinearProgressIndicator(
                            value: value,
                            minHeight: 4,
                            backgroundColor: c.surfaceMuted,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(c.emerald),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) {
                    final offsetBegin = _movingForward
                        ? const Offset(0.04, 0)
                        : const Offset(-0.04, 0);
                    return FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: offsetBegin,
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    );
                  },
                  child: KeyedSubtree(
                    key: ValueKey(_currentStep),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      child: _buildStepBody(c),
                    ),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  color: c.surface,
                  border: Border(top: BorderSide(color: c.border)),
                ),
                child: Row(
                  children: [
                    if (currentIdx > 0) ...[
                      OutlinedButton(
                        onPressed: _saving ? null : _goBack,
                        child: const Text('Back'),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saving ? null : _goNext,
                        child: Text(
                          _saving
                              ? 'Creating Plan...'
                              : _isLastStep
                                  ? 'Start Plan'
                                  : 'Continue',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepBody(AppColors c) {
    switch (_currentStep) {
      case _WizardStep.paraSelection:
        return _buildParaSelectionStep(c);
      case _WizardStep.tracks:
        return _buildTracksStep(c);
      case _WizardStep.order:
        return _buildOrderStep(c);
      case _WizardStep.schedule:
        return _buildScheduleStep(c);
      case _WizardStep.scriptMaghrib:
        return _buildScriptMaghribStep(c);
      case _WizardStep.penalty:
        return _buildPenaltyStep(c);
    }
  }

  Widget _stepHeader(String title, String subtitle, AppColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w800,
            color: c.ink,
            height: 1.15,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 13,
            color: c.inkMuted,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  String _parasSummaryLabel() {
    final ordered = _orderedSelectedParas;
    if (ordered.isEmpty) return 'None selected';
    if (ordered.length == 30) {
      return _direction == PlanDirection.firstToLast
          ? 'All 30 Paras · 1 to 30'
          : 'All 30 Paras · 30 to 1';
    }
    return '${ordered.length} Paras · starts at Para ${ordered.first}';
  }

  Widget _buildParaSelectionStep(AppColors c) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unselectedBg = isDark ? c.surfaceMuted : Colors.white;
    final allSelected = _selectedParas.length == 30;
    final ordered = _orderedSelectedParas;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stepHeader(
          'Select Paras',
          'Pick the Paras to include in your re-memorization plan.',
          c,
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                '${_selectedParas.length} of 30 selected · $_selectedTotalAyahs ayahs',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c.emerald,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  if (allSelected) {
                    _selectedParas.clear();
                  } else {
                    _selectedParas.addAll(StudyPlan.allParaIds);
                  }
                });
              },
              child: Text(allSelected ? 'Clear All' : 'Select All'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 30,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.35,
              ),
              itemBuilder: (context, index) {
                final paraId = index + 1;
                final selected = _selectedParas.contains(paraId);
                return Material(
                  color: selected ? c.emeraldButton : unselectedBg,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _togglePara(paraId),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? c.emeraldButton : c.border,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$paraId',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : c.ink,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Start Direction',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: PlanDirection.values.map((dir) {
            final selected = _direction == dir;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: dir == PlanDirection.lastToFirst ? 0 : 8,
                ),
                child: ChoiceChip(
                  label: Center(
                    child: Text(
                      dir == PlanDirection.firstToLast
                          ? 'First Para'
                          : 'Last Para',
                      style: TextStyle(
                        color: selected ? Colors.white : c.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  selected: selected,
                  selectedColor: c.emeraldButton,
                  backgroundColor: unselectedBg,
                  surfaceTintColor: Colors.transparent,
                  onSelected: (_) => setState(() => _direction = dir),
                ),
              ),
            );
          }).toList(),
        ),
        if (ordered.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.emeraldLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Starts at Para ${ordered.first} and ends at Para ${ordered.last}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.emerald,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTracksStep(AppColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stepHeader(
          'Choose Revision Tracks',
          'Pick the daily sections you want to follow.',
          c,
        ),
        ..._TrackPreset.values.map((preset) {
          final selected = _selectedPreset == preset;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected ? c.emeraldLight : c.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? c.emerald : c.border,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _selectPreset(preset),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              preset.title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: selected ? c.emerald : c.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              preset.subtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: c.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selected ? c.emerald : c.inkMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildOrderStep(AppColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stepHeader(
          'Daily Track Order',
          'Each track unlocks after the previous one is completed.',
          c,
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: c.emeraldLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            _orderedSections.map((s) => s.title).join('  →  '),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: c.emerald,
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...List.generate(_orderedSections.length, (i) {
          final section = _orderedSections[i];
          return Padding(
            key: ValueKey(section),
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c.emeraldButton,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            section.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: c.ink,
                            ),
                          ),
                          Text(
                            section.subtitle,
                            style: TextStyle(fontSize: 12, color: c.inkMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Move up',
                      icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      onPressed: i == 0 ? null : () => _moveSection(i, i - 1),
                    ),
                    IconButton(
                      tooltip: 'Move down',
                      icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                      onPressed: i == _orderedSections.length - 1
                          ? null
                          : () => _moveSection(i, i + 1),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildScheduleStep(AppColors c) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unselectedChipBg = isDark ? c.surfaceMuted : Colors.white;
    final hasSabaq = _orderedSections.contains(HifzSection.sabaq);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stepHeader(
          'Duration & Rest Day',
          hasSabaq
              ? 'Your $_selectedTotalAyahs selected ayahs split evenly across active days.'
              : 'Manzil rotates through your ${_selectedParas.length} selected Paras, one per active day.',
          c,
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Plan Duration',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ..._presetMonths.map((months) {
                      final selected =
                          !_isCustomDuration && _selectedPresetMonth == months;
                      return ChoiceChip(
                        label: Text(
                          '$months mo',
                          style: TextStyle(
                            color: selected ? Colors.white : c.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        selected: selected,
                        selectedColor: c.emeraldButton,
                        backgroundColor: unselectedChipBg,
                        surfaceTintColor: Colors.transparent,
                        onSelected: (_) {
                          setState(() {
                            _isCustomDuration = false;
                            _selectedPresetMonth = months;
                          });
                        },
                      );
                    }),
                    ChoiceChip(
                      label: Text(
                        'Custom',
                        style: TextStyle(
                          color: _isCustomDuration ? Colors.white : c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      selected: _isCustomDuration,
                      selectedColor: c.emeraldButton,
                      backgroundColor: unselectedChipBg,
                      surfaceTintColor: Colors.transparent,
                      onSelected: (_) {
                        setState(() {
                          _isCustomDuration = true;
                        });
                      },
                    ),
                  ],
                ),
                if (_isCustomDuration) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Months',
                              style: TextStyle(
                                color: _customUseMonths ? Colors.white : c.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          selected: _customUseMonths,
                          selectedColor: c.emeraldButton,
                          backgroundColor: unselectedChipBg,
                          surfaceTintColor: Colors.transparent,
                          onSelected: (v) {
                            if (!v) return;
                            setState(() {
                              _customUseMonths = true;
                              _customDurationValue = 6;
                              _durationController.text = '6';
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Days',
                              style: TextStyle(
                                color: !_customUseMonths ? Colors.white : c.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          selected: !_customUseMonths,
                          selectedColor: c.emeraldButton,
                          backgroundColor: unselectedChipBg,
                          surfaceTintColor: Colors.transparent,
                          onSelected: (v) {
                            if (!v) return;
                            setState(() {
                              _customUseMonths = false;
                              _customDurationValue = 90;
                              _durationController.text = '90';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _durationController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: _customUseMonths ? 'Months' : 'Days',
                    ),
                    onChanged: (val) {
                      final parsed = int.tryParse(val.trim());
                      if (parsed != null && parsed > 0) {
                        setState(() => _customDurationValue = parsed);
                      }
                    },
                  ),
                ],
                if (hasSabaq) ...[
                  const SizedBox(height: 12),
                  Text(
                    '$_activeDays active days · ~$_dailyAyahTarget ayahs per day',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: c.emerald,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  Text(
                    '$_activeDays active days',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: c.emerald,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Weekly Rest Day',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Choose one day off per week.',
          style: TextStyle(fontSize: 12, color: c.inkMuted),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(7, (idx) {
                final weekday = idx + 1;
                final selected = _restWeekday == weekday;
                return ChoiceChip(
                  label: Text(AppDateUtils.weekdayShort(weekday)),
                  selected: selected,
                  selectedColor: c.emeraldButton,
                  backgroundColor: unselectedChipBg,
                  surfaceTintColor: Colors.transparent,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : c.ink,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => setState(() => _restWeekday = weekday),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScriptMaghribStep(AppColors c) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unselectedChipBg = isDark ? c.surfaceMuted : Colors.white;
    final previewMaghrib = MaghribCalculator.maghribTimeForPlan(
      StudyPlan(
        targetDays: _targetDays,
        restWeekday: _restWeekday,
        startDateKey: AppDateUtils.toDateKey(widget.state.now),
        activeDaysTotal: _activeDays,
        maghribMode: _maghribMode,
        cityId: _cityId,
        manualMaghribMinutes: _manualMaghribMinutes,
      ),
      widget.state.now,
    );
    final maghribMins = previewMaghrib.hour * 60 + previewMaghrib.minute;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stepHeader(
          'Script & Reminder',
          'Choose your Mushaf script and daily Maghrib check time.',
          c,
        ),
        Text(
          'Quran Script',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 8),
        ScriptSwitcher(
          selected: _script,
          onChanged: (s) => setState(() => _script = s),
        ),
        const SizedBox(height: 20),
        Text(
          'Maghrib Time',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 8),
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
                              color: _maghribMode == MaghribMode.autoCity
                                  ? Colors.white
                                  : c.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        selected: _maghribMode == MaghribMode.autoCity,
                        selectedColor: c.emeraldButton,
                        backgroundColor: unselectedChipBg,
                        surfaceTintColor: Colors.transparent,
                        onSelected: (_) => setState(
                          () => _maghribMode = MaghribMode.autoCity,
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
                              color: _maghribMode == MaghribMode.manual
                                  ? Colors.white
                                  : c.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        selected: _maghribMode == MaghribMode.manual,
                        selectedColor: c.emeraldButton,
                        backgroundColor: unselectedChipBg,
                        surfaceTintColor: Colors.transparent,
                        onSelected: (_) => setState(
                          () => _maghribMode = MaghribMode.manual,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_maghribMode == MaghribMode.autoCity)
                  DropdownButtonFormField<String>(
                    initialValue: _cityId,
                    decoration: const InputDecoration(
                      labelText: 'City',
                    ),
                    items: MaghribCalculator.presets
                        .map(
                          (city) => DropdownMenuItem(
                            value: city.id,
                            child: Text(city.name),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _cityId = val);
                    },
                  )
                else
                  OutlinedButton.icon(
                    onPressed: _pickManualTime,
                    icon: const Icon(Icons.access_time),
                    label: Text(
                      AppDateUtils.formatTimeOfDayMinutes(_manualMaghribMinutes),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Today: ${AppDateUtils.formatTimeOfDayMinutes(maghribMins)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.emerald,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPenaltyStep(AppColors c) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unselectedChipBg = isDark ? c.surfaceMuted : Colors.white;
    final formattedPenalty = _currency.formatAmount(_parsedPenaltyAmount);
    final hasSabaq = _orderedSections.contains(HifzSection.sabaq);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stepHeader(
          'Accountability',
          'Set a charity penalty for missed days or choose penalty-free mode.',
          c,
        ),
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                label: Center(
                  child: Text(
                    'Enable Penalty',
                    style: TextStyle(
                      color: _penaltiesEnabled ? Colors.white : c.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                selected: _penaltiesEnabled,
                selectedColor: c.emeraldButton,
                backgroundColor: unselectedChipBg,
                surfaceTintColor: Colors.transparent,
                onSelected: (_) => setState(() => _penaltiesEnabled = true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ChoiceChip(
                label: Center(
                  child: Text(
                    'Penalty-Free',
                    style: TextStyle(
                      color: !_penaltiesEnabled ? Colors.white : c.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                selected: !_penaltiesEnabled,
                selectedColor: c.emeraldButton,
                backgroundColor: unselectedChipBg,
                surfaceTintColor: Colors.transparent,
                onSelected: (_) => setState(() => _penaltiesEnabled = false),
              ),
            ),
          ],
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 200),
          crossFadeState: _penaltiesEnabled
              ? CrossFadeState.showFirst
              : CrossFadeState.showSecond,
          firstChild: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Currency',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: PenaltyCurrency.values.map((curr) {
                        final selected = _currency == curr;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: curr == PenaltyCurrency.eur ? 0 : 8,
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
                              backgroundColor: unselectedChipBg,
                              surfaceTintColor: Colors.transparent,
                              onSelected: (_) => _selectCurrency(curr),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _amountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Amount per missed section',
                        helperText:
                            'Default: ${_currency.formatAmount(_currency.defaultAmount)}',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Can be changed once per month. Fines clear on the 1st Friday.',
                      style: TextStyle(fontSize: 11, color: c.inkMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          secondChild: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'No fines will be charged. Daily reminders and tracking stay active.',
                  style: TextStyle(fontSize: 12, color: c.inkMuted, height: 1.4),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.emeraldLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.emerald.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Plan Summary',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: c.emerald,
                ),
              ),
              const SizedBox(height: 8),
              _summaryRow('Paras', _parasSummaryLabel(), c),
              _summaryRow(
                'Direction',
                _direction == PlanDirection.firstToLast
                    ? 'First Para to Last'
                    : 'Last Para to First',
                c,
              ),
              _summaryRow(
                'Tracks',
                _orderedSections.map((s) => s.title).join(' → '),
                c,
              ),
              _summaryRow(
                'Duration',
                '$_targetDays days · $_activeDays active · off ${AppDateUtils.weekdayName(_restWeekday)}',
                c,
              ),
              if (hasSabaq)
                _summaryRow(
                  'Daily Target',
                  '~$_dailyAyahTarget ayahs per day',
                  c,
                ),
              _summaryRow('Script', _script.label, c),
              _summaryRow(
                'Penalty',
                _penaltiesEnabled
                    ? '$formattedPenalty per missed section'
                    : 'Penalty-free',
                c,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value, AppColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.inkMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
