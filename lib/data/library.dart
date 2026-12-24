import 'package:flutter/foundation.dart';

import '../domain/quran.dart';
import '../domain/study.dart';
import '../domain/sync.dart';
import 'store.dart';

/// The moment as the website writes it: "2026-12-24T10:00:00.000Z".
String isoNow([DateTime? at]) {
  final t = (at ?? DateTime.now()).toUtc();
  return DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch, isUtc: true).toIso8601String();
}

String _iso(Object? at) => isoNow(at is num ? DateTime.fromMillisecondsSinceEpoch(at.toInt()) : DateTime.tryParse('$at') ?? DateTime.fromMillisecondsSinceEpoch(0));

class SavedTrack {
  const SavedTrack(this.track, this.savedAt);
  final Track track;
  final String savedAt;
}

class Playlist {
  const Playlist({required this.id, required this.name, required this.createdAt, required this.tracks});
  final String id;
  final String name;
  final String createdAt;
  final List<Track> tracks;
  Playlist copyWith({String? name, List<Track>? tracks}) => Playlist(id: id, name: name ?? this.name, createdAt: createdAt, tracks: tracks ?? this.tracks);
}

class Heard {
  const Heard(this.track, this.seconds, this.at);
  final Track track;
  final int seconds;
  final String at;
}

typedef Note = ({String note, String at});
typedef Memorized = ({String verses, int level, String dueOn});

/// What a listener keeps: favorites, libraries, what they heard, saved verses, what they know by
/// heart and the reading plan. It is held as the same rows the account keeps, on the device first.
class Library extends ChangeNotifier {
  Library(this._store, this._accountSettings) {
    if (_store.read(_file) case final Map saved) {
      for (final t in tables) {
        _rows[t.name] = {for (final e in ((saved[t.name] as Map?) ?? const {}).entries) '${e.key}': (e.value as Map).cast<String, dynamic>()};
      }
    }
  }

  static const _file = 'state/library.json';
  static const _historySize = 60;

  final Store _store;
  final Map<String, dynamic> Function() _accountSettings;
  final _rows = <String, Rows>{for (final t in tables) t.name: {}};

  Rows _t(String name) => _rows[name]!;

  void _changed() {
    _store.write(_file, _rows);
    notifyListeners();
  }

  // Favorites and libraries -----------------------------------------------------------------------------

  List<SavedTrack> get favorites => [for (final r in _sorted('favorites', 'added_at')) SavedTrack(Track(_map(r['track'])), '${r['added_at']}')];
  bool isFavorite(Track t) => _t('favorites').containsKey(t.id);
  void toggleFavorite(Track t) {
    if (_t('favorites').remove(t.id) == null) _t('favorites')[t.id] = {'track_id': t.id, 'track': t.json, 'added_at': isoNow()};
    _changed();
  }

  List<Playlist> get playlists => [
    for (final p in _sorted('playlists', 'created_at'))
      Playlist(
        id: '${p['id']}',
        name: '${p['name']}',
        createdAt: '${p['created_at']}',
        tracks: [for (final r in _sorted('playlist_tracks', 'position')) if (r['playlist_id'] == p['id']) Track(_map(r['track']))],
      ),
  ];
  Playlist? playlist(String id) => playlists.where((p) => p.id == id).firstOrNull;

  String createPlaylist(String name, [Track? track]) {
    final id = 'lib-${DateTime.now().millisecondsSinceEpoch}';
    _t('playlists')[id] = {'id': id, 'name': _short(name), 'created_at': isoNow()};
    if (track != null) _putInPlaylist(id, track);
    _changed();
    return id;
  }

  void renamePlaylist(String id, String name) {
    if (name.trim().isEmpty || !_t('playlists').containsKey(id)) return;
    _t('playlists')[id] = {..._t('playlists')[id]!, 'name': _short(name)};
    _changed();
  }

  void deletePlaylist(String id) {
    _t('playlists').remove(id);
    _t('playlist_tracks').removeWhere((_, r) => r['playlist_id'] == id);
    _changed();
  }

  void toggleInPlaylist(String id, Track track) {
    if (_t('playlist_tracks').remove('$id|${track.id}') == null) _putInPlaylist(id, track);
    _changed();
  }

  void _putInPlaylist(String id, Track track) {
    final last = _t('playlist_tracks').values.where((r) => r['playlist_id'] == id).fold(-1, (n, r) => (r['position'] as num) > n ? (r['position'] as num).toInt() : n);
    _t('playlist_tracks')['$id|${track.id}'] = {'playlist_id': id, 'track_id': track.id, 'track': track.json, 'position': last + 1};
  }

  String _short(String name) {
    final n = name.trim();
    return n.length > 60 ? n.substring(0, 60) : n;
  }

  // Listening ---------------------------------------------------------------------------------------------

  List<Heard> get history => [
    for (final r in _sorted('listening', 'heard_at').reversed) Heard(Track(_map(r['track'])), (r['seconds'] as num).toInt(), '${r['heard_at']}'),
  ];
  int placeIn(Track t) => (_t('listening')[t.id]?['seconds'] as num? ?? 0).toInt();

  void heard(Track t, int seconds) {
    _t('listening')[t.id] = {'track_id': t.id, 'track': t.json, 'seconds': seconds < 0 ? 0 : seconds, 'heard_at': isoNow()};
    if (_t('listening').length > _historySize) {
      for (final h in history.skip(_historySize)) {
        _t('listening').remove(h.track.id);
      }
    }
    _changed();
  }

  void clearHistory() {
    _t('listening').clear();
    _changed();
  }

  // Study ---------------------------------------------------------------------------------------------------

  Map<String, Note> get notes => {for (final e in _t('verse_notes').entries) e.key: (note: '${e.value['note']}', at: '${e.value['created_at']}')};
  Note? noteOn(String verse) => _t('verse_notes')[verse] == null ? null : notes[verse];

  void saveVerse(String verse, String note) {
    final text = note.trim();
    _t('verse_notes')[verse] = {
      'verse': verse,
      'note': text.length > 2000 ? text.substring(0, 2000) : text,
      'created_at': _t('verse_notes')[verse]?['created_at'] ?? isoNow(),
    };
    _changed();
  }

  void removeVerse(String verse) {
    _t('verse_notes').remove(verse);
    _changed();
  }

  Map<int, Memorized> get memorized => {
    for (final e in _t('memorization').entries) int.parse(e.key): (verses: '${e.value['verses']}', level: (e.value['level'] as num).toInt(), dueOn: '${e.value['due_on']}'),
  };
  String knownIn(int surah) => '${_t('memorization')['$surah']?['verses'] ?? ''}';
  int get versesKnown => _t('memorization').values.fold(0, (n, r) => n + countVerses('${r['verses']}'));

  void memorize(int surah, int from, int to) {
    final now = _t('memorization')['$surah'];
    final review = nextReview(0, false, dayOf());
    final due = now == null ? review.dueOn : (review.dueOn.compareTo('${now['due_on']}') < 0 ? review.dueOn : '${now['due_on']}');
    _t('memorization')['$surah'] = {'surah': surah, 'verses': addRange(now?['verses'] as String?, from, to), 'level': now?['level'] ?? review.level, 'due_on': due};
    _changed();
  }

  void forget(int surah, int from, int to) {
    final now = _t('memorization')['$surah'];
    if (now == null) return;
    final verses = removeRange('${now['verses']}', from, to);
    if (verses.isEmpty) {
      _t('memorization').remove('$surah');
    } else {
      _t('memorization')['$surah'] = {...now, 'verses': verses};
    }
    _changed();
  }

  void reviewed(int surah, bool remembered) {
    final now = _t('memorization')['$surah'];
    if (now == null) return;
    final next = nextReview((now['level'] as num).toInt(), remembered, dayOf());
    _t('memorization')['$surah'] = {...now, 'level': next.level, 'due_on': next.dueOn};
    _changed();
  }

  Khatma? get khatma => _t('khatmas')['mine'] == null ? null : Khatma.fromJson(_t('khatmas')['mine']!);
  Map<String, int> get days => {for (final r in _t('reading_days').values) '${r['day']}': (r['pages'] as num).toInt()};
  KhatmaToday? get plan => switch (khatma) { null => null, final k => khatmaToday(k, days[dayOf()] ?? 0, dayOf()) };

  void startKhatma(int days, {int page = 0}) {
    _t('khatmas')['mine'] = Khatma(startedOn: dayOf(), days: days, page: page, completed: khatma?.completed ?? 0).toJson();
    _changed();
  }

  /// Reading on adds to today's count. Going back only corrects the place.
  void moveKhatma(int to) {
    final k = khatma;
    if (k == null) return;
    final page = to.clamp(0, totalPages);
    final today = dayOf();
    final count = ((days[today] ?? 0) + page - k.page).clamp(0, 2000);
    if (count > 0) {
      _t('reading_days')[today] = {'day': today, 'pages': count};
    } else {
      _t('reading_days').remove(today);
    }
    var completed = k.completed;
    if (page >= totalPages && k.page < totalPages) completed++;
    if (page < totalPages && k.page >= totalPages && completed > 0) completed--;
    _t('khatmas')['mine'] = k.copyWith(page: page, completed: completed).toJson();
    _changed();
  }

  void endKhatma() {
    _t('khatmas').clear();
    _changed();
  }

  // For the account ---------------------------------------------------------------------------------------------

  /// Everything as the account's rows, table by table.
  Map<String, Rows> snapshot() => {
    for (final t in tables) t.name: {for (final e in _t(t.name).entries) e.key: {...e.value}},
    'user_settings': {'mine': {'data': _accountSettings()}},
  };

  void replace(Map<String, Rows> rows) {
    for (final t in tables) {
      if (t.name != 'user_settings') _rows[t.name] = {...rows[t.name] ?? const {}};
    }
    _changed();
  }

  /// After signing out: what belongs to the account leaves the device.
  void clearAll() => replace(const {});

  List<Row> _sorted(String table, String field) => _t(table).values.toList()..sort((a, b) => Comparable.compare(a[field] as Comparable, b[field] as Comparable));
}

Map<String, dynamic> _map(Object? v) => ((v as Map?) ?? const {}).cast<String, dynamic>();

Join _later(String field) => (mine, theirs) => '${mine[field]}'.compareTo('${theirs[field]}') > 0 ? mine : theirs;

class TableRule {
  const TableRule(this.name, this.key, this.id, {this.fromRemote, this.join});
  final String name;
  final String Function(Row) key;

  /// The columns that name a row, besides whose it is.
  final List<String> id;
  final Row Function(Row)? fromRemote;
  final Join? join;
}

/// How each table of the account is keyed and settled, as in the website's src/lib/rows.js. The
/// order matters: a library is saved before the tracks in it.
final tables = <TableRule>[
  TableRule('favorites', (r) => '${r['track_id']}', ['track_id'], fromRemote: (r) => {...r, 'added_at': _iso(r['added_at'])}),
  TableRule('playlists', (r) => '${r['id']}', ['id'], fromRemote: (r) => {...r, 'created_at': _iso(r['created_at'])}),
  TableRule('playlist_tracks', (r) => '${r['playlist_id']}|${r['track_id']}', ['playlist_id', 'track_id']),
  TableRule('listening', (r) => '${r['track_id']}', ['track_id'], fromRemote: (r) => {...r, 'heard_at': _iso(r['heard_at'])}, join: _later('heard_at')),
  TableRule(
    'verse_notes',
    (r) => '${r['verse']}',
    ['verse'],
    fromRemote: (r) => {...r, 'created_at': _iso(r['created_at'])},
    join: (mine, theirs) => '${mine['note']}'.length > '${theirs['note']}'.length ? mine : theirs,
  ),
  TableRule(
    'memorization',
    (r) => '${r['surah']}',
    ['surah'],
    join: (mine, theirs) => {..._later('due_on')(mine, theirs), 'verses': joinRanges('${mine['verses']}', '${theirs['verses']}')},
  ),
  TableRule('khatmas', (_) => 'mine', [], join: _later('started_on')),
  TableRule('reading_days', (r) => '${r['day']}', ['day'], join: (mine, theirs) => (mine['pages'] as num) > (theirs['pages'] as num) ? mine : theirs),
  TableRule('user_settings', (_) => 'mine', []),
];
