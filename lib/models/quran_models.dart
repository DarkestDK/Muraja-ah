/// Supported Quran scripts (strictly two scripts only).
enum QuranScript {
  uthmani('uthmani', 'Uthmani Script', 'DigitalKhattUthmani', 604),
  indopak16('indopak16', '16-Line IndoPak', 'DigitalKhattIndoPak', 548);

  final String id;
  final String label;
  final String fontFamily;
  final int totalPages;

  const QuranScript(this.id, this.label, this.fontFamily, this.totalPages);

  static QuranScript fromId(String? id) {
    return QuranScript.values.firstWhere(
      (s) => s.id == id,
      orElse: () => QuranScript.indopak16,
    );
  }
}

class SurahInfo {
  final int id; // 1..114
  final String nameAr;
  final String nameEn;
  final int ayahCount;
  final int startAyah; // 0-based global index

  const SurahInfo({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.ayahCount,
    required this.startAyah,
  });

  factory SurahInfo.fromJson(Map<String, dynamic> json) {
    return SurahInfo(
      id: json['id'] as int,
      nameAr: json['nameAr'] as String,
      nameEn: json['nameEn'] as String,
      ayahCount: json['ayahCount'] as int,
      startAyah: json['startAyah'] as int,
    );
  }

  int get endAyah => startAyah + ayahCount - 1;
}

class ParaInfo {
  final int id; // 1..30
  final String nameAr;
  final int startAyah; // 0-based global index
  final int ayahCount;

  const ParaInfo({
    required this.id,
    required this.nameAr,
    required this.startAyah,
    required this.ayahCount,
  });

  factory ParaInfo.fromJson(Map<String, dynamic> json) {
    return ParaInfo(
      id: json['id'] as int,
      nameAr: json['nameAr'] as String,
      startAyah: json['startAyah'] as int,
      ayahCount: json['ayahCount'] as int,
    );
  }

  int get endAyah => startAyah + ayahCount - 1;
}

class MushafLine {
  final int ayahIdx; // -1 for special header/bismillah, >= 0 for ayah index
  final int wordStartIdx; // if ayahIdx == -1: -999=Bismillah, <=0 => surahIdx = -val

  const MushafLine(this.ayahIdx, this.wordStartIdx);

  bool get isSpecial => ayahIdx < 0;
  bool get isBismillah => ayahIdx == -1 && wordStartIdx == -999;
  bool get isSurahHeader => ayahIdx == -1 && wordStartIdx != -999;
  int get surahIdx => -wordStartIdx; // 0-based surah index
}

class MushafPage {
  final int pageNumber; // 1-based page number for display
  final List<MushafLine> lines;

  const MushafPage({
    required this.pageNumber,
    required this.lines,
  });

  factory MushafPage.fromJson(Map<String, dynamic> json, int index) {
    final rawLines = json['l'] as List<dynamic>;
    return MushafPage(
      pageNumber: index + 1,
      lines: rawLines
          .map((e) => MushafLine((e as List<dynamic>)[0] as int, e[1] as int))
          .toList(growable: false),
    );
  }
}

class AyahDetail {
  final int globalIndex; // 0..6235
  final SurahInfo surah;
  final int ayahInSurah; // 1-based
  final ParaInfo para;
  final String uthmaniText;
  final String indopakText;

  const AyahDetail({
    required this.globalIndex,
    required this.surah,
    required this.ayahInSurah,
    required this.para,
    required this.uthmaniText,
    required this.indopakText,
  });

  String textFor(QuranScript script) =>
      script == QuranScript.uthmani ? uthmaniText : indopakText;

  String get reference => '${surah.nameEn} ${surah.id}:$ayahInSurah';
}
