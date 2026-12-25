import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef Answer = ({int status, String type, List<int> body});

/// Answers like mp3quran.net, Quranpedia and Supabase do, in the shapes they really use, so the
/// app can be tested without them. The recordings are a quiet tone, never a real recitation.
class StandIn {
  StandIn({String folder = 'test/fixtures', this.base = 'http://stand.in'})
    : _quran = (jsonDecode(File('$folder/quran.json').readAsStringSync()) as List).cast<Map<String, dynamic>>(),
      tone = File('$folder/tone.mp3').readAsBytesSync();

  final String base;
  final List<Map<String, dynamic>> _quran;
  final Uint8List tone;
  static const toneLength = 40000; // ms

  /// What was asked, as "GET /path?query".
  final asked = <String>[];

  /// Paths that contain any of these answer 404, 500 or a sign-in page.
  final gone = <String>{}, broken = <String>{}, captive = <String>{};

  /// Translations hidden on the website's admin page.
  final hidden = <int>{};
  int extraReciters = 0;

  /// Reciters without a name of their own, so that the counts are as large as in the real service.
  bool realCounts = false;

  http.Client get client => MockClient((r) async {
    final a = answer(r.method, r.url, r.headers, r.bodyBytes);
    return http.Response.bytes(r.method == 'HEAD' ? const [] : a.body, a.status, headers: {'content-type': a.type, 'content-length': '${a.body.length}'});
  });

  static const _people = [
    (102, 'Maher Al Meaqli', 'ماهر المعيقلي', 'M', 'م', 'maher'),
    (5, 'Ahmad Al-Ajmy', 'أحمد بن علي العجمي', 'A', 'أ', 'ajm'),
    (51, 'Abdulbasit Abdulsamad', 'عبدالباسط عبدالصمد', 'A', 'ع', 'basit'),
    (54, 'Abdulrahman Alsudaes', 'عبدالرحمن السديس', 'A', 'ع', 'sds'),
    (74, 'Ali Alhuthaifi', 'علي بن عبدالرحمن الحذيفي', 'A', 'ع', 'hthfi'),
    (89, 'Idrees Abkr', 'إدريس أبكر', 'I', 'إ', 'abkr'),
    (92, 'Yasser Al-Dosari', 'ياسر الدوسري', 'Y', 'ي', 'yasser'),
    (112, 'Mohammed Siddiq Al-Minshawi', 'محمد صديق المنشاوي', 'M', 'م', 'minsh'),
    (118, 'Mahmoud Khalil Al-Hussary', 'محمود خليل الحصري', 'M', 'م', 'husr'),
    (123, 'Mishary Alafasi', 'مشاري العفاسي', 'M', 'م', 'afs'),
    (30, 'Saad Al-Ghamdi', 'سعد الغامدي', 'S', 'س', 's_gmd'),
    (31, 'Saud Al-Shuraim', 'سعود الشريم', 'S', 'س', 'shur'),
  ];

  List<Map<String, dynamic>> _reciters(bool ar) => [
    for (final (id, en, name, letter, harf, code) in _people)
      {
        'id': id,
        'name': ar ? name : en,
        'letter': ar ? harf : letter,
        'date': '2024-01-01T00:00:00.000000Z',
        'moshaf': [
          _moshaf(id * 10, ar ? 'حفص عن عاصم - مرتل' : 'Rewayat Hafs A\'n Assem - Murattal', code, 1, 11),
          if (id == 51) _moshaf(512, ar ? 'المصحف المجود - المصحف المجود' : 'Almusshaf Al Mojawwad - Almusshaf Al Mojawwad', 'basit_mjwd', 1, 222),
          if (id == 118) _moshaf(1182, ar ? 'ورش عن نافع - مرتل' : 'Rewayat Warsh A\'n Nafi\' - Murattal', 'husr/warsh', 2, 21),
          if (id == 89) _moshaf(892, ar ? 'قصار السور - مرتل' : 'Rewayat Hafs A\'n Assem - Murattal (short)', 'abkr/short', 1, 11, from: 78),
        ],
      },
    for (var i = 0; i < extraReciters; i++) {'id': 900 + i, 'name': ar ? 'قارئ جديد ${i + 1}' : 'New reciter ${i + 1}', 'letter': ar ? 'ق' : 'N', 'moshaf': [_moshaf(9000 + i, 'Rewayat Hafs A\'n Assem - Murattal', 'new$i', 1, 11)]},
    // On December 24, 2026: 246 reciters with 28,875 recordings, 219 of them with Al-Mulk.
    if (realCounts)
      for (var i = 0; i < 234; i++)
        {
          'id': 2000 + i,
          'name': ar ? 'ي ${i + 1}' : 'Z ${i + 1}',
          'letter': ar ? 'ي' : 'Z',
          'moshaf': [
            _moshaf(20000 + i, 'Murattal', 'more$i', 1, 11, to: i < 207 ? 114 : (i < 209 ? 5 : 4)),
            if (i < 31) _moshaf(30000 + i, 'Mojawwad', 'again$i', 1, 222),
          ],
        },
  ];

  Map<String, dynamic> _moshaf(int id, String name, String code, int rewaya, int type, {int from = 1, int to = 114}) => {
    'id': id,
    'name': name,
    'server': '$base/audio/$code/',
    'surah_total': to + 1 - from,
    'moshaf_type': type,
    'surah_list': [for (var s = from; s <= to; s++) s].join(','),
    'rewaya_id': rewaya,
  };

  // The account --------------------------------------------------------------------------------------

  final users = <String, ({String id, String password, String name})>{'reader@example.com': (id: '00000000-0000-4000-8000-000000000001', password: 'Correct-Horse1', name: 'Reader')};
  final tables = <String, List<Map<String, dynamic>>>{};
  static const _keys = {
    'favorites': ['track_id'],
    'playlists': ['id'],
    'playlist_tracks': ['playlist_id', 'track_id'],
    'listening': ['track_id'],
    'verse_notes': ['verse'],
    'memorization': ['surah'],
    'khatmas': <String>[],
    'reading_days': ['day'],
    'user_settings': <String>[],
  };

  Map<String, dynamic> _session(String email) {
    final u = users[email]!, now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    return {
      'access_token': '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': u.id, 'email': email, 'exp': now + 3600, 'role': 'authenticated'})}.c2ln',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': now + 3600,
      'refresh_token': 'r-${u.id}',
      'user': _user(email),
    };
  }

  Map<String, dynamic> _user(String email) => {
    'id': users[email]!.id,
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': email,
    'app_metadata': <String, dynamic>{},
    'user_metadata': {'full_name': users[email]!.name},
    'created_at': '2026-12-01T10:00:00Z',
  };

  String? _who(Map<String, String> headers) {
    final h = headers.map((k, v) => MapEntry(k.toLowerCase(), v))['authorization'] ?? '';
    final parts = h.replaceFirst('Bearer ', '').split('.');
    if (parts.length != 3) return null;
    return '${jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))))['email']}';
  }

  Answer _auth(String method, String path, Uri url, Map<String, String> headers, dynamic body) {
    Answer no(int status, String code) => _json({'code': status, 'error_code': code, 'msg': code}, status: status);
    switch (path) {
      case '/auth/v1/token':
        if (url.queryParameters['grant_type'] == 'refresh_token') {
          final email = users.entries.where((e) => 'r-${e.value.id}' == body['refresh_token']).firstOrNull?.key;
          return email == null ? no(400, 'refresh_token_not_found') : _json(_session(email));
        }
        return users[body['email']]?.password == body['password'] ? _json(_session('${body['email']}')) : no(400, 'invalid_credentials');
      case '/auth/v1/signup':
        return users.containsKey(body['email']) ? no(422, 'user_already_exists') : _json({'id': '00000000-0000-4000-8000-000000000009', 'aud': 'authenticated', 'email': body['email'], 'app_metadata': <String, dynamic>{}, 'user_metadata': body['data'], 'created_at': '2026-12-01T10:00:00Z', 'identities': []});
      case '/auth/v1/user':
        final email = _who(headers);
        if (email == null) return no(401, 'no_authorization');
        final u = users[email]!;
        if (method == 'PUT' && body['password'] != null) {
          if (body['password'] == u.password) return no(422, 'same_password');
          users[email] = (id: u.id, password: '${body['password']}', name: u.name);
        }
        return _json(_user(email));
      case '/auth/v1/logout':
        return (status: 204, type: 'application/json', body: const []);
      default:
        return _json(<String, dynamic>{});
    }
  }

  Answer _rest(String method, String table, Uri url, Map<String, String> headers, dynamic body) {
    final q = url.queryParameters;
    if (table == 'reciter_profiles') {
      return _json([
        {'reciter_id': 118, 'photo_path': '118.png', 'photo_focus': '50% 20%', 'photo_author': 'Example Author', 'photo_license': 'CC BY-SA 4.0', 'photo_license_url': 'https://creativecommons.org/licenses/by-sa/4.0/', 'photo_source': 'https://commons.wikimedia.org/', 'featured': 3, 'hidden': false},
        {'reciter_id': 102, 'photo_path': null, 'photo_focus': null, 'photo_author': null, 'photo_license': null, 'photo_license_url': null, 'photo_source': null, 'featured': 1, 'hidden': false},
        {'reciter_id': 51, 'photo_path': null, 'photo_focus': null, 'photo_author': null, 'photo_license': null, 'photo_license_url': null, 'photo_source': null, 'featured': 2, 'hidden': false},
      ]);
    }
    if (table == 'translation_settings') return _json([for (final id in hidden) {'translation_id': id}]);
    final email = _who(headers);
    if (email == null) return _json([]);
    final me = users[email]!;
    if (table == 'profiles') {
      if (method == 'PATCH') {
        users[email] = (id: me.id, password: me.password, name: '${body['display_name'] ?? me.name}');
        return (status: 204, type: 'application/json', body: const []);
      }
      final row = {'display_name': me.name, 'avatar_path': null};
      return _json('${headers['Accept'] ?? headers['accept']}'.contains('object') ? row : [row]);
    }
    final rows = tables[table] ??= [], keys = _keys[table]!;
    switch (method) {
      case 'POST':
        for (final r in (body is List ? body : [body]).cast<Map<String, dynamic>>()) {
          if (r['user_id'] != me.id) return _json({'code': '42501', 'message': 'row-level security'}, status: 403);
          rows
            ..removeWhere((x) => x['user_id'] == me.id && keys.every((k) => x[k] == r[k]))
            ..add(r);
        }
        return (status: 201, type: 'application/json', body: const []);
      case 'DELETE':
        rows.removeWhere(
          (x) => x['user_id'] == me.id && q.entries.every((f) {
            final v = f.value, has = '${x[f.key]}';
            if (v.startsWith('eq.')) return has == v.substring(3);
            return v.startsWith('in.') && v.substring(4, v.length - 1).split(',').map((s) => s.replaceAll('"', '')).contains(has);
          }),
        );
        return (status: 204, type: 'application/json', body: const []);
      default:
        final mine = [for (final r in rows) if (r['user_id'] == me.id) r];
        return _json(int.parse(q['offset'] ?? '0') > 0 ? const <dynamic>[] : mine);
    }
  }

  // Everything ---------------------------------------------------------------------------------------

  Answer _json(Object? v, {int status = 200}) => (status: status, type: 'application/json; charset=utf-8', body: utf8.encode(jsonEncode(v)));

  Answer answer(String method, Uri url, Map<String, String> headers, List<int> bytes) {
    final path = url.path, q = url.queryParameters;
    asked.add('$method $path${url.hasQuery ? '?${url.query}' : ''}');
    if (gone.any(path.contains)) return _json({'error': 'not found'}, status: 404);
    if (broken.any(path.contains)) return _json({'error': 'down'}, status: 500);
    if (captive.any(path.contains)) return (status: 200, type: 'text/html', body: utf8.encode('<!doctype html><title>Sign in to Hotel Wi-Fi</title>${' ' * 500}'));
    if (path.startsWith('/auth/')) return _auth(method, path, url, headers, bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes)));
    if (path.startsWith('/rest/v1/')) return _rest(method, path.substring(9), url, headers, bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes)));
    if (path.startsWith('/functions/v1/delete-account')) {
      users.remove(_who(headers));
      return _json({'deleted': true});
    }
    if (path.startsWith('/audio/') || path.startsWith('/spare/')) return (status: 200, type: 'audio/mpeg', body: tone);
    if (path.startsWith('/storage/')) return (status: 200, type: 'image/png', body: base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAFElEQVR4nGPkt8pggAEmBiSAmwMAIz0AuYMoE7QAAAAASUVORK5CYII='));
    final ar = q['language'] == 'ar';
    if (path.endsWith('/reciters')) return _json({'reciters': _reciters(ar)});
    if (path.endsWith('/suwar')) {
      return _json({'suwar': [for (final s in _quran) {'id': s['id'], 'name': ar ? s['ar'] : s['en'], 'start_page': s['start'], 'end_page': s['end'], 'makkia': s['makki'], 'type': 0}]});
    }
    if (path.endsWith('/live-tv')) return _json({'livetv': [{'id': 1, 'name': 'Quran', 'url': '$base/live/quran.m3u8'}, {'id': 2, 'name': 'Sunnah', 'url': '$base/live/sunnah.m3u8'}]});
    if (path.endsWith('/ayat_timing/reads')) return _json([]);
    if (path.startsWith('/v4/')) return _v4(path);
    if (path.startsWith('/v2/')) return _v2(path, q);
    return _json({'error': 'unknown'}, status: 404);
  }

  Answer _v4(String path) {
    final m = RegExp(r'^/v4/recitations/([^/]+)(?:/surahs/(\d+)/(ayah|word)-timings)?$').firstMatch(path);
    if (m == null) {
      final s = RegExp(r'^/v4/surahs/(\d+)/text$').firstMatch(path);
      if (s == null) return _json({'error': 'unknown'}, status: 404);
      final verses = _quran[int.parse(s[1]!) - 1]['verses'] as List;
      return _json({'data': {'ayahs': [for (final (i, v) in verses.indexed) [i + 1, [for (final (n, w) in '${v[0]}'.split(' ').indexed) [n + 1, w]]]]}});
    }
    if (m[2] == null) return _json({'data': {'audio': {'base': '$base/spare/${m[1]}/'}}});
    final verses = _quran[int.parse(m[2]!) - 1]['verses'] as List;
    // An opening of 2 seconds, then the verses share the rest of the tone.
    final each = (toneLength - 2000) ~/ verses.length;
    if (m[3] == 'ayah') return _json({'data': {'ayahs': [[0, 0, 2000], for (var i = 0; i < verses.length; i++) [i + 1, 2000 + i * each, 2000 + (i + 1) * each]]}});
    return _json({
      'data': {
        'words': [
          for (final (i, v) in verses.indexed)
            ...() {
              final words = RegExp('[\u0621-\u064a\u0671]');
              final n = '${v[0]}'.split(' ').where(words.hasMatch).length, start = 2000 + i * each;
              return [for (var w = 0; w < n; w++) [i + 1, w + 1, start + w * each ~/ n, start + (w + 1) * each ~/ n]];
            }(),
        ],
      },
    });
  }

  Answer _v2(String path, Map<String, String> q) {
    if (path == '/v2/translations') {
      return _json({
        'data': [
          {'id': 1947, 'name_ar': 'صحيح إنترناشونال', 'name_en': 'Saheeh International', 'language': 'en', 'language_name': 'English', 'language_name_native': 'English'},
          {'id': 136, 'name_ar': 'محمد حميد الله', 'name_en': 'Muhammad Hamidullah', 'language': 'fr', 'language_name': 'French', 'language_name_native': 'Français'},
        ],
      });
    }
    Map<String, dynamic> row(int surah, int n) {
      final v = (_quran[surah - 1]['verses'] as List)[n - 1] as List;
      return {
        'surah': surah,
        'ayah': n,
        'text': v[0],
        'page': v[1],
        'juz': v[2],
        'sajdah': false,
        if (q['translations'] != null || q['translation'] != null) 'translations': [{'id': 1947, 'text': '${v[3]}<sup foot_note="1">1</sup>'}],
        if (q['tafsirs'] != null) 'tafsirs': [{'id': 2012, 'text': '${v[3]}'}],
      };
    }

    if (path == '/v2/search') {
      final needle = q['q']!.toLowerCase();
      final hits = <Map<String, dynamic>>[];
      for (final s in _quran) {
        for (final (i, v) in (s['verses'] as List).indexed) {
          if ('${v[3]}'.toLowerCase().contains(needle) && hits.length < 8) hits.add(row(s['id'] as int, i + 1));
        }
      }
      return _json({'data': hits, 'meta': {'total': hits.length}});
    }
    final m = RegExp(r'^/v2/surahs/(\d+)/ayahs$').firstMatch(path);
    if (m == null) return _json({'error': 'unknown'}, status: 404);
    final surah = int.parse(m[1]!), count = (_quran[surah - 1]['verses'] as List).length;
    final from = int.parse(q['from'] ?? '1'), to = int.parse(q['to'] ?? '$count');
    return _json({
      'data': [for (var n = from; n <= to; n++) row(surah, n)],
      'meta': {
        if (q['translations'] != null) 'translations': [{'id': 1947, 'name_ar': 'صحيح إنترناشونال', 'name_en': 'Saheeh International', 'language': 'en', 'direction': 'ltr', 'source': {'name': 'QuranEnc.com', 'version': '1.1.2'}}],
        if (q['tafsirs'] != null) 'tafsirs': [{'id': 2012, 'name_ar': 'التفسير الميسر', 'name_en': 'Al-Muyassar', 'language': 'ar', 'direction': 'rtl', 'source': {'name': 'King Fahd Complex'}}],
      },
    });
  }
}
