import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../domain/quran.dart';
import 'content.dart';
import 'downloader.dart';
import 'network.dart';
import 'settings.dart';
import 'store.dart';

enum DownloadStatus { waiting, running, paused, done, failed, missing }

@immutable
class Download {
  const Download({required this.track, required this.status, required this.addedAt, this.progress = 0, this.size, this.problem, this.fromSpare = false});

  final Track track;
  final DownloadStatus status;
  final int addedAt;

  /// From 0 to 1.
  final double progress;

  /// In bytes. For a finished download this is the size the file must have.
  final int? size;
  final DownloadProblem? problem;
  final bool fromSpare;

  bool get active => status == DownloadStatus.waiting || status == DownloadStatus.running;

  Download copyWith({DownloadStatus? status, double? progress, int? size, DownloadProblem? problem, bool? fromSpare}) => Download(
    track: track,
    status: status ?? this.status,
    addedAt: addedAt,
    progress: progress ?? this.progress,
    size: size ?? this.size,
    problem: problem,
    fromSpare: fromSpare ?? this.fromSpare,
  );

  Map<String, dynamic> toJson() => {'track': track.json, 'status': status.name, 'addedAt': addedAt, 'size': size, 'problem': problem?.name, 'fromSpare': fromSpare};

  static Download fromJson(Map<String, dynamic> j) => Download(
    track: Track((j['track'] as Map).cast()),
    status: DownloadStatus.values.asNameMap()[j['status']] ?? DownloadStatus.failed,
    addedAt: (j['addedAt'] as num? ?? 0).toInt(),
    size: (j['size'] as num?)?.toInt(),
    problem: DownloadProblem.values.asNameMap()[j['problem']],
    fromSpare: j['fromSpare'] == true,
  );
}

/// The recordings kept on this device. A recording counts as downloaded only when its file is
/// there, has every byte the server announced, and is sound rather than an error page.
class Downloads extends ChangeNotifier {
  Downloads({required this.store, required this.downloader, required this.content, required this.settings, required this.network});

  static const _folder = 'downloads';
  static const _index = '$_folder/index.json';

  final Store store;
  final Downloader downloader;
  final Content content;
  final Settings settings;
  final Network network;

  final _items = <String, Download>{};
  StreamSubscription<DownloadEvent>? _events;
  Future<void> _work = Future.value();

  Download? of(Track t) => _items[t.id];
  List<Download> get all => _items.values.toList()..sort((a, b) => b.addedAt - a.addedAt);
  List<Track> get ready => _ready ??= [for (final d in _items.values) if (d.status == DownloadStatus.done) d.track];
  List<Track>? _ready;

  /// The surahs with at least one recording here, and the reciters of what is here.
  Set<int> get readySurahs => _readySurahs ??= {for (final t in ready) t.surah};
  Set<int>? _readySurahs;
  Set<int> get readyReciters => {for (final t in ready) t.reciterId};

  @override
  void notifyListeners() {
    _soon?.cancel();
    _soon = null;
    _forget();
    super.notifyListeners();
  }

  void _forget() {
    _ready = null;
    _readySurahs = null;
  }

  Timer? _soon;

  /// Three downloads at once report many times a second; the screens need to hear it only now and then.
  void _notifySoon() {
    _forget();
    _soon ??= Timer(const Duration(milliseconds: 300), notifyListeners);
  }

  bool isReady(Track t) => _items[t.id]?.status == DownloadStatus.done;
  int get bytes => _items.values.where((d) => d.status == DownloadStatus.done).fold(0, (n, d) => n + (d.size ?? 0));

  /// Downloads stand still until there is Wi-Fi.
  bool get heldForWifi => settings.wifiOnly && !network.wifi && _items.values.any((d) => d.active);

  String _name(Track t) => '${t.id.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_')}.mp3';
  File _file(Track t) => store.file('$_folder/${_name(t)}');

  /// Reads the list. Quick, so the app can show it at once.
  void open() {
    if (store.read(_index) case final List saved) {
      for (final j in saved.whereType<Map<dynamic, dynamic>>()) {
        final d = Download.fromJson(j.cast());
        _items[d.track.id] = d;
      }
    }
    _checkFiles();
  }

  /// Files can go: cleaned up by the phone's owner or lost in a move to a new phone.
  void _checkFiles() {
    for (final d in _items.values.toList()) {
      if (d.status != DownloadStatus.done && d.status != DownloadStatus.missing) continue;
      final there = _isWhole(_file(d.track), d.size);
      if (there != (d.status == DownloadStatus.done)) _items[d.track.id] = d.copyWith(status: there ? DownloadStatus.done : DownloadStatus.missing, size: d.size);
    }
  }

  bool _isWhole(File f, int? size) {
    try {
      final length = f.lengthSync();
      return length > 0 && (size == null || length == size);
    } on FileSystemException {
      return false;
    }
  }

  /// Picks up what was under way when the app closed.
  Future<void> start() async {
    _events = downloader.events.listen(_onEvent);
    settings.addListener(_onSettings);
    _wifiOnly = settings.wifiOnly;
    final Set<String> alive;
    try {
      alive = await downloader.start(wifiOnly: settings.wifiOnly);
    } on Exception {
      return;
    }
    await _work; // what finished while the app was closed
    final lost = <Download>[];
    for (final d in _items.values.toList()) {
      if (!d.active || alive.contains(d.track.id)) continue;
      // A file only gets its name once it is complete, so one that is there has arrived.
      final file = _file(d.track);
      if (_isWhole(file, d.size) && await _isSound(file)) {
        _put(d.copyWith(status: DownloadStatus.done, progress: 1, size: file.lengthSync()));
      } else {
        lost.add(d);
      }
    }
    if (lost.isNotEmpty) await _enqueue(lost);
  }

  bool _wifiOnly = true;
  void _onSettings() {
    if (settings.wifiOnly == _wifiOnly) return;
    _wifiOnly = settings.wifiOnly;
    unawaited(downloader.setWifiOnly(_wifiOnly));
    notifyListeners();
  }

  /// Events are handled one after another, because finishing one takes a look at the disk.
  void _onEvent(DownloadEvent e) => _work = _work.then((_) => _handle(e)).catchError((Object _) {});

  Future<void> _handle(DownloadEvent e) async {
    final d = _items[e.id];
    if (d == null || d.status == DownloadStatus.done) return;
    switch (e) {
      case DownloadWaiting():
        _put(d.copyWith(status: DownloadStatus.waiting));
      case DownloadRunning(:final progress, :final total):
        final started = d.status != DownloadStatus.running || (d.size == null && total != null);
        _put(d.copyWith(status: DownloadStatus.running, progress: progress ?? d.progress, size: total), save: started);
      case DownloadPaused():
        _put(d.copyWith(status: DownloadStatus.paused));
      case DownloadFinished():
        final file = _file(d.track);
        if (_isWhole(file, d.size) && await _isSound(file)) {
          _put(d.copyWith(status: DownloadStatus.done, progress: 1, size: file.lengthSync()));
          unawaited(content.keepFor(d.track, content.offered(settings.reading, arabic: settings.isArabic)).then((_) => _notifySoon()));
        } else {
          await _delete(file);
          await _failed(d, DownloadProblem.other);
        }
      case DownloadCanceled():
        break; // whoever canceled it has already said what comes next
      case DownloadFailed(:final problem):
        await _failed(d, problem);
    }
  }

  /// A hotel's or café's sign-in page also arrives as "200 OK". An MP3 begins with its tag or a frame.
  static Future<bool> _isSound(File f) async {
    final reader = await f.open();
    try {
      final head = await reader.read(3);
      if (head.length < 3) return false;
      return (head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33) || (head[0] == 0xff && head[1] & 0xe0 == 0xe0);
    } finally {
      await reader.close();
    }
  }

  Future<void> _failed(Download d, DownloadProblem problem) async {
    // The recording is on a second server too.
    if (!d.fromSpare && (problem == DownloadProblem.notFound || problem == DownloadProblem.other) && network.online) {
      final url = await content.api.spareAddress(d.track);
      if (_items[d.track.id] == null) return; // taken off the list meanwhile
      if (url != null && url != d.track.url) {
        _put(d.copyWith(status: DownloadStatus.waiting, progress: 0, fromSpare: true));
        await downloader.add([_job(d.track, url)]);
        return;
      }
    }
    _put(d.copyWith(status: DownloadStatus.failed, problem: problem));
  }

  void _put(Download d, {bool save = true}) {
    _items[d.track.id] = d;
    if (save) unawaited(_save());
    _notifySoon();
  }

  /// A whole reciter changes this list hundreds of times, so changes that come while it is being
  /// written go into one more write.
  Future<void> _save() {
    _unsaved = true;
    return _saving ??= () async {
      while (_unsaved) {
        _unsaved = false;
        await store.write(_index, [for (final d in _items.values) d.toJson()]);
      }
      _saving = null;
    }();
  }

  bool _unsaved = false;
  Future<void>? _saving;

  DownloadJob _job(Track t, String url) => (id: t.id, url: url, folder: _folder, file: _name(t), title: t.name);

  Future<void> _enqueue(List<Download> list) async {
    await downloader.add([for (final d in list) _job(d.track, d.track.url)]);
  }

  // What people do -----------------------------------------------------------------------------------

  bool _asked = false;

  Future<void> add(List<Track> tracks) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = [
      for (final (i, t) in tracks.indexed)
        if (!(_items[t.id]?.active ?? false) && !isReady(t)) Download(track: t, status: DownloadStatus.waiting, addedAt: now + tracks.length - i),
    ];
    if (list.isEmpty) return;
    for (final d in list) {
      _items[d.track.id] = d;
    }
    unawaited(_save());
    notifyListeners();
    if (!_asked) {
      _asked = true;
      // Without a yes the downloads still run, only quietly.
      await downloader.askToNotify().catchError((Object _) {});
    }
    await _enqueue([for (final d in list) if (_items.containsKey(d.track.id)) d]);
  }

  Future<void> pause(Track t) async {
    final d = _items[t.id];
    if (d == null || !d.active) return;
    if (await downloader.pause(t.id)) return; // the event changes the state
    // Not begun, or the server can't continue half-way: stop, and start afresh on "resume".
    await downloader.cancel([t.id]);
    await _work;
    final now = _items[t.id];
    if (now != null && now.status != DownloadStatus.done) _put(now.copyWith(status: DownloadStatus.paused, progress: 0));
  }

  Future<void> resume(Track t) async {
    final d = _items[t.id];
    if (d == null || d.active || d.status == DownloadStatus.done) return;
    final wasPaused = d.status == DownloadStatus.paused || d.status == DownloadStatus.failed;
    _put(d.copyWith(status: DownloadStatus.waiting));
    notifyListeners(); // the button answers at once
    if (wasPaused && await downloader.resume(t.id)) return;
    _put(d.copyWith(status: DownloadStatus.waiting, progress: 0, fromSpare: false));
    await _enqueue([d]);
  }

  Future<void> pauseAll() async {
    for (final d in all.where((d) => d.active).toList()) {
      await pause(d.track);
    }
  }

  Future<void> resumeAll() async {
    for (final d in all.reversed.where((d) => !d.active && d.status != DownloadStatus.done).toList()) {
      await resume(d.track);
    }
  }

  Future<void> remove(List<Track> tracks) async {
    final gone = [for (final t in tracks) if (_items.remove(t.id) != null) t];
    notifyListeners();
    await downloader.cancel([for (final t in gone) t.id]);
    for (final t in gone) {
      await _delete(_file(t));
    }
    await _save();
  }

  Future<void> _delete(File f) async {
    try {
      if (f.existsSync()) await f.delete();
    } on FileSystemException {
      // It will be written over next time.
    }
  }

  /// The recording on this device, checked at the moment it is needed.
  File? fileFor(Track t) {
    final d = _items[t.id];
    if (d == null || d.status != DownloadStatus.done) return null;
    final f = _file(t);
    if (_isWhole(f, d.size)) return f;
    _put(d.copyWith(status: DownloadStatus.missing));
    return null;
  }

  /// About how much room [tracks] will take, judged by one recording and the pages of the rest.
  Future<int?> estimate(List<Track> tracks, List<Surah> surahs) async {
    final need = tracks.where((t) => !isReady(t)).toList();
    if (need.isEmpty || surahs.isEmpty) return 0;
    int pages(Track t) => t.surah <= surahs.length ? surahs[t.surah - 1].pages : 1;
    final sample = need.reduce((a, b) => pages(a) >= pages(b) ? a : b);
    final size = await content.api.sizeOf(sample.url);
    return size == null ? null : need.fold<int>(0, (n, t) => n + pages(t)) * size ~/ pages(sample);
  }

  @override
  void dispose() {
    _soon?.cancel();
    _events?.cancel();
    settings.removeListener(_onSettings);
    super.dispose();
  }
}
