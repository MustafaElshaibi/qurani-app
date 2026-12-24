import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:qurani/app.dart';
import 'package:qurani/config.dart';
import 'package:qurani/data/api.dart';
import 'package:qurani/data/audio_output.dart';
import 'package:qurani/data/cloud.dart';
import 'package:qurani/data/downloader.dart';
import 'package:qurani/data/network.dart';
import 'package:qurani/data/store.dart';
import 'package:qurani/domain/quran.dart';
import 'package:qurani/domain/sync.dart';

import 'stand_in.dart';

const config = AppConfig(mp3quran: 'http://stand.in/api/v3', timings: 'http://stand.in/v4', quranpedia: 'http://stand.in/v2', supabaseUrl: 'http://stand.in', supabaseKey: 'stand-in');

/// No answers while the network is off.
class GatedClient extends http.BaseClient {
  GatedClient(StandIn stand, this.network) : _inner = stand.client;
  final http.Client _inner;
  final Network network;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) => network.online ? _inner.send(r) : throw const SocketException('no connection');
}

/// The whole app on a pretend phone.
class Rig {
  Rig({this.lang = 'eng', Directory? folder, StandIn? stand, bool online = true, bool wifi = true, this.cloud}) : folder = folder ?? Directory.systemTemp.createTempSync('qurani'), stand = stand ?? StandIn() {
    network = Network(online: online, wifi: wifi);
    downloader = FakeDownloader(this.stand, this.folder);
    services = Services(store: Store(this.folder), api: Api(config, GatedClient(this.stand, network)), downloader: downloader, output: output, network: network, cloud: cloud, deviceLanguage: lang);
  }

  final String lang;
  final Directory folder;
  final StandIn stand;
  final FakeCloud? cloud;
  final output = FakeOutput();
  late final Network network;
  late final FakeDownloader downloader;
  late final Services services;

  /// The same phone, with the app started again.
  Rig restarted({bool online = true, bool wifi = true}) => Rig(lang: lang, folder: folder, stand: stand, online: online, wifi: wifi, cloud: cloud);

  Track track(int reciter, int surah, {int moshaf = 0}) {
    final r = services.content.reciter(lang, reciter)!;
    return Track.build(reciter: r, moshaf: r.moshafs[moshaf], surah: services.content.surah(lang, surah)!);
  }

  File fileOf(Track t) => File('${folder.path}/downloads/${t.id}.mp3');

  static Future<void> setUp() async {
    await initializeDateFormatting();
    for (final (family, files) in const [
      ('Alexandria', ['Alexandria-Regular', 'Alexandria-Medium', 'Alexandria-SemiBold', 'Alexandria-Bold']),
      ('Reem Kufi', ['ReemKufi-SemiBold']),
      ('Amiri Quran', ['AmiriQuran-Regular']),
      ('Phosphor', ['Phosphor']),
      ('PhosphorFill', ['Phosphor-Fill']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(File('assets/fonts/$f.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
      }
      await loader.load();
    }
  }
}

/// Lets time pass for real work (files) inside a test.
Future<void> settle([int turns = 6]) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 4));
  }
}

class FakeDownloader implements Downloader {
  FakeDownloader(this.stand, this.folder);
  final StandIn stand;
  final Directory folder;
  final _events = StreamController<DownloadEvent>.broadcast();
  final jobs = <String, DownloadJob>{};
  final canceled = <String>[];
  Set<String> alive = {};
  bool canPause = true, wifiOnly = true;

  /// Unless set, a test says itself when a download goes on.
  bool auto = false;

  @override
  Stream<DownloadEvent> get events => _events.stream;
  void emit(DownloadEvent e) => _events.add(e);

  /// The whole download at once, as the phone's service would do it.
  void finish(String id, {List<int>? bytes, int? total}) {
    final job = jobs[id]!;
    final a = stand.answer('GET', Uri.parse(job.url), const {}, const []);
    if (a.status != 200) return emit(DownloadFailed(id, DownloadProblem.notFound));
    final body = bytes ?? a.body;
    emit(DownloadRunning(id, progress: 0.5, total: total ?? a.body.length));
    File('${folder.path}/${job.folder}/${job.file}')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(body);
    emit(DownloadFinished(id));
  }

  @override
  Future<Set<String>> start({required bool wifiOnly}) async {
    this.wifiOnly = wifiOnly;
    return alive;
  }

  @override
  Future<void> add(List<DownloadJob> list) async {
    for (final j in list) {
      jobs[j.id] = j;
      if (auto) finish(j.id);
    }
  }

  @override
  Future<bool> pause(String id) async {
    if (canPause) emit(DownloadPaused(id));
    return canPause;
  }

  @override
  Future<bool> resume(String id) async {
    if (canPause) emit(DownloadRunning(id));
    return canPause;
  }

  @override
  Future<void> cancel(List<String> ids) async {
    canceled.addAll(ids);
    for (final id in ids) {
      emit(DownloadCanceled(id));
    }
  }

  @override
  Future<void> setWifiOnly(bool on) async => wifiOnly = on;
  @override
  void setWords(DownloadWords w) => words = w;
  DownloadWords? words;
  @override
  Future<void> askToNotify() async {}
}

class FakeOutput implements AudioOutput {
  final _states = StreamController<OutputState>.broadcast(), _breaks = StreamController<void>.broadcast(), _positions = StreamController<Duration>.broadcast();
  final opened = <String>[];
  final seeks = <int>[];

  /// Addresses that can't be opened.
  final refused = <String>{};
  bool playing = false;
  double speed = 1;
  Duration length = const Duration(milliseconds: StandIn.toneLength);

  @override
  Duration position = Duration.zero;
  @override
  Stream<OutputState> get states => _states.stream;
  @override
  Stream<void> get breaks => _breaks.stream;
  @override
  Stream<Duration> get positions => _positions.stream;

  void at(int ms) => _positions.add(position = Duration(milliseconds: ms));
  void end() => _states.add(OutputState.ended);
  void fail() => _breaks.add(null);

  @override
  Future<Duration?> open({File? file, String? url, Duration start = Duration.zero}) async {
    final what = file != null ? 'file:${file.path.split('/').last}' : url!;
    opened.add(what);
    if (refused.any(what.contains)) throw OutputException();
    position = start;
    return length;
  }

  @override
  void play() {
    playing = true;
    _states.add(OutputState.playing);
  }

  @override
  Future<void> pause() async {
    playing = false;
    _states.add(OutputState.paused);
  }

  @override
  Future<void> seek(Duration to) async {
    seeks.add(to.inMilliseconds);
    at(to.inMilliseconds);
  }

  @override
  Future<void> setSpeed(double s) async => speed = s;
  @override
  Future<void> stop() async => playing = false;
}

class FakeCloud implements Cloud {
  final _sessions = StreamController<Session?>.broadcast();
  @override
  Session? session;
  final data = <String, List<Row>>{};
  bool down = false;
  String name = 'Reader';
  String? refuse;

  void _check() {
    if (down) throw const CloudException('offline');
    if (refuse != null) throw CloudException(refuse!);
  }

  @override
  Stream<Session?> get sessions => _sessions.stream;
  void _set(Session? s) => _sessions.add(session = s);

  @override
  Future<void> signIn(String email, String password) async {
    _check();
    if (password != 'Correct-Horse1') throw const CloudException('badLogin');
    _set((userId: 'u-$email', email: email, createdAt: '2026-12-01T10:00:00Z'));
  }

  @override
  Future<bool> register(String name, String email, String password) async {
    _check();
    return false;
  }

  @override
  Future<void> sendReset(String email) async => _check();
  @override
  Future<void> changePassword(String password) async => _check();
  @override
  Future<void> signOut() async => _set(null);
  @override
  Future<void> deleteAccount() async {
    _check();
    data.clear();
    _set(null);
  }

  @override
  Future<Profile> profile() async {
    _check();
    return (name: name, avatarPath: null, avatarUrl: null);
  }

  @override
  Future<void> rename(String n) async {
    _check();
    name = n;
  }

  @override
  Future<void> changePhoto(Uint8List image, String extension, {String? replaces}) async => _check();
  @override
  Future<List<Row>> pull(String table, List<String> order) async {
    _check();
    return [for (final r in data[table] ?? const <Row>[]) {...r}];
  }

  @override
  Future<void> push(String table, List<Row> rows) async {
    _check();
    final keys = switch (table) { 'playlist_tracks' => ['playlist_id', 'track_id'], 'playlists' => ['id'], 'verse_notes' => ['verse'], 'memorization' => ['surah'], 'reading_days' => ['day'], 'khatmas' || 'user_settings' => <String>[], _ => ['track_id'] };
    final list = data[table] ??= [];
    for (final r in rows) {
      list
        ..removeWhere((x) => keys.every((k) => x[k] == r[k]))
        ..add({...r});
    }
  }

  @override
  Future<void> drop(String table, List<String> id, List<Row> rows) async {
    _check();
    data[table]?.removeWhere((x) => rows.any((r) => id.every((k) => x[k] == r[k])));
  }
}
