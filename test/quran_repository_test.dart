import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:murajaah_hifz/models/quran_models.dart';
import 'package:murajaah_hifz/services/quran_repository.dart';

QuranRepository loadRepoFromDisk() {
  return QuranRepository.fromJsonStrings(
    metaJson: File('assets/data/quran_meta.json').readAsStringSync(),
    textJson: File('assets/data/quran_text.json').readAsStringSync(),
    uthmaniLayoutJson: File('assets/data/layout_uthmani.json').readAsStringSync(),
    indopak16LayoutJson: File('assets/data/layout_indopak16.json').readAsStringSync(),
  );
}

void main() {
  late QuranRepository repo;

  setUpAll(() {
    repo = loadRepoFromDisk();
  });

  test('loads complete 6236 ayahs, 114 surahs, 30 paras, and both layouts', () {
    expect(repo.uthmaniAyahs.length, 6236);
    expect(repo.indopakAyahs.length, 6236);
    expect(repo.surahs.length, 114);
    expect(repo.paras.length, 30);
    expect(repo.uthmaniPages.length, 604);
    expect(repo.indopak16Pages.length, 548);
  });

  test('script switching returns distinct Uthmani vs Pakistani 16-Line text and pages', () {
    final fatihah1 = repo.ayahDetail(0);
    expect(fatihah1.surah.nameEn, 'Al-Fatihah');
    expect(fatihah1.uthmaniText, isNotEmpty);
    expect(fatihah1.indopakText, isNotEmpty);
    expect(fatihah1.uthmaniText, isNot(equals(fatihah1.indopakText)));

    // Mid-Quran ayah has different page numbers in 604-page Uthmani vs 548-page 16-Line
    const midAyah = 3000;
    final uthPage = repo.pageNumberForAyah(midAyah, QuranScript.uthmani);
    final indoPage = repo.pageNumberForAyah(midAyah, QuranScript.indopak16);
    expect(uthPage, inInclusiveRange(1, 604));
    expect(indoPage, inInclusiveRange(1, 548));
    expect(uthPage, isNot(equals(indoPage)));
  });

  test('line segment slicing extracts valid Arabic text for 16-line and Uthmani pages', () {
    for (final script in QuranScript.values) {
      final pages = repo.pagesFor(script);
      // Page 3 (index 2) contains Al-Baqarah text lines
      final page = pages[2];
      bool foundText = false;
      for (int lineIdx = 0; lineIdx < page.lines.length; lineIdx++) {
        if (!page.lines[lineIdx].isSpecial) {
          final segs = repo.segmentsForLine(2, lineIdx, script);
          expect(segs, isNotEmpty);
          expect(segs.first.text.trim(), isNotEmpty);
          foundText = true;
        }
      }
      expect(foundText, isTrue);
    }
  });

  test('Para and Surah Arabic headers contain no unsupported rare/tofu codepoints', () {
    expect(repo.paraById(1).nameAr, 'الم');
    for (final p in repo.paras) {
      expect(p.nameAr.contains('\u089C'), isFalse,
          reason: 'Para ${p.id} contains U+089C');
      expect(p.nameAr.contains('\u200C'), isFalse,
          reason: 'Para ${p.id} contains ZWNJ');
    }
    for (final s in repo.surahs) {
      expect(s.nameAr.contains('\u089C'), isFalse,
          reason: 'Surah ${s.id} contains U+089C');
      expect(s.nameAr.contains('\u200C'), isFalse,
          reason: 'Surah ${s.id} contains ZWNJ');
    }
  });
}
