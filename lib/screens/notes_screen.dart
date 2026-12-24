import 'package:flutter/material.dart';
import '../models/hifz_models.dart';
import '../models/quran_models.dart';
import '../services/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';

class NotesScreen extends StatefulWidget {
  final AppState state;

  const NotesScreen({super.key, required this.state});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _ayahFilterCtrl = TextEditingController();
  NoteCategory? _filterCategory;
  int? _filterParaId;
  int? _filterSurahId;
  int? _filterAyahNumber;

  @override
  void dispose() {
    _searchController.dispose();
    _ayahFilterCtrl.dispose();
    super.dispose();
  }

  void _applyFilter() {
    widget.state.searchNotes(
      query: _searchController.text,
      category: _filterCategory,
      paraId: _filterParaId,
      surahId: _filterSurahId,
      ayahNumber: _filterAyahNumber,
    );
  }

  List<ParaInfo> get _availableParas {
    final repo = widget.state.repo;
    if (_filterAyahNumber != null && _filterAyahNumber! > 0) {
      return repo.parasWithAyah(_filterAyahNumber!);
    }
    return repo.paras;
  }

  List<SurahInfo> get _availableSurahs {
    final repo = widget.state.repo;
    if (_filterAyahNumber != null && _filterAyahNumber! > 0) {
      return repo.surahsWithAyah(_filterAyahNumber!, paraId: _filterParaId);
    }
    if (_filterParaId != null) {
      return repo.surahsInPara(_filterParaId!);
    }
    return repo.surahs;
  }

  void _onParaSelected(int? paraId) {
    setState(() {
      _filterParaId = paraId;
      if (paraId != null && _filterSurahId != null) {
        final inPara = widget.state.repo.surahsInPara(paraId);
        if (!inPara.any((s) => s.id == _filterSurahId)) {
          _filterSurahId = null;
        }
      }
    });
    _applyFilter();
  }

  void _onSurahSelected(int? surahId) {
    setState(() {
      _filterSurahId = surahId;
      if (surahId != null) {
        final para = widget.state.repo.paraForSurahAyah(
          surahId,
          _filterAyahNumber ?? 1,
        );
        _filterParaId = para.id;
      }
    });
    _applyFilter();
  }

  void _onAyahChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    final validAyah = (parsed != null && parsed > 0) ? parsed : null;
    setState(() {
      _filterAyahNumber = validAyah;
      if (validAyah != null) {
        final matchingParas = widget.state.repo.parasWithAyah(validAyah);
        if (_filterParaId != null &&
            !matchingParas.any((p) => p.id == _filterParaId)) {
          _filterParaId = null;
        }
        if (_filterSurahId != null) {
          final surah = widget.state.repo.surahById(_filterSurahId!);
          if (surah.ayahCount < validAyah) {
            _filterSurahId = null;
          } else {
            _filterParaId =
                widget.state.repo.paraForSurahAyah(surah.id, validAyah).id;
          }
        }
      }
    });
    _applyFilter();
  }

  void _clearLocationFilters() {
    _ayahFilterCtrl.clear();
    setState(() {
      _filterParaId = null;
      _filterSurahId = null;
      _filterAyahNumber = null;
    });
    _applyFilter();
  }

  Future<void> _openEditor({HifzNote? existing}) async {
    final c = AppColors.of(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _NoteEditorSheet(
        state: widget.state,
        existing: existing,
        initialParaId: existing == null ? _filterParaId : null,
        initialSurahId: existing == null ? _filterSurahId : null,
        initialAyah: existing == null ? _filterAyahNumber : null,
      ),
    );
    if (saved == true) {
      _applyFilter();
    }
  }

  Future<void> _confirmDelete(HifzNote note) async {
    final c = AppColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note?'),
        content: Text('Delete "${note.title}" permanently?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.crimsonButton),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && note.id != null) {
      await widget.state.deleteNote(note.id!);
      _applyFilter();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final notes = widget.state.notes;
    final paras = _availableParas;
    final surahs = _availableSurahs;
    final safeParaValue =
        paras.any((p) => p.id == _filterParaId) ? _filterParaId : null;
    final safeSurahValue =
        surahs.any((s) => s.id == _filterSurahId) ? _filterSurahId : null;
    final hasLocationFilter =
        _filterParaId != null || _filterSurahId != null || _filterAyahNumber != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Muraja\'ah Notes'),
        actions: [
          if (hasLocationFilter)
            TextButton(
              onPressed: _clearLocationFilters,
              child: const Text('Clear'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: c.emeraldButton,
        foregroundColor: Colors.white,
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add),
        label: const Text('New Note'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search notes...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                          _applyFilter();
                        },
                      )
                    : null,
              ),
              onChanged: (_) {
                setState(() {});
                _applyFilter();
              },
            ),
          ),

          // Synced Para <-> Surah <-> Ayah filters
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int?>(
                    key: ValueKey('filter_para_${paras.length}_$safeParaValue'),
                    initialValue: safeParaValue,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Para',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('All'),
                      ),
                      ...paras.map(
                        (p) => DropdownMenuItem<int?>(
                          value: p.id,
                          child: Text('Para ${p.id}'),
                        ),
                      ),
                    ],
                    onChanged: _onParaSelected,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<int?>(
                    key: ValueKey(
                        'filter_surah_${_filterParaId}_${_filterAyahNumber}_$safeSurahValue'),
                    initialValue: safeSurahValue,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Surah',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('All'),
                      ),
                      ...surahs.map(
                        (s) => DropdownMenuItem<int?>(
                          value: s.id,
                          child: Text(
                            '${s.id}. ${s.nameEn}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: _onSurahSelected,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _ayahFilterCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Ayah',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                    onChanged: _onAyahChanged,
                  ),
                ),
              ],
            ),
          ),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Row(
              children: [
                _buildCategoryChip(
                  context: context,
                  c: c,
                  label: 'All',
                  selected: _filterCategory == null,
                  onTap: () {
                    setState(() => _filterCategory = null);
                    _applyFilter();
                  },
                ),
                const SizedBox(width: 8),
                ...NoteCategory.visibleCategories.map(
                  (cat) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _buildCategoryChip(
                      context: context,
                      c: c,
                      label: cat.label,
                      selected: _filterCategory == cat,
                      onTap: () {
                        setState(() {
                          _filterCategory = _filterCategory == cat ? null : cat;
                        });
                        _applyFilter();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: notes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.note_alt_outlined,
                            size: 48,
                            color: c.inkMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No Notes Yet',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: c.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            hasLocationFilter
                                ? 'No notes saved for this selection.'
                                : 'Save mutashabihat, weak spots, and reminders for your revision.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: c.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                    itemCount: notes.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final note = notes[idx];
                      final updated = DateTime.tryParse(note.updatedAt);
                      final surahLabel = note.surahId != null
                          ? widget.state.repo.surahById(note.surahId!).nameEn
                          : null;
                      final refParts = <String>[
                        if (surahLabel != null)
                          note.ayahNumber != null
                              ? '$surahLabel ${note.surahId}:${note.ayahNumber}'
                              : surahLabel,
                        if (note.paraId != null) 'Para ${note.paraId}',
                      ];

                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _openEditor(existing: note),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.emeraldLight,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        note.category.label,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: c.emerald,
                                        ),
                                      ),
                                    ),
                                    if (refParts.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          refParts.join(' · '),
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: c.amber,
                                          ),
                                        ),
                                      ),
                                    ] else
                                      const Spacer(),
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                        color: c.inkMuted,
                                      ),
                                      onPressed: () => _confirmDelete(note),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  note.title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: c.ink,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  note.content,
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: c.inkMuted,
                                    height: 1.4,
                                  ),
                                ),
                                if (updated != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Updated ${AppDateUtils.formatShortDate(updated)}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: c.inkMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip({
    required BuildContext context,
    required AppColors c,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: selected,
      checkmarkColor: Colors.white,
      backgroundColor: isDark ? c.surfaceMuted : Colors.white,
      selectedColor: c.emeraldButton,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      pressElevation: 0,
      side: BorderSide(
        color: selected ? c.emeraldButton : c.border,
        width: 1,
      ),
      labelStyle: TextStyle(
        color: selected ? Colors.white : c.ink,
        fontWeight: FontWeight.w600,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _NoteEditorSheet extends StatefulWidget {
  final AppState state;
  final HifzNote? existing;
  final int? initialParaId;
  final int? initialSurahId;
  final int? initialAyah;

  const _NoteEditorSheet({
    required this.state,
    this.existing,
    this.initialParaId,
    this.initialSurahId,
    this.initialAyah,
  });

  @override
  State<_NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends State<_NoteEditorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _contentCtrl;
  late final TextEditingController _ayahCtrl;
  late NoteCategory _category;
  int? _surahId;
  int? _paraId;
  int? _ayahNumber;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _contentCtrl = TextEditingController(text: e?.content ?? '');
    _ayahNumber = e?.ayahNumber ?? widget.initialAyah;
    _ayahCtrl = TextEditingController(
      text: _ayahNumber != null ? '$_ayahNumber' : '',
    );
    final rawCat = e?.category ?? NoteCategory.mutashabihat;
    _category = NoteCategory.visibleCategories.contains(rawCat)
        ? rawCat
        : NoteCategory.general;
    _surahId = e?.surahId ?? widget.initialSurahId;
    _paraId = e?.paraId ?? widget.initialParaId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _ayahCtrl.dispose();
    super.dispose();
  }

  List<ParaInfo> get _availableParas {
    final repo = widget.state.repo;
    if (_ayahNumber != null && _ayahNumber! > 0) {
      return repo.parasWithAyah(_ayahNumber!);
    }
    return repo.paras;
  }

  List<SurahInfo> get _availableSurahs {
    final repo = widget.state.repo;
    if (_ayahNumber != null && _ayahNumber! > 0) {
      return repo.surahsWithAyah(_ayahNumber!, paraId: _paraId);
    }
    if (_paraId != null) {
      return repo.surahsInPara(_paraId!);
    }
    return repo.surahs;
  }

  void _onParaChanged(int? paraId) {
    setState(() {
      _paraId = paraId;
      if (paraId != null && _surahId != null) {
        final inPara = widget.state.repo.surahsInPara(paraId);
        if (!inPara.any((s) => s.id == _surahId)) {
          _surahId = null;
        }
      }
    });
  }

  void _onSurahChanged(int? surahId) {
    setState(() {
      _surahId = surahId;
      if (surahId != null) {
        final para = widget.state.repo.paraForSurahAyah(
          surahId,
          _ayahNumber ?? 1,
        );
        _paraId = para.id;
      }
    });
  }

  void _onAyahChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    final validAyah = (parsed != null && parsed > 0) ? parsed : null;
    setState(() {
      _ayahNumber = validAyah;
      if (validAyah != null) {
        final matchingParas = widget.state.repo.parasWithAyah(validAyah);
        if (_paraId != null && !matchingParas.any((p) => p.id == _paraId)) {
          _paraId = null;
        }
        if (_surahId != null) {
          final surah = widget.state.repo.surahById(_surahId!);
          if (surah.ayahCount < validAyah) {
            _surahId = null;
          } else {
            _paraId =
                widget.state.repo.paraForSurahAyah(surah.id, validAyah).id;
          }
        }
      }
    });
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty || _contentCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a title and note text.')),
      );
      return;
    }
    setState(() => _saving = true);
    await widget.state.saveNote(
      id: widget.existing?.id,
      title: _titleCtrl.text,
      content: _contentCtrl.text,
      category: _category,
      surahId: _surahId,
      ayahNumber: _ayahNumber,
      paraId: _paraId,
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final paras = _availableParas;
    final surahs = _availableSurahs;
    final safePara = paras.any((p) => p.id == _paraId) ? _paraId : null;
    final safeSurah = surahs.any((s) => s.id == _surahId) ? _surahId : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? 'New Note' : 'Edit Note',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Title',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<NoteCategory>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: NoteCategory.visibleCategories
                  .map(
                    (cat) => DropdownMenuItem(
                      value: cat,
                      child: Text(cat.label),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _category = v);
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int?>(
                    key: ValueKey('edit_para_${paras.length}_$safePara'),
                    initialValue: safePara,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Para'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('None'),
                      ),
                      ...paras.map(
                        (p) => DropdownMenuItem<int?>(
                          value: p.id,
                          child: Text('Para ${p.id}'),
                        ),
                      ),
                    ],
                    onChanged: _onParaChanged,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<int?>(
                    key: ValueKey(
                        'edit_surah_${_paraId}_${_ayahNumber}_$safeSurah'),
                    initialValue: safeSurah,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Surah'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('None'),
                      ),
                      ...surahs.map(
                        (s) => DropdownMenuItem<int?>(
                          value: s.id,
                          child: Text(
                            '${s.id}. ${s.nameEn}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: _onSurahChanged,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ayahCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Ayah Number'),
              onChanged: _onAyahChanged,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _contentCtrl,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Note',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving...' : 'Save Note'),
            ),
          ],
        ),
      ),
    );
  }
}
