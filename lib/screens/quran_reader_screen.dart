import 'package:flutter/material.dart';
import '../models/hifz_models.dart';
import '../models/quran_models.dart';
import '../services/app_state.dart';
import '../services/quran_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/completion_confirm_dialog.dart';
import '../widgets/script_switcher.dart';

class QuranReaderScreen extends StatefulWidget {
  final AppState state;
  final HifzSection section;
  final int initialAyah;
  final int highlightStartAyah;
  final int highlightEndAyah;
  final List<AyahRange>? manzilRanges;
  final ExtraLessonOffer? extraLessonOffer;

  const QuranReaderScreen({
    super.key,
    required this.state,
    required this.section,
    required this.initialAyah,
    required this.highlightStartAyah,
    required this.highlightEndAyah,
    this.manzilRanges,
    this.extraLessonOffer,
  });

  @override
  State<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends State<QuranReaderScreen> {
  late PageController _pageController;
  late int _currentPageIndex; // 0-based page index
  bool _focusTargetOnly = false;
  double _fontSize = 23;
  final Map<String, List<LineSegment>> _lineSegmentCache = {};

  QuranScript get _script => widget.state.selectedScript;

  List<LineSegment> _cachedSegments(
    int pageIdx,
    int lineIdx,
    QuranScript script,
  ) {
    final key = '${script.id}_${pageIdx}_$lineIdx';
    return _lineSegmentCache.putIfAbsent(
      key,
      () => widget.state.repo.segmentsForLine(pageIdx, lineIdx, script),
    );
  }

  @override
  void initState() {
    super.initState();
    final pageNum = widget.state.repo.pageNumberForAyah(
      widget.initialAyah,
      _script,
    );
    _currentPageIndex = pageNum - 1;
    _pageController = PageController(initialPage: _currentPageIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  bool _isAyahHighlighted(int ayahIdx) {
    final ranges = widget.manzilRanges;
    if (ranges != null && ranges.isNotEmpty) {
      return ranges.any((r) => ayahIdx >= r.startAyah && ayahIdx <= r.endAyah);
    }
    return ayahIdx >= widget.highlightStartAyah &&
        ayahIdx <= widget.highlightEndAyah;
  }

  void _onScriptChanged(QuranScript newScript) async {
    if (newScript == _script) return;
    final pages = widget.state.repo.pagesFor(_script);
    int anchorAyah = widget.initialAyah;
    if (_currentPageIndex >= 0 && _currentPageIndex < pages.length) {
      for (final l in pages[_currentPageIndex].lines) {
        if (l.ayahIdx >= 0) {
          anchorAyah = l.ayahIdx;
          break;
        }
      }
    }
    await widget.state.switchScript(newScript);
    final newPageNum = widget.state.repo.pageNumberForAyah(anchorAyah, newScript);
    if (!mounted) return;
    setState(() {
      _currentPageIndex = newPageNum - 1;
      _pageController.jumpToPage(_currentPageIndex);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final script = widget.state.selectedScript;
        final pages = widget.state.repo.pagesFor(script);
        final isExtra = widget.extraLessonOffer != null;
        final isCompleted = !isExtra &&
            widget.state.statusForToday(widget.section) == DayStatus.completed;
        final isUnlocked =
            isExtra || widget.state.isSectionUnlocked(widget.section);

        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) {
              ScaffoldMessenger.of(context).clearSnackBars();
            }
          },
          child: Scaffold(
            appBar: AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isExtra
                        ? 'Extra Lesson #${widget.extraLessonOffer!.extraNumber}'
                        : '${widget.section.title} Reader',
                  ),
                  Text(
                    _focusTargetOnly
                        ? 'Target Focus'
                        : 'Page ${_currentPageIndex + 1} / ${pages.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: c.inkMuted,
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip:
                      _focusTargetOnly ? 'Mushaf Page View' : 'Target Ayahs Only',
                  icon: Icon(
                    _focusTargetOnly
                        ? Icons.auto_stories_outlined
                        : Icons.center_focus_strong_outlined,
                  ),
                  onPressed: () {
                    setState(() => _focusTargetOnly = !_focusTargetOnly);
                  },
                ),
                PopupMenuButton<double>(
                  icon: const Icon(Icons.format_size),
                  tooltip: 'Font Size',
                  onSelected: (v) => setState(() => _fontSize = v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 15, child: Text('Extra Small (15pt)')),
                    PopupMenuItem(value: 17, child: Text('Small (17pt)')),
                    PopupMenuItem(value: 19, child: Text('Compact (19pt)')),
                    PopupMenuItem(value: 23, child: Text('Standard (23pt)')),
                    PopupMenuItem(value: 28, child: Text('Large (28pt)')),
                  ],
                ),
              ],
            ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: ScriptSwitcher(
                    selected: script,
                    onChanged: _onScriptChanged,
                    compact: true,
                  ),
                ),
                Expanded(
                  child: _focusTargetOnly
                      ? _buildTargetFocusList(script, c)
                      : PageView.builder(
                          controller: _pageController,
                          reverse: true, // Right-to-left Mushaf page turn
                          itemCount: pages.length,
                          onPageChanged: (idx) {
                            setState(() => _currentPageIndex = idx);
                          },
                          itemBuilder: (context, idx) {
                            return _buildMushafPage(idx, pages[idx], script, c);
                          },
                        ),
                ),
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border(top: BorderSide(color: c.border)),
                    ),
                    child: Row(
                      children: [
                        if (!_focusTargetOnly)
                          OutlinedButton(
                            onPressed: () {
                              final p = widget.state.repo
                                  .pageNumberForAyah(widget.initialAyah, script);
                              _pageController.jumpToPage(p - 1);
                            },
                            child: const Text('Target Start'),
                          ),
                        if (!_focusTargetOnly) const SizedBox(width: 10),
                        Expanded(
                          child: isCompleted
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.emeraldLight,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.check_circle,
                                        size: 18,
                                        color: c.emerald,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${widget.section.title} Completed',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: c.emerald,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : ElevatedButton.icon(
                                  onPressed: !isUnlocked
                                      ? null
                                      : () async {
                                          if (isExtra) {
                                            await _completeExtraAndChain(
                                              context,
                                            );
                                            return;
                                          }
                                          final confirmed =
                                              await confirmMarkComplete(
                                            context,
                                            widget.state,
                                            widget.section,
                                          );
                                          if (!confirmed) return;
                                          final ok = await widget.state
                                              .markTodayCompleted(
                                            widget.section,
                                          );
                                          if (!ok || !context.mounted) return;
                                          final nextOffer =
                                              widget.state.nextExtraLessonOffer;
                                          if (widget.state
                                                  .isDailyTargetCompleted &&
                                              nextOffer != null) {
                                            _promptNextExtraLesson(
                                              context,
                                              nextOffer,
                                              title: 'Daily Target Complete!',
                                            );
                                          } else {
                                            ScaffoldMessenger.of(context)
                                              ..clearSnackBars()
                                              ..showSnackBar(
                                                SnackBar(
                                                  duration: const Duration(
                                                    seconds: 2,
                                                  ),
                                                  content: Text(
                                                    '${widget.section.title} completed.',
                                                  ),
                                                ),
                                              );
                                          }
                                        },
                                  icon: Icon(
                                    isUnlocked
                                        ? Icons.check_circle_outline
                                        : Icons.lock_outline,
                                  ),
                                  label: Text(
                                    isExtra
                                        ? 'Done · Extra #${widget.extraLessonOffer!.extraNumber}'
                                        : (isUnlocked
                                            ? 'Mark ${widget.section.title} Done'
                                            : 'Locked'),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _completeExtraAndChain(BuildContext context) async {
    final logged = await widget.state.completeNextExtraLesson();
    if (logged == null || !context.mounted) return;
    final nextOffer = widget.state.nextExtraLessonOffer;
    if (nextOffer == null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 3),
            content: Text('Extra lesson completed! All plan lessons finished.'),
          ),
        );
      Navigator.of(context).pop();
      return;
    }
    _promptNextExtraLesson(
      context,
      nextOffer,
      title: 'Extra Lesson #${widget.extraLessonOffer!.extraNumber} Done!',
      replaceCurrent: true,
    );
  }

  Future<void> _promptNextExtraLesson(
    BuildContext context,
    ExtraLessonOffer nextOffer, {
    required String title,
    bool replaceCurrent = false,
  }) async {
    final summary = nextOffer.section == HifzSection.manzil
        ? 'Para ${nextOffer.paraId} · ${nextOffer.ayahCount} ayahs'
        : '${widget.state.repo.formatRangeSummary(nextOffer.startAyah, nextOffer.endAyah)} · ${nextOffer.ayahCount} ayahs';
    final goNext = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(
          'Would you like to memorize Extra Lesson #${nextOffer.extraNumber} now?\n\n'
          '$summary\n\n'
          'Tomorrow\'s regular scheduled lesson will remain unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not Now'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Memorize Next'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    final nav = Navigator.of(context);
    if (goNext == true) {
      final route = MaterialPageRoute(
        builder: (_) => QuranReaderScreen(
          state: widget.state,
          section: nextOffer.section,
          initialAyah: nextOffer.startAyah,
          highlightStartAyah: nextOffer.startAyah,
          highlightEndAyah: nextOffer.endAyah,
          manzilRanges: nextOffer.ranges,
          extraLessonOffer: nextOffer,
        ),
      );
      if (replaceCurrent) {
        nav.pushReplacement(route);
      } else {
        nav.push(route);
      }
    } else if (replaceCurrent) {
      nav.pop();
    }
  }

  Widget _buildMushafPage(
    int pageIdx,
    MushafPage page,
    QuranScript script,
    AppColors c,
  ) {
    final repo = widget.state.repo;
    int? firstAyah;
    for (final l in page.lines) {
      if (l.ayahIdx >= 0) {
        firstAyah = l.ayahIdx;
        break;
      }
    }
    final headerMeta = firstAyah != null ? repo.ayahDetail(firstAyah) : null;

    return RepaintBoundary(
      child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        decoration: BoxDecoration(
          color: c.quranPageBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final lineMaxWidth = constraints.maxWidth;
            return Column(
              children: [
                if (headerMeta != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Para ${headerMeta.para.id} · ${headerMeta.para.nameAr}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: c.inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          headerMeta.surah.nameEn,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: c.emerald,
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 1),
                const SizedBox(height: 10),
                ...List.generate(page.lines.length, (lineIdx) {
                  final line = page.lines[lineIdx];
                  if (line.isBismillah) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: SizedBox(
                        width: lineMaxWidth,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.center,
                          child: Directionality(
                            textDirection: TextDirection.rtl,
                            child: Text(
                              'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ',
                              textAlign: TextAlign.center,
                              softWrap: false,
                              maxLines: 1,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontFamily: script.fontFamily,
                                fontSize: _fontSize,
                                height: 1.65,
                                color: c.quranText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                  if (line.isSurahHeader) {
                    final surah = repo.surahs[line.surahIdx.clamp(0, 113)];
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      padding: const EdgeInsets.symmetric(
                        vertical: 7,
                        horizontal: 10,
                      ),
                      decoration: BoxDecoration(
                        color: c.quranSurahHeaderBg,
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: c.gold.withValues(alpha: 0.45)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.center,
                        child: Text(
                          'سُورَةُ ${surah.nameAr}  ·  ${surah.nameEn}',
                          textAlign: TextAlign.center,
                          softWrap: false,
                          maxLines: 1,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: c.quranText,
                          ),
                        ),
                      ),
                    );
                  }

                  final segments = _cachedSegments(pageIdx, lineIdx, script);
                  if (segments.isEmpty) return const SizedBox.shrink();

                  // Strict single-line rendering preserves exact Mushaf line & page boundaries
                  // across all font scales without wrapping words onto the next line.
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: SizedBox(
                      width: lineMaxWidth,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.center,
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: RichText(
                            textAlign: TextAlign.center,
                            softWrap: false,
                            maxLines: 1,
                            overflow: TextOverflow.visible,
                            textScaler: TextScaler.noScaling,
                            text: TextSpan(
                              style: TextStyle(
                                fontFamily: script.fontFamily,
                                fontSize: _fontSize,
                                height:
                                    script == QuranScript.indopak16 ? 1.8 : 1.7,
                                color: c.quranText,
                              ),
                              children: List.generate(segments.length, (i) {
                                final seg = segments[i];
                                final suffix =
                                    i < segments.length - 1 ? ' ' : '';
                                return TextSpan(
                                  text: '${seg.text}$suffix',
                                  style: TextStyle(
                                    color: c.quranText,
                                    backgroundColor:
                                        _isAyahHighlighted(seg.ayahIdx)
                                            ? c.quranHighlightBg
                                            : null,
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                Text(
                  '— ${page.pageNumber} —',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.inkMuted,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      ),
    );
  }

  Widget _buildTargetFocusList(QuranScript script, AppColors c) {
    final ranges = widget.manzilRanges ??
        [AyahRange(widget.highlightStartAyah, widget.highlightEndAyah)];
    final ayahs = <int>[];
    for (final r in ranges) {
      for (int a = r.startAyah; a <= r.endAyah; a++) {
        ayahs.add(a);
      }
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: ayahs.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final detail = widget.state.repo.ayahDetail(ayahs[index]);
        return Card(
          color: c.quranPageBg,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      detail.reference,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: c.emerald,
                      ),
                    ),
                    Text(
                      'Para ${detail.para.id}',
                      style: TextStyle(
                        fontSize: 11,
                        color: c.inkMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    detail.textFor(script),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: script.fontFamily,
                      fontSize: _fontSize,
                      height: 1.85,
                      color: c.quranText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
