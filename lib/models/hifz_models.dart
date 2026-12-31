import 'quran_models.dart';

enum HifzSection {
  sabaq('sabaq', 'Sabaq', 'New Memorization'),
  sabqi('sabqi', 'Sabqi', 'Current Para Review'),
  manzil('manzil', 'Manzil', 'Prior Paras Review');

  final String id;
  final String title;
  final String subtitle;

  const HifzSection(this.id, this.title, this.subtitle);

  static HifzSection fromId(String id) {
    return HifzSection.values.firstWhere(
      (s) => s.id == id,
      orElse: () => HifzSection.sabaq,
    );
  }
}

enum DayStatus {
  pending('pending', 'Pending'),
  completed('completed', 'Completed'),
  missed('missed', 'Missed'),
  restDay('rest_day', 'Rest Day');

  final String id;
  final String label;

  const DayStatus(this.id, this.label);

  static DayStatus fromId(String? id) {
    return DayStatus.values.firstWhere(
      (s) => s.id == id,
      orElse: () => DayStatus.pending,
    );
  }
}

enum AppThemePreference {
  system('system', 'System'),
  light('light', 'Light'),
  dark('dark', 'Dark');

  final String id;
  final String label;

  const AppThemePreference(this.id, this.label);

  static AppThemePreference fromId(String? id) {
    return AppThemePreference.values.firstWhere(
      (m) => m.id == id,
      orElse: () => AppThemePreference.system,
    );
  }
}

enum MaghribMode {
  autoCity('auto_city'),
  manual('manual');

  final String id;
  const MaghribMode(this.id);

  static MaghribMode fromId(String? id) {
    return MaghribMode.values.firstWhere(
      (m) => m.id == id,
      orElse: () => MaghribMode.autoCity,
    );
  }
}

enum PenaltyCurrency {
  pkr('PKR', 'PKR', 30.0, 0),
  usd('USD', r'$', 0.1, 2),
  eur('EUR', '€', 0.1, 2);

  final String code;
  final String symbol;
  final double defaultAmount;
  final int decimalPlaces;

  const PenaltyCurrency(
    this.code,
    this.symbol,
    this.defaultAmount,
    this.decimalPlaces,
  );

  static PenaltyCurrency fromCode(String? code) {
    final upper = code?.toUpperCase();
    return PenaltyCurrency.values.firstWhere(
      (c) => c.code == upper,
      orElse: () => PenaltyCurrency.pkr,
    );
  }

  String formatAmount(double amount) {
    if (this == PenaltyCurrency.pkr && (amount - amount.roundToDouble()).abs() < 0.001) {
      return '${amount.round()} PKR';
    }
    final fixed = amount.toStringAsFixed(decimalPlaces);
    final trimmed = fixed.contains('.')
        ? fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
        : fixed;
    if (this == PenaltyCurrency.pkr) return '$trimmed PKR';
    return '$symbol$trimmed $code';
  }

  String formatCompact(double amount) {
    if (this == PenaltyCurrency.pkr && (amount - amount.roundToDouble()).abs() < 0.001) {
      return '${amount.round()} PKR';
    }
    final fixed = amount.toStringAsFixed(decimalPlaces);
    final trimmed = fixed.contains('.')
        ? fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
        : fixed;
    if (this == PenaltyCurrency.pkr) return '$trimmed PKR';
    return '$symbol$trimmed';
  }
}

enum PlanDirection {
  firstToLast('first_to_last', 'First Para to Last'),
  lastToFirst('last_to_first', 'Last Para to First');

  final String id;
  final String label;

  const PlanDirection(this.id, this.label);

  static PlanDirection fromId(String? id) {
    return PlanDirection.values.firstWhere(
      (d) => d.id == id,
      orElse: () => PlanDirection.firstToLast,
    );
  }
}

class StudyPlan {
  static const List<HifzSection> defaultEnabledSections = [
    HifzSection.sabaq,
    HifzSection.sabqi,
    HifzSection.manzil,
  ];

  static const List<int> allParaIds = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
    21, 22, 23, 24, 25, 26, 27, 28, 29, 30,
  ];

  final int id;
  final int targetDays;
  final int restWeekday; // DateTime.monday (1) .. DateTime.sunday (7)
  final String startDateKey; // YYYY-MM-DD
  final int activeDaysTotal;
  final QuranScript selectedScript;
  final MaghribMode maghribMode;
  final String cityId;
  final int manualMaghribMinutes; // Minutes from midnight, e.g., 18*60+15
  final List<HifzSection> enabledSections; // Ordered list of active tracks
  final bool penaltiesEnabled;
  final PenaltyCurrency penaltyCurrency;
  final double penaltyAmount;
  final String? penaltyLastChangedAt; // ISO timestamp for once-per-month lock
  final int priorMemorizedParas; // Legacy field kept for backward compatibility
  final List<int> selectedParaIds; // Sorted 1..30 Paras included in the plan
  final PlanDirection planDirection; // Start from first or last selected Para

  const StudyPlan({
    this.id = 1,
    required this.targetDays,
    required this.restWeekday,
    required this.startDateKey,
    required this.activeDaysTotal,
    this.selectedScript = QuranScript.indopak16,
    this.maghribMode = MaghribMode.autoCity,
    this.cityId = 'karachi',
    this.manualMaghribMinutes = 18 * 60 + 15,
    this.enabledSections = defaultEnabledSections,
    this.penaltiesEnabled = true,
    this.penaltyCurrency = PenaltyCurrency.pkr,
    this.penaltyAmount = 30.0,
    this.penaltyLastChangedAt,
    this.priorMemorizedParas = 0,
    this.selectedParaIds = allParaIds,
    this.planDirection = PlanDirection.firstToLast,
  });

  List<int> get orderedParaIds {
    final safe = normalizeSelectedParas(selectedParaIds);
    return planDirection == PlanDirection.lastToFirst
        ? safe.reversed.toList(growable: false)
        : safe;
  }

  static List<int> normalizeSelectedParas(Iterable<int> raw) {
    final set = <int>{};
    for (final p in raw) {
      if (p >= 1 && p <= 30) set.add(p);
    }
    if (set.isEmpty) return allParaIds;
    final list = set.toList()..sort();
    return List<int>.unmodifiable(list);
  }

  static List<int> parseSelectedParas(String? raw, {int legacyPriorParas = 0}) {
    if (raw != null && raw.trim().isNotEmpty) {
      final parsed = <int>[];
      for (final part in raw.split(',')) {
        final v = int.tryParse(part.trim());
        if (v != null && v >= 1 && v <= 30) parsed.add(v);
      }
      if (parsed.isNotEmpty) return normalizeSelectedParas(parsed);
    }
    if (legacyPriorParas > 0 && legacyPriorParas < 30) {
      return List<int>.unmodifiable(
        List<int>.generate(30 - legacyPriorParas, (i) => legacyPriorParas + 1 + i),
      );
    }
    return allParaIds;
  }

  bool hasSection(HifzSection section) => enabledSections.contains(section);

  double get effectivePenaltyAmount => penaltiesEnabled ? penaltyAmount : 0.0;

  String formatPenalty(double amount) => penaltyCurrency.formatAmount(amount);

  String formatPenaltyCompact(double amount) =>
      penaltyCurrency.formatCompact(amount);

  bool canChangePenaltyInMonth(DateTime now) {
    final last = penaltyLastChangedAt;
    if (last == null || last.isEmpty) return true;
    final parsed = DateTime.tryParse(last);
    if (parsed == null) return true;
    return parsed.year != now.year || parsed.month != now.month;
  }

  DateTime nextPenaltyChangeDate(DateTime now) {
    return DateTime(now.year, now.month + 1, 1);
  }

  StudyPlan copyWith({
    int? targetDays,
    int? restWeekday,
    String? startDateKey,
    int? activeDaysTotal,
    QuranScript? selectedScript,
    MaghribMode? maghribMode,
    String? cityId,
    int? manualMaghribMinutes,
    List<HifzSection>? enabledSections,
    bool? penaltiesEnabled,
    PenaltyCurrency? penaltyCurrency,
    double? penaltyAmount,
    String? penaltyLastChangedAt,
    bool clearPenaltyLastChangedAt = false,
    int? priorMemorizedParas,
    List<int>? selectedParaIds,
    PlanDirection? planDirection,
  }) {
    return StudyPlan(
      id: id,
      targetDays: targetDays ?? this.targetDays,
      restWeekday: restWeekday ?? this.restWeekday,
      startDateKey: startDateKey ?? this.startDateKey,
      activeDaysTotal: activeDaysTotal ?? this.activeDaysTotal,
      selectedScript: selectedScript ?? this.selectedScript,
      maghribMode: maghribMode ?? this.maghribMode,
      cityId: cityId ?? this.cityId,
      manualMaghribMinutes: manualMaghribMinutes ?? this.manualMaghribMinutes,
      enabledSections: enabledSections != null
          ? List<HifzSection>.unmodifiable(enabledSections)
          : this.enabledSections,
      penaltiesEnabled: penaltiesEnabled ?? this.penaltiesEnabled,
      penaltyCurrency: penaltyCurrency ?? this.penaltyCurrency,
      penaltyAmount: penaltyAmount ?? this.penaltyAmount,
      penaltyLastChangedAt: clearPenaltyLastChangedAt
          ? null
          : (penaltyLastChangedAt ?? this.penaltyLastChangedAt),
      priorMemorizedParas:
          (priorMemorizedParas ?? this.priorMemorizedParas).clamp(0, 30),
      selectedParaIds: selectedParaIds != null
          ? normalizeSelectedParas(selectedParaIds)
          : this.selectedParaIds,
      planDirection: planDirection ?? this.planDirection,
    );
  }

  static List<HifzSection> parseEnabledSections(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return defaultEnabledSections;
    }
    final result = <HifzSection>[];
    for (final part in raw.split(',')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      for (final s in HifzSection.values) {
        if (s.id == trimmed && !result.contains(s)) {
          result.add(s);
          break;
        }
      }
    }
    return result.isEmpty ? defaultEnabledSections : List.unmodifiable(result);
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'target_days': targetDays,
        'rest_weekday': restWeekday,
        'start_date_key': startDateKey,
        'active_days_total': activeDaysTotal,
        'selected_script': selectedScript.id,
        'maghrib_mode': maghribMode.id,
        'city_id': cityId,
        'manual_maghrib_minutes': manualMaghribMinutes,
        'enabled_sections': enabledSections.map((s) => s.id).join(','),
        'penalties_enabled': penaltiesEnabled ? 1 : 0,
        'penalty_currency': penaltyCurrency.code,
        'penalty_amount': penaltyAmount,
        'penalty_last_changed_at': penaltyLastChangedAt,
        'prior_memorized_paras': priorMemorizedParas.clamp(0, 30),
        'selected_paras': normalizeSelectedParas(selectedParaIds).join(','),
        'plan_direction': planDirection.id,
      };

  factory StudyPlan.fromMap(Map<String, Object?> map) {
    final rawEnabled = map['penalties_enabled'];
    final penaltiesEnabled =
        rawEnabled == null ? true : (rawEnabled == true || rawEnabled == 1);
    final currency = PenaltyCurrency.fromCode(map['penalty_currency'] as String?);
    final rawAmount = map['penalty_amount'];
    final amount = rawAmount is num
        ? rawAmount.toDouble().clamp(0.0, 1000000.0)
        : currency.defaultAmount;
    final rawPrior = map['prior_memorized_paras'];
    final priorParas = rawPrior is num ? rawPrior.toInt().clamp(0, 30) : 0;
    final selectedParas = parseSelectedParas(
      map['selected_paras'] as String?,
      legacyPriorParas: priorParas,
    );
    return StudyPlan(
      id: (map['id'] as num?)?.toInt() ?? 1,
      targetDays: (map['target_days'] as num).toInt(),
      restWeekday: (map['rest_weekday'] as num).toInt(),
      startDateKey: map['start_date_key'] as String,
      activeDaysTotal: (map['active_days_total'] as num).toInt(),
      selectedScript: QuranScript.fromId(map['selected_script'] as String?),
      maghribMode: MaghribMode.fromId(map['maghrib_mode'] as String?),
      cityId: (map['city_id'] as String?) ?? 'karachi',
      manualMaghribMinutes:
          (map['manual_maghrib_minutes'] as num?)?.toInt() ?? (18 * 60 + 15),
      enabledSections:
          parseEnabledSections(map['enabled_sections'] as String?),
      penaltiesEnabled: penaltiesEnabled,
      penaltyCurrency: currency,
      penaltyAmount: amount,
      penaltyLastChangedAt: map['penalty_last_changed_at'] as String?,
      priorMemorizedParas: priorParas,
      selectedParaIds: selectedParas,
      planDirection: PlanDirection.fromId(map['plan_direction'] as String?),
    );
  }
}

class AyahRange {
  final int startAyah; // 0-based inclusive
  final int endAyah; // 0-based inclusive

  const AyahRange(this.startAyah, this.endAyah);

  int get ayahCount => endAyah >= startAyah ? (endAyah - startAyah + 1) : 0;
}

class DailyTarget {
  final String dateKey;
  final bool isRestDay;
  final int activeDayIndex; // 0-based active study step index, -1 on rest day
  final AyahRange sabaqRange;
  final List<AyahRange> sabaqRanges;
  final int sabqiParaId; // 1..30
  final AyahRange sabqiRange;
  final List<int> completedParaIds; // All Paras completed prior to today's Sabaq
  final List<int> manzilParaIds; // Today's Manzil Para(s) rotated from completedParaIds
  final List<AyahRange> manzilRanges;
  final Set<HifzSection> resumedSections;

  const DailyTarget({
    required this.dateKey,
    required this.isRestDay,
    required this.activeDayIndex,
    required this.sabaqRange,
    List<AyahRange>? sabaqRanges,
    required this.sabqiParaId,
    required this.sabqiRange,
    this.completedParaIds = const [],
    required this.manzilParaIds,
    required this.manzilRanges,
    this.resumedSections = const {},
  }) : sabaqRanges = sabaqRanges ?? const [];

  List<AyahRange> get effectiveSabaqRanges {
    if (sabaqRanges.isNotEmpty) return sabaqRanges;
    return sabaqRange.ayahCount > 0 ? [sabaqRange] : const [];
  }

  int get sabaqTotalAyahs => effectiveSabaqRanges.fold<int>(
        0,
        (sum, r) => sum + r.ayahCount,
      );

  bool isResumed(HifzSection section) => resumedSections.contains(section);

  int get manzilTotalAyahs =>
      manzilRanges.fold<int>(0, (sum, r) => sum + r.ayahCount);

  bool get hasSabqi => !isRestDay && sabqiRange.ayahCount > 0;

  bool get hasManzil =>
      !isRestDay && manzilParaIds.isNotEmpty && manzilTotalAyahs > 0;

  bool hasAssignmentFor(HifzSection section) =>
      !isRestDay && ayahCountFor(section) > 0;

  AyahRange rangeFor(HifzSection section) {
    switch (section) {
      case HifzSection.sabaq:
        return effectiveSabaqRanges.isNotEmpty
            ? effectiveSabaqRanges.first
            : sabaqRange;
      case HifzSection.sabqi:
        return sabqiRange;
      case HifzSection.manzil:
        return manzilRanges.isNotEmpty
            ? manzilRanges.first
            : const AyahRange(0, -1);
    }
  }

  int ayahCountFor(HifzSection section) {
    switch (section) {
      case HifzSection.sabaq:
        return sabaqTotalAyahs;
      case HifzSection.sabqi:
        return sabqiRange.ayahCount;
      case HifzSection.manzil:
        return manzilTotalAyahs;
    }
  }
}

class SectionLog {
  final String dateKey;
  final HifzSection section;
  final DayStatus status;
  final String? completedAt;
  final int ayahCount;
  final String? resolvedAt;

  const SectionLog({
    required this.dateKey,
    required this.section,
    required this.status,
    this.completedAt,
    required this.ayahCount,
    this.resolvedAt,
  });

  bool get isCarryOverResolved => resolvedAt != null;

  bool get isUnresolvedCarryOver =>
      status == DayStatus.missed && resolvedAt == null;

  SectionLog copyWith({
    DayStatus? status,
    String? completedAt,
    int? ayahCount,
    String? resolvedAt,
  }) {
    return SectionLog(
      dateKey: dateKey,
      section: section,
      status: status ?? this.status,
      completedAt: completedAt ?? this.completedAt,
      ayahCount: ayahCount ?? this.ayahCount,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'date_key': dateKey,
        'section': section.id,
        'status': status.id,
        'completed_at': completedAt,
        'ayah_count': ayahCount,
        'resolved_at': resolvedAt,
      };

  factory SectionLog.fromMap(Map<String, Object?> map) {
    return SectionLog(
      dateKey: map['date_key'] as String,
      section: HifzSection.fromId(map['section'] as String),
      status: DayStatus.fromId(map['status'] as String),
      completedAt: map['completed_at'] as String?,
      ayahCount: map['ayah_count'] as int,
      resolvedAt: map['resolved_at'] as String?,
    );
  }
}

class CarryOverItem {
  final String originDateKey;
  final HifzSection section;
  final int ayahCount;
  final List<AyahRange> ranges;
  final List<int> paraIds;

  const CarryOverItem({
    required this.originDateKey,
    required this.section,
    required this.ayahCount,
    required this.ranges,
    this.paraIds = const [],
  });

  AyahRange get primaryRange =>
      ranges.isNotEmpty ? ranges.first : const AyahRange(0, -1);
}

class FineRecord {
  final int? id;
  final String dateKey;
  final HifzSection section;
  final double amount;
  final PenaltyCurrency currency;
  final String? clearedAt;
  final String createdAt;

  const FineRecord({
    this.id,
    required this.dateKey,
    required this.section,
    double? amount,
    int? amountPkr,
    this.currency = PenaltyCurrency.pkr,
    this.clearedAt,
    required this.createdAt,
  }) : amount = amount ?? (amountPkr != null ? amountPkr * 1.0 : 0.0);

  int get amountPkr => amount.round();

  bool get isCleared => clearedAt != null;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date_key': dateKey,
        'section': section.id,
        'amount_pkr': amount.round(),
        'amount': amount,
        'currency': currency.code,
        'cleared_at': clearedAt,
        'created_at': createdAt,
      };

  factory FineRecord.fromMap(Map<String, Object?> map) {
    final rawAmount = map['amount'];
    final rawPkr = map['amount_pkr'];
    final amt = rawAmount is num
        ? rawAmount.toDouble()
        : (rawPkr is num ? rawPkr.toDouble() : 0.0);
    return FineRecord(
      id: (map['id'] as num?)?.toInt(),
      dateKey: map['date_key'] as String,
      section: HifzSection.fromId(map['section'] as String),
      amount: amt,
      currency: PenaltyCurrency.fromCode(map['currency'] as String?),
      clearedAt: map['cleared_at'] as String?,
      createdAt: map['created_at'] as String,
    );
  }
}

enum NoteCategory {
  mutashabihat('mutashabihat', 'Mutashabihat'),
  transition('transition', 'Transition'),
  weakSpot('weak_spot', 'Weak Spot'),
  general('general', 'General');

  final String id;
  final String label;

  const NoteCategory(this.id, this.label);

  static List<NoteCategory> get visibleCategories => const [
        NoteCategory.mutashabihat,
        NoteCategory.weakSpot,
        NoteCategory.general,
      ];

  static NoteCategory fromId(String? id) {
    return NoteCategory.values.firstWhere(
      (c) => c.id == id,
      orElse: () => NoteCategory.general,
    );
  }
}

class HifzNote {
  final int? id;
  final String title;
  final String content;
  final NoteCategory category;
  final int? surahId;
  final int? ayahNumber;
  final int? paraId;
  final String createdAt;
  final String updatedAt;

  const HifzNote({
    this.id,
    required this.title,
    required this.content,
    this.category = NoteCategory.general,
    this.surahId,
    this.ayahNumber,
    this.paraId,
    required this.createdAt,
    required this.updatedAt,
  });

  HifzNote copyWith({
    int? id,
    String? title,
    String? content,
    NoteCategory? category,
    int? surahId,
    int? ayahNumber,
    int? paraId,
    String? createdAt,
    String? updatedAt,
  }) {
    return HifzNote(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      category: category ?? this.category,
      surahId: surahId ?? this.surahId,
      ayahNumber: ayahNumber ?? this.ayahNumber,
      paraId: paraId ?? this.paraId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'content': content,
        'category': category.id,
        'surah_id': surahId,
        'ayah_number': ayahNumber,
        'para_id': paraId,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory HifzNote.fromMap(Map<String, Object?> map) {
    return HifzNote(
      id: map['id'] as int?,
      title: map['title'] as String,
      content: map['content'] as String,
      category: NoteCategory.fromId(map['category'] as String?),
      surahId: map['surah_id'] as int?,
      ayahNumber: map['ayah_number'] as int?,
      paraId: map['para_id'] as int?,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }
}

class ExtraLessonLog {
  final int? id;
  final String dateKey;
  final HifzSection section;
  final int stepIndex; // 0-based plan step index (or paraId - 1 for Manzil-only)
  final int ayahCount;
  final String completedAt;
  final int? paraId;

  const ExtraLessonLog({
    this.id,
    required this.dateKey,
    required this.section,
    required this.stepIndex,
    required this.ayahCount,
    required this.completedAt,
    this.paraId,
  });

  ExtraLessonLog copyWith({
    int? id,
    String? dateKey,
    HifzSection? section,
    int? stepIndex,
    int? ayahCount,
    String? completedAt,
    int? paraId,
  }) {
    return ExtraLessonLog(
      id: id ?? this.id,
      dateKey: dateKey ?? this.dateKey,
      section: section ?? this.section,
      stepIndex: stepIndex ?? this.stepIndex,
      ayahCount: ayahCount ?? this.ayahCount,
      completedAt: completedAt ?? this.completedAt,
      paraId: paraId ?? this.paraId,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date_key': dateKey,
        'section': section.id,
        'step_index': stepIndex,
        'ayah_count': ayahCount,
        'completed_at': completedAt,
        'para_id': paraId,
      };

  factory ExtraLessonLog.fromMap(Map<String, Object?> map) {
    return ExtraLessonLog(
      id: (map['id'] as num?)?.toInt(),
      dateKey: map['date_key'] as String,
      section: HifzSection.fromId(map['section'] as String),
      stepIndex: (map['step_index'] as num).toInt(),
      ayahCount: (map['ayah_count'] as num).toInt(),
      completedAt: map['completed_at'] as String,
      paraId: (map['para_id'] as num?)?.toInt(),
    );
  }
}

class ExtraLessonOffer {
  final HifzSection section;
  final int stepIndex;
  final int extraNumber; // 1-based extra count for today (e.g. #1, #2, #3)
  final List<AyahRange> ranges;
  final int ayahCount;
  final int paraId;

  const ExtraLessonOffer({
    required this.section,
    required this.stepIndex,
    required this.extraNumber,
    required this.ranges,
    required this.ayahCount,
    required this.paraId,
  });

  AyahRange get primaryRange =>
      ranges.isNotEmpty ? ranges.first : const AyahRange(0, -1);

  int get startAyah => primaryRange.startAyah;
  int get endAyah =>
      ranges.isNotEmpty ? ranges.last.endAyah : primaryRange.endAyah;
}
