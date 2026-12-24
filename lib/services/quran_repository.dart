import 'dart:convert';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import '../models/quran_models.dart';

class LineSegment {
  final int ayahIdx;
  final String text;

  const LineSegment({required this.ayahIdx, required this.text});
}

class QuranRepository {
  static const int totalAyahs = 6236;
  static const int totalSurahs = 114;
  static const int totalParas = 30;

  final List<SurahInfo> surahs;
  final List<ParaInfo> paras;
  final List<String> uthmaniAyahs;
  final List<String> indopakAyahs;
  final List<MushafPage> uthmaniPages;
  final List<MushafPage> indopak16Pages;
  final Map<int, List<SurahInfo>> _surahsInParaCache = {};
  final Map<int, List<ParaInfo>> _parasForSurahCache = {};

  QuranRepository({
    required this.surahs,
    required this.paras,
    required this.uthmaniAyahs,
    required this.indopakAyahs,
    required this.uthmaniPages,
    required this.indopak16Pages,
  });

  static Future<QuranRepository> loadFromBundle([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    final metaStr = await b.loadString('assets/data/quran_meta.json');
    final textStr = await b.loadString('assets/data/quran_text.json');
    final uthLayoutStr = await b.loadString('assets/data/layout_uthmani.json');
    final indoLayoutStr = await b.loadString('assets/data/layout_indopak16.json');

    return fromJsonStrings(
      metaJson: metaStr,
      textJson: textStr,
      uthmaniLayoutJson: uthLayoutStr,
      indopak16LayoutJson: indoLayoutStr,
    );
  }

  static QuranRepository fromJsonStrings({
    required String metaJson,
    required String textJson,
    required String uthmaniLayoutJson,
    required String indopak16LayoutJson,
  }) {
    final meta = json.decode(metaJson) as Map<String, dynamic>;
    final texts = json.decode(textJson) as Map<String, dynamic>;
    final uthPagesRaw = json.decode(uthmaniLayoutJson) as List<dynamic>;
    final indoPagesRaw = json.decode(indopak16LayoutJson) as List<dynamic>;

    final surahs = (meta['surahs'] as List<dynamic>)
        .map((e) => SurahInfo.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    final paras = (meta['paras'] as List<dynamic>)
        .map((e) => ParaInfo.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    final uthmani = (texts['uthmani'] as List<dynamic>).cast<String>();
    final indopak = (texts['indopak'] as List<dynamic>).cast<String>();

    final uthPages = List<MushafPage>.generate(
      uthPagesRaw.length,
      (i) => MushafPage.fromJson(uthPagesRaw[i] as Map<String, dynamic>, i),
      growable: false,
    );
    final indoPages = List<MushafPage>.generate(
      indoPagesRaw.length,
      (i) => MushafPage.fromJson(indoPagesRaw[i] as Map<String, dynamic>, i),
      growable: false,
    );

    return QuranRepository(
      surahs: surahs,
      paras: paras,
      uthmaniAyahs: uthmani,
      indopakAyahs: indopak,
      uthmaniPages: uthPages,
      indopak16Pages: indoPages,
    );
  }

  SurahInfo surahForAyah(int globalAyahIdx) {
    final idx = globalAyahIdx.clamp(0, totalAyahs - 1);
    int low = 0;
    int high = surahs.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final s = surahs[mid];
      if (idx < s.startAyah) {
        high = mid - 1;
      } else if (idx > s.endAyah) {
        low = mid + 1;
      } else {
        return s;
      }
    }
    return surahs.last;
  }

  ParaInfo paraForAyah(int globalAyahIdx) {
    final idx = globalAyahIdx.clamp(0, totalAyahs - 1);
    int low = 0;
    int high = paras.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final p = paras[mid];
      if (idx < p.startAyah) {
        high = mid - 1;
      } else if (idx > p.endAyah) {
        low = mid + 1;
      } else {
        return p;
      }
    }
    return paras.last;
  }

  ParaInfo paraById(int paraId) => paras[(paraId - 1).clamp(0, totalParas - 1)];

  SurahInfo surahById(int surahId) => surahs[(surahId - 1).clamp(0, totalSurahs - 1)];

  List<SurahInfo> surahsInPara(int paraId) {
    final safeId = paraId.clamp(1, totalParas);
    return _surahsInParaCache.putIfAbsent(safeId, () {
      final para = paraById(safeId);
      return surahs
          .where((s) => s.endAyah >= para.startAyah && s.startAyah <= para.endAyah)
          .toList(growable: false);
    });
  }

  List<ParaInfo> parasForSurah(int surahId) {
    final safeId = surahId.clamp(1, totalSurahs);
    return _parasForSurahCache.putIfAbsent(safeId, () {
      final surah = surahById(safeId);
      return paras
          .where((p) => p.endAyah >= surah.startAyah && p.startAyah <= surah.endAyah)
          .toList(growable: false);
    });
  }

  ParaInfo paraForSurahAyah(int surahId, int ayahNumber) {
    final surah = surahById(surahId);
    final safeAyah = ayahNumber.clamp(1, surah.ayahCount);
    final globalIdx = surah.startAyah + safeAyah - 1;
    return paraForAyah(globalIdx);
  }

  List<SurahInfo> surahsWithAyah(int ayahNumber, {int? paraId}) {
    final source = paraId != null ? surahsInPara(paraId) : surahs;
    if (ayahNumber <= 0) return source;
    return source
        .where((s) => s.ayahCount >= ayahNumber)
        .toList(growable: false);
  }

  List<ParaInfo> parasWithAyah(int ayahNumber) {
    if (ayahNumber <= 0) return paras;
    return paras.where((p) {
      return surahsInPara(p.id).any((s) {
        if (s.ayahCount < ayahNumber) return false;
        final globalIdx = s.startAyah + ayahNumber - 1;
        return globalIdx >= p.startAyah && globalIdx <= p.endAyah;
      });
    }).toList(growable: false);
  }

  AyahDetail ayahDetail(int globalAyahIdx) {
    final idx = globalAyahIdx.clamp(0, totalAyahs - 1);
    final surah = surahForAyah(idx);
    final para = paraForAyah(idx);
    return AyahDetail(
      globalIndex: idx,
      surah: surah,
      ayahInSurah: (idx - surah.startAyah) + 1,
      para: para,
      uthmaniText: cleanText(uthmaniAyahs[idx]),
      indopakText: cleanText(indopakAyahs[idx]),
    );
  }

  String rawAyahText(int globalAyahIdx, QuranScript script) {
    final idx = globalAyahIdx.clamp(0, totalAyahs - 1);
    return script == QuranScript.uthmani ? uthmaniAyahs[idx] : indopakAyahs[idx];
  }

  String cleanText(String raw) => raw.replaceAll('\u200c', ' ');

  List<MushafPage> pagesFor(QuranScript script) =>
      script == QuranScript.uthmani ? uthmaniPages : indopak16Pages;

  /// Returns 1-based page number containing [globalAyahIdx] for [script].
  int pageNumberForAyah(int globalAyahIdx, QuranScript script) {
    final target = globalAyahIdx.clamp(0, totalAyahs - 1);
    final pages = pagesFor(script);
    int low = 0;
    int high = pages.length - 1;
    int best = 0;

    while (low <= high) {
      final mid = (low + high) >> 1;
      final firstAyah = _firstAyahOnOrAfterPage(pages, mid);
      if (firstAyah == null || firstAyah > target) {
        high = mid - 1;
      } else {
        best = mid;
        low = mid + 1;
      }
    }

    // Check if the ayah starts right at the end of previous page and continues onto best
    return best + 1;
  }

  int? _firstAyahOnOrAfterPage(List<MushafPage> pages, int pageIndex) {
    for (int p = pageIndex; p < pages.length; p++) {
      for (final line in pages[p].lines) {
        if (line.ayahIdx >= 0) return line.ayahIdx;
      }
    }
    return null;
  }

  /// Extracts text segments for line [lineIdx] on 0-based [pageIdx].
  List<LineSegment> segmentsForLine(int pageIdx, int lineIdx, QuranScript script) {
    final pages = pagesFor(script);
    final page = pages[pageIdx];
    final line = page.lines[lineIdx];
    if (line.isSpecial) return const [];

    // Find next non-special line across current or subsequent pages
    MushafLine? nextLine;
    for (int i = lineIdx + 1; i < page.lines.length; i++) {
      if (!page.lines[i].isSpecial) {
        nextLine = page.lines[i];
        break;
      }
    }
    if (nextLine == null) {
      for (int p = pageIdx + 1; p < pages.length; p++) {
        for (final candidate in pages[p].lines) {
          if (!candidate.isSpecial) {
            nextLine = candidate;
            break;
          }
        }
        if (nextLine != null) break;
      }
    }

    final startAyah = line.ayahIdx;
    final startWord = line.wordStartIdx;

    if (nextLine == null) {
      final raw = rawAyahText(startAyah, script);
      final sOff = _offsetForWordIdx(raw, startWord);
      final segText = cleanText(raw.substring(sOff)).trim();
      return segText.isEmpty
          ? const []
          : [LineSegment(ayahIdx: startAyah, text: segText)];
    }

    final endAyah = nextLine.ayahIdx;
    final endWord = nextLine.wordStartIdx;

    if (startAyah == endAyah) {
      final raw = rawAyahText(startAyah, script);
      final sOff = _offsetForWordIdx(raw, startWord);
      final eOff = _offsetForWordIdx(raw, endWord);
      if (eOff <= sOff) return const [];
      final segText = cleanText(raw.substring(sOff, eOff)).trim();
      return segText.isEmpty
          ? const []
          : [LineSegment(ayahIdx: startAyah, text: segText)];
    }

    final result = <LineSegment>[];
    final firstRaw = rawAyahText(startAyah, script);
    final sOff = _offsetForWordIdx(firstRaw, startWord);
    final firstText = cleanText(firstRaw.substring(sOff)).trim();
    if (firstText.isNotEmpty) {
      result.add(LineSegment(ayahIdx: startAyah, text: firstText));
    }

    for (int a = startAyah + 1; a < endAyah; a++) {
      final midText = cleanText(rawAyahText(a, script)).trim();
      if (midText.isNotEmpty) {
        result.add(LineSegment(
          ayahIdx: a,
          text: midText,
        ));
      }
    }

    if (endWord > 0) {
      final lastRaw = rawAyahText(endAyah, script);
      final eOff = _offsetForWordIdx(lastRaw, endWord);
      if (eOff > 0) {
        final lastText = cleanText(lastRaw.substring(0, eOff)).trim();
        if (lastText.isNotEmpty) {
          result.add(LineSegment(
            ayahIdx: endAyah,
            text: lastText,
          ));
        }
      }
    }

    return result;
  }

  int _offsetForWordIdx(String raw, int wordIdx) {
    if (wordIdx <= 0) return 0;
    int pos = raw.indexOf('\u200c');
    int count = 1;
    while (pos >= 0) {
      if (count == wordIdx) return pos + 1;
      pos = raw.indexOf('\u200c', pos + 1);
      count++;
    }
    return raw.length;
  }

  String formatRangeSummary(int startAyah, int endAyah) {
    final s = ayahDetail(startAyah);
    final e = ayahDetail(endAyah);
    if (s.surah.id == e.surah.id) {
      return '${s.surah.nameEn} (${s.surah.id}:${s.ayahInSurah}–${e.ayahInSurah})';
    }
    return '${s.surah.nameEn} ${s.surah.id}:${s.ayahInSurah} → ${e.surah.nameEn} ${e.surah.id}:${e.ayahInSurah}';
  }
}
