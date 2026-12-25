/// Rules about surahs, reciters and recordings. Pure: no Flutter, so all of it is unit tested.
/// These match the website's src/lib/quran.js, so libraries saved there mean the same here.
library;

import 'dart:math';

const totalPages = 604;
const totalSurahs = 114;
const hafs = 1;
const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
const fatihah = 1;
const tawbah = 9;
const kahf = 18;

/// What stands under each verse: nothing, a translation ("tr:") or a tafsir ("taf:").
abstract final class Reading {
  static const none = 'none';
  static const saheeh = 'tr:1947';
  static const muyassar = 'taf:2012';
  static String forLanguage(bool arabic) => arabic ? none : saheeh;

  /// What to show when an administrator may have hidden [chosen]: the language's usual one, or the Arabic alone.
  static String offered(String chosen, {required bool arabic, required Set<String> hidden}) =>
      [chosen, forLanguage(arabic)].firstWhere((r) => !hidden.contains(r), orElse: () => none);
}

class Surah {
  const Surah({required this.id, required this.name, required this.arabic, required this.startPage, required this.endPage, required this.makki});

  factory Surah.fromJson(Map<String, dynamic> j, {String? arabic}) => Surah(
    id: _int(j['id']),
    name: '${j['name']}'.trim(),
    arabic: arabic ?? '${j['name']}'.trim(),
    startPage: _int(j['start_page']),
    endPage: _int(j['end_page']),
    makki: _int(j['makkia']) == 1,
  );

  final int id;
  final String name;
  final String arabic;
  final int startPage;
  final int endPage;
  final bool makki;

  int get pages => endPage - startPage + 1;
}

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// One recitation of a reciter: a riwayah in one style, on one server folder.
class Moshaf {
  Moshaf({required this.id, required this.name, required this.server, required this.riwayah, required this.surahs});

  factory Moshaf.fromJson(Map<String, dynamic> j) => Moshaf(
    id: _int(j['id']),
    name: '${j['name']}'.trim(),
    server: withSlash('${j['server']}'),
    riwayah: j['rewaya_id'] == null ? hafs : _int(j['rewaya_id']),
    surahs: '${j['surah_list'] ?? ''}'.split(',').map((s) => int.tryParse(s.trim()) ?? 0).where((n) => n > 0).toList(),
  );

  final int id;
  final String name;
  final String server;
  final int riwayah;
  final List<int> surahs;

  bool has(int surah) => surahs.contains(surah);
  bool get complete => surahs.length == totalSurahs;

  /// "Rewayat Hafs A'n Assem - Murattal": the riwayah, then the way it is recited.
  late final String style = _styleOf(name);
  late final String riwayahName = name.split(' - ').first.replaceFirst(RegExp(r'^(rewayat|رواية)\s+', caseSensitive: false), '').trim();
}

String _styleOf(String name) {
  final parts = name.split(' - ').skip(1).join(' - ');
  final style = parts.isEmpty ? name : parts;
  if (RegExp(r"mo'?ja?w+ad|مجو", caseSensitive: false).hasMatch(style)) return 'mujawwad';
  if (RegExp(r"mo['’]?a?l+im|معلم", caseSensitive: false).hasMatch(style)) return 'teaching';
  return 'murattal';
}

class Reciter {
  Reciter({required this.id, required this.name, required this.letter, required this.moshafs});

  factory Reciter.fromJson(Map<String, dynamic> j) {
    final name = '${j['name']}'.trim();
    final letter = '${j['letter'] ?? ''}'.trim();
    return Reciter(
      id: _int(j['id']),
      name: name,
      letter: (letter.isEmpty ? (name.isEmpty ? '#' : name.substring(0, 1)) : letter).toUpperCase(),
      moshafs: [for (final m in (j['moshaf'] as List? ?? const [])) Moshaf.fromJson((m as Map).cast())],
    );
  }

  final int id;
  final String name;
  final String letter;
  final List<Moshaf> moshafs;

  bool hasSurah(int surah) => moshafs.any((m) => m.has(surah));
  int get recordings => moshafs.fold(0, (n, m) => n + m.surahs.length);

  /// The plain (murattal) recitation if there is one, limited to those that hold the surah.
  Moshaf? defaultMoshaf([int? surah]) {
    final usable = moshafs.where((m) => surah == null || m.has(surah)).toList();
    return usable.where((m) => RegExp('murattal|مرتل', caseSensitive: false).hasMatch(m.name)).firstOrNull ?? usable.firstOrNull;
  }
}

String withSlash(String url) => url.endsWith('/') ? url : '$url/';
String surahFile(int surah) => '${'$surah'.padLeft(3, '0')}.mp3';

/// One recording. It keeps the JSON as the website writes it, so nothing is lost on the way to the
/// account and back, whichever version saved it.
class Track {
  Track(this.json);

  /// The first recitation keeps the id used by earlier versions of the site.
  factory Track.build({required Reciter reciter, Moshaf? moshaf, required Surah surah}) {
    final m = moshaf ?? reciter.moshafs.first;
    final base = '${reciter.id}-${surah.id}';
    return Track({
      'id': m.id == reciter.moshafs.first.id ? base : '$base-m${m.id}',
      'surahId': '${surah.id}',
      'number': surah.id,
      'name': surah.name,
      'makkia': surah.makki ? 1 : 0,
      'url': '${m.server}${surahFile(surah.id)}',
      'reciter': {'id': reciter.id, 'name': reciter.name, 'moshaf': m.name, 'moshafId': m.id, 'server': m.server, 'riwayah': m.riwayah},
    });
  }

  final Map<String, dynamic> json;

  late final Map<String, dynamic> _reciter = ((json['reciter'] as Map?) ?? const {}).cast();

  String get id => '${json['id']}';
  int get surah => json['number'] == null ? _int(json['surahId']) : _int(json['number']);
  String get name => '${json['name'] ?? ''}';
  String get url => '${json['url'] ?? ''}';
  int get reciterId => _int(_reciter['id']);
  String get reciterName => '${_reciter['name'] ?? ''}';
  String get moshafName => '${_reciter['moshaf'] ?? ''}';
  int? get moshafId => _reciter['moshafId'] == null ? null : _int(_reciter['moshafId']);
  int get riwayah => _reciter['riwayah'] == null ? hafs : _int(_reciter['riwayah']);

  /// Older saved tracks may carry no server; the address of the recording holds it.
  String get server => _reciter['server'] is String ? _reciter['server'] as String : url.substring(0, url.lastIndexOf('/') + 1);

  @override
  bool operator ==(Object other) => other is Track && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class Verse {
  const Verse({required this.surah, required this.number, required this.text, this.page, this.juz, this.sajdah = false});

  factory Verse.fromJson(Map<String, dynamic> j) => Verse(
    surah: _int(j['surah']),
    number: _int(j['ayah']),
    text: '${j['text']}',
    page: j['page'] == null ? null : _int(j['page']),
    juz: j['juz'] == null ? null : _int(j['juz']),
    sajdah: j['sajdah'] == true || j['sajdah'] is Map || (j['sajdah'] is num && j['sajdah'] != 0),
  );

  final int surah;
  final int number;

  /// Shown exactly as the source sent it.
  final String text;
  final int? page;
  final int? juz;
  final bool sajdah;

  String get key => '$surah:$number';
  Map<String, dynamic> toJson() => {'surah': surah, 'ayah': number, 'text': text, 'page': page, 'juz': juz, 'sajdah': sajdah};
}

/// Every surah with at least one line on the page, in mushaf order.
List<Surah> surahsOnPage(List<Surah> all, int page) => all.where((s) => s.startPage <= page && page <= s.endPage).toList();

/// The surah a reader most likely means: one that begins here, else the one running through.
Surah? mainSurahOnPage(List<Surah> all, int page) {
  final here = surahsOnPage(all, page);
  return here.where((s) => s.startPage == page).firstOrNull ?? here.firstOrNull;
}

/// A stretch of the recording, in milliseconds.
class VerseTime {
  const VerseTime(this.verse, this.start, this.end);
  final int verse;
  final int start;
  final int end;
}

class WordTime {
  const WordTime(this.verse, this.word, this.start, this.end);
  final int verse;
  final int word;
  final int start;
  final int end;
}

/// Verse being recited at [ms]. 0 or less is the opening before verse 1; null is unknown.
int? verseAt(List<VerseTime>? times, int ms) {
  int? current;
  for (final t in times ?? const <VerseTime>[]) {
    if (t.start > ms) break;
    current = t.verse;
  }
  return current;
}

/// Word being recited at [ms], from a list sorted by start. It stays lit until the next one begins.
WordTime? wordAt(List<WordTime>? words, int ms) {
  var low = 0, high = (words?.length ?? 0) - 1;
  WordTime? found;
  while (low <= high) {
    final mid = (low + high) >> 1;
    if (words![mid].start <= ms) {
      found = words[mid];
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return found;
}

/// The recitation's name in mp3quran's current service, which is its folder on the audio server.
String? recitationCode(String? server) => RegExp(r'^https?://[^/]+/audio/([^?#]+?)/?$').firstMatch(server ?? '')?.group(1);

String normalizeServer(String url) => withSlash(url.trim()).replaceFirst(RegExp(r'^https?://(www\.)?'), '');

/// The verse cut at its spaces. Marks that stand alone, such as the one that opens a quarter,
/// belong to no word. Joining the parts with spaces gives back exactly what came in.
List<({String text, int? word})> splitWords(String text) {
  var n = 0;
  final letter = RegExp('[\u0621-\u064a\u0671]');
  return [for (final part in text.split(' ')) (text: part, word: letter.hasMatch(part) ? ++n : null)];
}

int countWords(String text) => splitWords(text).where((w) => w.word != null).length;

List<({int? page, int? juz, List<Verse> verses})> groupByPage(List<Verse> verses) {
  final groups = <({int? page, int? juz, List<Verse> verses})>[];
  for (final v in verses) {
    if (groups.isNotEmpty && groups.last.page == v.page) {
      groups.last.verses.add(v);
    } else {
      groups.add((page: v.page, juz: v.juz, verses: [v]));
    }
  }
  return groups;
}

String latinDigits(String text) => text.replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}');

/// "2:255", "٢:٢٥٥" and "2 255" all point at a verse.
({int surah, int verse})? verseReference(String text) {
  final m = RegExp(r'^(\d{1,3})\s*[:：\s]\s*(\d{1,3})$').firstMatch(latinDigits(text).trim());
  if (m == null) return null;
  final surah = int.parse(m[1]!), verse = int.parse(m[2]!);
  return surah >= 1 && surah <= totalSurahs && verse >= 1 ? (surah: surah, verse: verse) : null;
}

/// Translations arrive with footnote markers in HTML; keep only the sentence.
String plainTranslation(String? html) => (html ?? '')
    .replaceAll(RegExp(r'<sup[^>]*>.*?</sup>'), '')
    .replaceAll(RegExp('<[^>]+>'), '')
    .replaceAll(RegExp(r'\s*\[\d+\]'), '')
    .trim();

String formatTime(num? seconds) {
  if (seconds == null || !seconds.isFinite || seconds < 0) return '0:00';
  final s = seconds.floor(), h = s ~/ 3600, m = (s % 3600) ~/ 60;
  final ss = '${s % 60}'.padLeft(2, '0');
  return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:$ss' : '$m:$ss';
}

enum Repeat { none, playlist, surah }

Track? nextInQueue(List<Track> queue, String? currentId, Repeat repeat) {
  final i = queue.indexWhere((t) => t.id == currentId);
  if (i + 1 < queue.length) return queue[i + 1];
  return repeat == Repeat.playlist ? queue.firstOrNull : null;
}

Track? previousInQueue(List<Track> queue, String? currentId) {
  final i = queue.indexWhere((t) => t.id == currentId);
  return i > 0 ? queue[i - 1] : null;
}

/// With no connection only what is on the device can play, so the queue moves on to the next of those.
Track? nextPlayable(List<Track> queue, String? currentId, Repeat repeat, bool Function(Track) canPlay) {
  var id = currentId;
  for (var i = 0; i < queue.length; i++) {
    final next = nextInQueue(queue, id, repeat);
    if (next == null || next.id == currentId) return null;
    if (canPlay(next)) return next;
    id = next.id;
  }
  return null;
}

List<Track> shuffled(List<Track> queue, Track? current, [Random? random]) {
  final rest = queue.where((t) => t.id != current?.id).toList()..shuffle(random);
  return [?current, ...rest];
}

/// Search that forgives missing diacritics, hamza forms and "Al-" spellings.
String normalizeSearch(String text) => text
    .toLowerCase()
    .replaceAllMapped(RegExp('[àáâãäåāçèéêëēìíîïīñòóôõöōùúûüūýÿḥṣḍṭẓ]'), (m) => _plain[m[0]]!)
    .replaceAll(RegExp('[\u0300-\u036f\u0610-\u061a\u064b-\u065f\u0670\u06d6-\u06ed\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r"['’`\-_.]"), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

final _plain = () {
  final map = <String, String>{};
  const groups = {'a': 'àáâãäåā', 'c': 'ç', 'e': 'èéêëē', 'i': 'ìíîïī', 'n': 'ñ', 'o': 'òóôõöō', 'u': 'ùúûüū', 'y': 'ýÿ', 'h': 'ḥ', 's': 'ṣ', 'd': 'ḍ', 't': 'ṭ', 'z': 'ẓ'};
  groups.forEach((plain, marked) {
    for (final c in marked.split('')) {
      map[c] = plain;
    }
  });
  return map;
}();

bool matches(String needle, Iterable<String?> fields) {
  final n = normalizeSearch(needle);
  if (n.isEmpty) return true;
  final joined = n.replaceAll(' ', '');
  return fields.any((f) {
    final hay = normalizeSearch(f ?? '');
    return hay.contains(n) || hay.replaceAll(' ', '').contains(joined);
  });
}

typedef LoopPlace = ({int index, int pass, int round});

/// Repeating verses: every verse [each] times, then the passage again until [rounds] are done.
LoopPlace? nextStep(LoopPlace at, {required int count, required int each, required int rounds}) {
  if (at.pass < each) return (index: at.index, pass: at.pass + 1, round: at.round);
  if (at.index + 1 < count) return (index: at.index + 1, pass: 1, round: at.round);
  return at.round < rounds ? (index: 0, pass: 1, round: at.round + 1) : null;
}

/// The verses from [from] to [to] as stretches of the recording.
List<VerseTime> segmentsOf(List<VerseTime>? times, int from, int to) =>
    [for (final t in times ?? const <VerseTime>[]) if (t.verse >= from && t.verse <= to && t.end > t.start) t];

class ReciterFilter {
  const ReciterFilter({this.query = '', this.riwayah, this.style, this.complete = false, this.withPhoto = false, this.onDevice = false});
  final String query;
  final int? riwayah;
  final String? style;
  final bool complete;
  final bool withPhoto;
  final bool onDevice;

  bool get isEmpty => query.trim().isEmpty && riwayah == null && style == null && !complete && !withPhoto && !onDevice;

  /// Reciters with at least one recitation that fits every filter at once.
  List<Reciter> apply(List<Reciter> all, {Set<int> photos = const {}, Set<int> downloaded = const {}}) => [
    for (final r in all)
      if (matches(query, [r.name]) &&
          (!withPhoto || photos.contains(r.id)) &&
          (!onDevice || downloaded.contains(r.id)) &&
          r.moshafs.any((m) => (riwayah == null || m.riwayah == riwayah) && (style == null || m.style == style) && (!complete || m.complete)))
        r,
  ];
}
