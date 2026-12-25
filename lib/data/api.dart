import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../domain/quran.dart';

/// Why a request brought nothing back.
class ApiException implements Exception {
  const ApiException(this.status);

  /// The answer's status, or null when no answer arrived.
  final int? status;
  bool get offline => status == null;
  @override
  String toString() => 'ApiException(${status ?? 'no connection'})';
}

typedef Photo = ({String url, String focus, String author, String license, String? licenseUrl, String source});
typedef ReciterProfile = ({int id, Photo? photo, int? featured, bool hidden});
typedef Meanings = ({Map<int, String> texts, String language, bool rtl, String nameAr, String nameEn, String source});
typedef Translation = ({String reading, String nameAr, String nameEn, String language, String languageAr, String languageEn});
typedef VerseHit = ({Verse verse, String meaning});

/// The public services the app reads. No keys, except the database's publishable one.
class Api {
  Api(this.config, [http.Client? client]) : _client = client ?? http.Client();
  final AppConfig config;
  final http.Client _client;

  static const _timeout = Duration(seconds: 20);

  /// Phones lose the network for a moment all the time, so a request that never arrived, or that
  /// the server failed on, is sent once more. An answer such as "not found" is final.
  Future<dynamic> getJson(String url, {Map<String, String>? headers}) async {
    for (var attempt = 0; ; attempt++) {
      int? status;
      try {
        final r = await _client.get(Uri.parse(url), headers: headers).timeout(_timeout);
        if (r.statusCode == 200) return jsonDecode(utf8.decode(r.bodyBytes));
        status = r.statusCode;
        if (status < 500 && status != 429) throw ApiException(status);
      } on ApiException {
        rethrow;
      } on FormatException {
        status = 502; // a hotel's sign-in page and the like
      } on TimeoutException {
        status = null;
      } on IOException {
        status = null;
      } on http.ClientException {
        status = null;
      }
      if (attempt == 1) throw ApiException(status);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  // mp3quran.net ---------------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> reciters(String lang) async => _list((await getJson('${config.mp3quran}/reciters?language=$lang'))['reciters']);
  Future<List<Map<String, dynamic>>> suwar(String lang) async => _list((await getJson('${config.mp3quran}/suwar?language=$lang'))['suwar']);

  Future<List<Map<String, dynamic>>> timingReads() async => _list(await getJson('${config.mp3quran}/ayat_timing/reads'));

  Future<List<VerseTime>> verseTimes(String code, int surah) async {
    final r = await getJson('${config.timings}/recitations/${_path(code)}/surahs/$surah/ayah-timings');
    return [for (final a in r['data']['ayahs'] as List) VerseTime(_n(a[0]), _n(a[1]), _n(a[2]))];
  }

  Future<List<WordTime>> wordTimes(String code, int surah) async {
    final r = await getJson('${config.timings}/recitations/${_path(code)}/surahs/$surah/word-timings');
    return [for (final w in r['data']['words'] as List) WordTime(_n(w[0]), _n(w[1]), _n(w[2]), _n(w[3]))]..sort((a, b) => a.start - b.start);
  }

  /// The older timing service, for recitations the current one has no times for.
  Future<List<VerseTime>> oldVerseTimes(int read, int surah) async {
    final r = await getJson('${config.mp3quran}/ayat_timing?surah=$surah&read=$read');
    return [for (final t in _list(r)) VerseTime(_n(t['ayah']), _n(t['start_time']), _n(t['end_time']))];
  }

  /// Every recitation is kept on a second server too. Asked for only when the first one fails.
  Future<String?> spareAddress(Track track) async {
    final code = recitationCode(track.server);
    if (code == null) return null;
    try {
      final r = await getJson('${config.timings}/recitations/${_path(code)}');
      final base = r['data']?['audio']?['base'];
      return base is String ? '$base${surahFile(track.surah)}' : null;
    } on ApiException {
      return null;
    }
  }

  /// How big the recording is, in bytes, or null when the server doesn't say.
  Future<int?> sizeOf(String url) async {
    try {
      final r = await _client.head(Uri.parse(url)).timeout(_timeout);
      return r.statusCode == 200 ? int.tryParse(r.headers['content-length'] ?? '') : null;
    } on Exception {
      return null;
    }
  }

  Future<({String? makkah, String? madinah})> liveStreams() async {
    final urls = [for (final s in _list((await getJson('${config.mp3quran}/live-tv?language=eng'))['livetv'])) '${s['url']}'];
    return (makkah: urls.where((u) => u.contains('quran')).firstOrNull, madinah: urls.where((u) => u.contains('sunnah')).firstOrNull);
  }

  // Quranpedia ------------------------------------------------------------------------------------

  /// If Quranpedia is out of reach, mp3quran.net has the same text without page numbers.
  Future<List<Verse>> verses(int surah) async {
    try {
      final rows = _list((await getJson('${config.quranpedia}/surahs/$surah/ayahs'))['data']);
      if (rows.isNotEmpty) return [for (final v in rows) Verse.fromJson(v)];
    } on ApiException {
      // Try the other one.
    }
    final r = await getJson('${config.timings}/surahs/$surah/text');
    return [
      for (final a in r['data']['ayahs'] as List) Verse(surah: surah, number: _n(a[0]), text: [for (final w in a[1] as List) '${w[1]}'].join(' ')),
    ];
  }

  static const _tafsirBatch = 50; // the most verses one tafsir request may ask for

  /// What each verse means: a translation, or a short tafsir. [reading] is like "tr:1947".
  Future<Meanings> meanings(int surah, int count, String reading) async {
    final [kind, id] = reading.split(':');
    final field = kind == 'taf' ? 'tafsirs' : 'translations';
    final url = '${config.quranpedia}/surahs/$surah/ayahs?$field=$id';
    final parts = await Future.wait([
      if (kind == 'taf')
        for (var from = 1; from <= count; from += _tafsirBatch) getJson('$url&from=$from&to=${from + _tafsirBatch - 1 < count ? from + _tafsirBatch - 1 : count}')
      else
        getJson(url),
    ]);
    final about = _list(parts.first['meta']?[field]).firstOrNull ?? const {};
    return (
      texts: {
        for (final p in parts)
          for (final v in _list(p['data'])) _n(v['ayah']): plainTranslation(_list(v[field]).firstOrNull?['text'] as String?),
      },
      language: '${about['language'] ?? 'en'}',
      rtl: about['direction'] == 'rtl',
      nameAr: '${about['name_ar'] ?? about['name_en'] ?? ''}',
      nameEn: '${about['name_en'] ?? about['name_ar'] ?? ''}',
      // QuranEnc.com asks apps to name the version of a translation too.
      source: switch (about['source']) { final Map<dynamic, dynamic> s => [s['name'], ?s['version']].join(' '), _ => 'Quranpedia' },
    );
  }

  Future<List<Map<String, dynamic>>> translations() async => _list((await getJson('${config.quranpedia}/translations'))['data']);

  Future<List<VerseHit>> search(String q) async {
    final id = Reading.saheeh.split(':')[1];
    final r = await getJson('${config.quranpedia}/search?q=${Uri.encodeQueryComponent(q)}&translation=$id&per_page=8');
    return [for (final v in _list(r['data'])) (verse: Verse.fromJson(v), meaning: plainTranslation(_list(v['translations']).firstOrNull?['text'] as String?))];
  }

  // The site's own database -------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> reciterProfiles() async => !config.accountsEnabled
      ? const []
      : _list(
          await getJson(
            '${config.supabaseUrl}/rest/v1/reciter_profiles?select=reciter_id,photo_path,photo_focus,photo_author,photo_license,photo_license_url,photo_source,featured,hidden',
            headers: {'apikey': config.supabaseKey},
          ),
        );

  /// The translations an administrator has hidden on the website.
  Future<List<String>> hiddenTranslations() async => !config.accountsEnabled
      ? const []
      : [
          for (final r in _list(
            await getJson('${config.supabaseUrl}/rest/v1/translation_settings?select=translation_id&hidden=is.true', headers: {'apikey': config.supabaseKey}),
          ))
            'tr:${_n(r['translation_id'])}',
        ];

  ReciterProfile profile(Map<String, dynamic> r) => (
    id: _n(r['reciter_id']),
    photo: r['photo_path'] == null
        ? null
        : (
            url: '${config.supabaseUrl}/storage/v1/object/public/reciters/${r['photo_path']}',
            focus: '${r['photo_focus'] ?? '50% 20%'}',
            author: '${r['photo_author'] ?? ''}',
            license: '${r['photo_license'] ?? ''}',
            licenseUrl: r['photo_license_url'] as String?,
            source: '${r['photo_source'] ?? ''}',
          ),
    featured: r['featured'] == null ? null : _n(r['featured']),
    hidden: r['hidden'] == true,
  );

  Future<List<int>> bytes(String url) async {
    try {
      final r = await _client.get(Uri.parse(url)).timeout(_timeout);
      if (r.statusCode == 200) return r.bodyBytes;
      throw ApiException(r.statusCode);
    } on ApiException {
      rethrow;
    } on Exception {
      throw const ApiException(null);
    }
  }

  void close() => _client.close();
}

int _n(Object? v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
String _path(String code) => Uri.encodeComponent(code);
List<Map<String, dynamic>> _list(Object? v) => v is List ? [for (final x in v) (x as Map).cast<String, dynamic>()] : const [];
