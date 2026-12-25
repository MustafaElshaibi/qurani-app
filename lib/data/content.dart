import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../domain/quran.dart';
import 'api.dart';
import 'store.dart';

export 'api.dart' show Meanings, Photo, ReciterProfile, Translation, VerseHit;

enum LoadState { loading, ready, failed }

typedef Times = ({List<VerseTime> verses, List<WordTime> words});

/// Everything the app shows that others publish: surahs, reciters, text, meanings, times and photos.
/// What was fetched once is kept on the device and shown at once, with or without a connection.
/// When there is one, the lists are asked for again, so a new reciter needs no app update.
class Content extends ChangeNotifier {
  Content(this.api, this.store);
  final Api api;
  final Store store;

  static const languages = ['ar', 'eng'];
  static const _listAge = Duration(hours: 6);
  static const _textAge = Duration(days: 30);

  final _surahs = <String, List<Surah>>{};
  final _reciters = <String, List<Reciter>>{};
  Map<int, ReciterProfile> profiles = const {};
  List<Translation> _translations = const [];

  /// The translations on offer. One an administrator hides leaves the list, also with no connection
  /// once the app has heard of it, and the person's own choice stays saved in case it returns.
  List<Translation> get translations => _hidden.isEmpty ? _translations : [for (final x in _translations) if (!_hidden.contains(x.reading)) x];
  Set<String> _hidden = const {};
  bool isHidden(String reading) => _hidden.contains(reading);

  /// What stands under each verse for someone who chose [reading].
  String offered(String reading, {required bool arabic}) => Reading.offered(reading, arabic: arabic, hidden: _hidden);

  LoadState state = LoadState.loading;

  List<Surah> surahs(String lang) => _surahs[lang] ?? const [];
  List<Reciter> reciters(String lang) => _visible(_reciters[lang] ?? const []);
  Surah? surah(String lang, int id) => id >= 1 && id <= surahs(lang).length ? surahs(lang)[id - 1] : null;
  Reciter? reciter(String lang, int id) => (_reciters[lang] ?? const []).where((r) => r.id == id).firstOrNull;
  bool get hasLists => languages.every((l) => surahs(l).isNotEmpty && (_reciters[l] ?? const []).isNotEmpty);

  List<Reciter> _visible(List<Reciter> all) => profiles.values.any((p) => p.hidden) ? all.where((r) => !(profiles[r.id]?.hidden ?? false)).toList() : all;

  // Lists -------------------------------------------------------------------------------------------

  /// Shows what the device already has. Quick, and needs no connection.
  void open() {
    for (final lang in languages) {
      _readSurahs(lang, store.read('content/suwar-$lang.json'));
      _readReciters(lang, store.read('content/reciters-$lang.json'));
    }
    _readProfiles(store.read('content/profiles.json'));
    _readTranslations(store.read('content/translations.json'));
    if (store.read(_hiddenFile) case final List<dynamic> kept) _hidden = {for (final r in kept) '$r'};
    if (hasLists) state = LoadState.ready;
  }

  void _readSurahs(String lang, Object? raw) {
    final rows = _rows(raw);
    if (rows.length != totalSurahs) return;
    final list = [for (final j in rows) Surah.fromJson(j)]..sort((a, b) => a.id - b.id);
    if (lang == 'ar') {
      _surahs['ar'] = list;
      final other = _surahs['eng'];
      if (other != null) _surahs['eng'] = [for (final s in other) _withArabic(s, list[s.id - 1].name)];
    } else {
      final arabic = _surahs['ar'];
      _surahs[lang] = arabic == null ? list : [for (final s in list) _withArabic(s, arabic[s.id - 1].name)];
    }
  }

  Surah _withArabic(Surah s, String arabic) => Surah(id: s.id, name: s.name, arabic: arabic, startPage: s.startPage, endPage: s.endPage, makki: s.makki);

  void _readReciters(String lang, Object? raw) {
    final list = [for (final j in _rows(raw)) Reciter.fromJson(j)].where((r) => r.moshafs.any((m) => m.surahs.isNotEmpty)).toList();
    if (list.isNotEmpty) _reciters[lang] = list;
  }

  void _readProfiles(Object? raw) {
    if (raw is List) profiles = {for (final p in _rows(raw).map(api.profile)) p.id: p};
  }

  void _readTranslations(Object? raw) {
    _translations = [
      for (final x in _rows(raw))
        (
          reading: 'tr:${x['id']}',
          nameAr: _first([x['name_ar'], x['name_en']]),
          nameEn: _first([x['name_en'], x['name_ar']]),
          language: '${x['language']}',
          languageAr: _first([x['language_name_native'], x['language_name']]),
          languageEn: _first([x['language_name'], x['language_name_native']]),
        ),
    ];
  }

  static const _hiddenFile = 'content/hidden-translations.json';

  /// Asked for every time, because it is short and a choice made on the website should show soon.
  Future<void> _refreshHidden() async {
    final now = await api.hiddenTranslations();
    if (setEquals(_hidden, now.toSet())) return;
    _hidden = now.toSet();
    notifyListeners();
    await store.write(_hiddenFile, now);
  }

  Future<bool>? _refreshing;

  /// Asks the services for their latest lists, unless that was done a short while ago.
  Future<bool> refresh({bool force = false}) => _refreshing ??= _refresh(force).whenComplete(() => _refreshing = null);

  Future<bool> _refresh(bool force) async {
    if (!hasLists && state != LoadState.loading) {
      state = LoadState.loading;
      notifyListeners();
    }
    // The photos and the translations are extras: the app works without them.
    final extras = Future.wait([
      _list('content/profiles.json', api.reciterProfiles, _readProfiles, force).catchError((_) => false),
      _list('content/translations.json', api.translations, _readTranslations, force).catchError((_) => false),
      _refreshHidden().catchError((Object _) {}),
    ]);
    var ok = true;
    try {
      await Future.wait([
        for (final lang in languages) ...[
          _list('content/suwar-$lang.json', () => api.suwar(lang), (raw) => _readSurahs(lang, raw), force),
          _list('content/reciters-$lang.json', () => api.reciters(lang), (raw) => _readReciters(lang, raw), force),
        ],
      ]);
    } on ApiException {
      ok = false;
    }
    state = hasLists ? LoadState.ready : LoadState.failed;
    notifyListeners();
    await extras;
    notifyListeners();
    return ok;
  }

  Future<bool> _list(String name, Future<Object?> Function() ask, void Function(Object?) use, bool force) async {
    final at = store.changedAt(name);
    if (!force && at != null && DateTime.now().difference(at) < _listAge) return true;
    final raw = await ask();
    if (_rows(raw).isEmpty) return false; // an empty list is a mistake somewhere: keep the one we have
    use(raw);
    await store.write(name, raw);
    return true;
  }

  // Text ----------------------------------------------------------------------------------------------

  final _verses = <int, List<Verse>>{};
  final _asked = <String, Future<Object?>>{};

  Future<T> _once<T>(String key, Future<T> Function() run) => (_asked[key] ??= run().whenComplete(() {
    _asked.remove(key); // in a block: handing back the future itself would make it wait for itself
  })) as Future<T>;

  String _textName(int surah) => 'content/text/$surah.json';
  bool hasText(int surah) => store.has(_textName(surah));
  int get textsKept => [for (var s = 1; s <= totalSurahs; s++) if (hasText(s)) s].length;

  List<Verse>? versesNow(int surah) => _verses[surah];

  /// The surah's text: from the device when it is there, else from the source, and then kept.
  Future<List<Verse>> verses(int surah) async {
    final now = _verses[surah];
    if (now != null) return now;
    final kept = _whole([for (final j in _rows(await store.load(_textName(surah)))) Verse.fromJson(j)]);
    if (kept == null) return _once('text-$surah', () => _fetchVerses(surah));
    _verses[surah] = kept;
    final at = store.changedAt(_textName(surah));
    if (kept.first.page == null || at == null || DateTime.now().difference(at) > _textAge) {
      // The source keeps correcting small things, so a copy is renewed now and then.
      unawaited(_once('text-$surah', () => _fetchVerses(surah)).then<void>((_) {}, onError: (_) {}));
    }
    return kept;
  }

  /// All verses from the first to the last, or nothing: a text with a gap is never shown.
  List<Verse>? _whole(List<Verse> list) {
    if (list.isEmpty) return null;
    for (var i = 0; i < list.length; i++) {
      if (list[i].number != i + 1 || list[i].text.trim().isEmpty) return null;
    }
    return list;
  }

  Future<List<Verse>> _fetchVerses(int surah) async {
    final list = _whole(await api.verses(surah));
    if (list == null) throw const ApiException(502);
    if (list.first.page == null && (_verses[surah]?.first.page != null)) return _verses[surah]!;
    _verses[surah] = list;
    await store.write(_textName(surah), [for (final v in list) v.toJson()]);
    return list;
  }

  /// Brings the text of every surah onto the device, a few at a time, so reading never needs a
  /// connection again. Stops quietly when the connection goes and carries on another time.
  Future<bool> keepAllText({void Function()? onStep}) => _once('all-text', () async {
    final missing = [for (var s = 1; s <= totalSurahs; s++) if (!hasText(s)) s];
    Future<void> worker() async {
      while (missing.isNotEmpty) {
        final surah = missing.removeAt(0);
        await _once('text-$surah', () => _fetchVerses(surah));
        onStep?.call();
      }
    }

    try {
      await Future.wait([worker(), worker(), worker()]);
      return true;
    } on ApiException {
      missing.clear();
      return false;
    }
  });

  final _meanings = <String, Meanings>{};
  String _meaningName(int surah, String reading) => 'content/meanings/${reading.replaceAll(':', '-')}/$surah.json';
  bool hasMeanings(int surah, String reading) => reading == Reading.none || store.has(_meaningName(surah, reading));

  Future<Meanings> meanings(int surah, String reading) async {
    final key = '$reading/$surah';
    final now = _meanings[key];
    if (now != null) return now;
    final kept = await store.load(_meaningName(surah, reading));
    if (kept is Map) {
      return _meanings[key] = (
        texts: {for (final e in (kept['texts'] as Map).entries) int.parse('${e.key}'): '${e.value}'},
        language: '${kept['language']}',
        rtl: kept['rtl'] == true,
        nameAr: '${kept['nameAr']}',
        nameEn: '${kept['nameEn']}',
        source: '${kept['source']}',
      );
    }
    return _once('meaning-$key', () async {
      final m = await api.meanings(surah, (await verses(surah)).length, reading);
      if (m.texts.values.every((t) => t.isEmpty)) throw const ApiException(502);
      _meanings[key] = m;
      await store.write(_meaningName(surah, reading), {
        'texts': {for (final e in m.texts.entries) '${e.key}': e.value},
        'language': m.language,
        'rtl': m.rtl,
        'nameAr': m.nameAr,
        'nameEn': m.nameEn,
        'source': m.source,
      });
      return m;
    });
  }

  // Times ---------------------------------------------------------------------------------------------

  final _times = <String, Times?>{};
  String _timesName(Track t) => 'content/times/${normalizeServer(t.server).replaceAll(RegExp('[^A-Za-z0-9_-]+'), '_')}/${t.surah}.json';

  /// When each verse, and where known each word, is recited. The text shown is Hafs, so a
  /// recitation in another riwayah is never matched to it.
  Future<Times?> times(Track track) async {
    if (track.riwayah != hafs) return null;
    if (_times.containsKey(track.id)) return _times[track.id];
    final name = _timesName(track);
    final kept = await store.load(name);
    if (kept is Map) {
      return _times[track.id] = _orNone((
        verses: [for (final v in kept['v'] as List) VerseTime(v[0] as int, v[1] as int, v[2] as int)],
        words: [for (final w in kept['w'] as List) WordTime(w[0] as int, w[1] as int, w[2] as int, w[3] as int)],
      ));
    }
    return _once('times-${track.id}', () async {
      final t = await _fetchTimes(track);
      await store.write(name, {
        'v': [for (final v in t.verses) [v.verse, v.start, v.end]],
        'w': [for (final w in t.words) [w.verse, w.word, w.start, w.end]],
      });
      return _times[track.id] = _orNone(t);
    });
  }

  Times? _orNone(Times t) => t.verses.isEmpty ? null : t;

  /// An answer of "none" is an answer and is kept. No answer at all is an error, so it is asked again.
  Future<Times> _fetchTimes(Track track) async {
    final code = recitationCode(track.server);
    if (code != null) {
      final verses = await _orEmpty(api.verseTimes(code, track.surah));
      if (verses.isNotEmpty) return (verses: verses, words: await _orEmpty(api.wordTimes(code, track.surah)));
    }
    final reads = _rows(store.read('content/reads.json') ?? await _saveReads());
    final read = reads.where((r) => normalizeServer('${r['folder_url']}') == normalizeServer(track.server)).firstOrNull;
    if (read == null) return (verses: const <VerseTime>[], words: const <WordTime>[]);
    return (verses: await _orEmpty(api.oldVerseTimes((read['id'] as num).toInt(), track.surah)), words: const <WordTime>[]);
  }

  Future<Object?> _saveReads() async {
    final reads = await api.timingReads();
    await store.write('content/reads.json', reads);
    return reads;
  }

  Future<List<T>> _orEmpty<T>(Future<List<T>> ask) async {
    try {
      return await ask;
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 422) return const [];
      rethrow;
    }
  }

  // Photos --------------------------------------------------------------------------------------------

  final _photoFailed = <String>{};
  String _photoName(Photo p) => 'content/photos/${p.url.split('/').last}';

  Photo? photoOf(int reciter) => profiles[reciter]?.photo;
  File? photoFile(Photo p) => store.has(_photoName(p)) ? store.file(_photoName(p)) : null;

  Future<File?> fetchPhoto(Photo p) async {
    final there = photoFile(p);
    if (there != null || _photoFailed.contains(p.url)) return there;
    try {
      await _once('photo-${p.url}', () async => store.writeBytes(_photoName(p), await api.bytes(p.url)));
      return photoFile(p);
    } on ApiException catch (e) {
      if (!e.offline) _photoFailed.add(p.url);
      return null;
    }
  }

  /// Brings along what a downloaded surah needs to be read and followed with no connection.
  Future<void> keepFor(Track track, String reading) async {
    Future<void> quietly(Future<Object?> work) => work.then<void>((_) {}, onError: (_) {});
    final photo = photoOf(track.reciterId);
    await quietly(verses(track.surah));
    await Future.wait([
      if (reading != Reading.none) quietly(meanings(track.surah, reading)),
      quietly(verses(fatihah)), // its first verse opens the other surahs
      quietly(times(track)),
      if (photo != null) quietly(fetchPhoto(photo)),
    ]);
  }

  bool isKept(Track track, String reading) => hasText(track.surah) && hasMeanings(track.surah, reading) && (track.riwayah != hafs || store.has(_timesName(track)));
}

List<Map<String, dynamic>> _rows(Object? raw) => raw is List ? [for (final x in raw) if (x is Map) x.cast<String, dynamic>()] : const [];
String _first(List<Object?> options) => options.map((o) => '${o ?? ''}').firstWhere((s) => s.isNotEmpty, orElse: () => '');
