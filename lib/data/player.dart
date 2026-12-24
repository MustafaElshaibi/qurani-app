import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/quran.dart';
import 'audio_output.dart';
import 'content.dart';
import 'downloads.dart';
import 'library.dart';
import 'network.dart';
import 'settings.dart';

enum PlayerStatus { idle, loading, playing, paused, error }

/// Why nothing plays.
enum PlayerProblem { offline, missing, failed }

/// How long the silence after a repeated verse is: none, a few seconds, or as long as the verse.
sealed class Silence {
  const Silence();
}

class SilenceFor extends Silence {
  const SilenceFor(this.seconds);
  final int seconds;
}

class SilenceLikeVerse extends Silence {
  const SilenceLikeVerse();
}

typedef LoopState = ({String track, int verse, int pass, int each, int round, int rounds});

/// Decides what plays. A recording on the device is always used before one from the internet.
class Player extends ChangeNotifier {
  Player({required this.output, required this.downloads, required this.content, required this.library, required this.settings, required this.network, this.controls}) {
    _rate = settings.rate;
    _subs = [
      output.states.listen(_onState),
      output.breaks.listen((_) => _onBreak()),
      output.positions.listen(_onPosition),
    ];
    settings.addListener(_onSettings);
    network.addListener(_onNetwork);
    unawaited(output.setSpeed(_rate));
    controls
      ?..onPlay = (() {
        if (!isActive) toggle();
      })
      ..onPause = (() {
        if (isActive) toggle();
      })
      ..onNext = next
      ..onPrevious = previous
      ..onSeek = seek
      ..onStop = close;
  }

  final AudioOutput output;
  final MediaControls? controls;
  final Downloads downloads;
  final Content content;
  final Library library;
  final Settings settings;
  final Network network;
  late final List<StreamSubscription<Object?>> _subs;

  Track? current;
  List<Track> _queue = const [];
  List<Track> _inOrder = const [];
  PlayerStatus status = PlayerStatus.idle;
  PlayerProblem? problem;
  Duration? length;
  Repeat repeat = Repeat.none;
  bool shuffle = false;

  /// Changes many times a second, so it is listened to on its own.
  final position = ValueNotifier(Duration.zero);

  /// Whether what plays now comes from the device.
  bool fromDevice = false;

  double _rate = 1;
  int _turn = 0; // which "open" is the latest, so an older one that ends late changes nothing
  bool _open = false;
  int _breaks = 0;
  int _savedAt = 0;

  bool get isActive => status == PlayerStatus.playing || status == PlayerStatus.loading;
  bool isCurrent(Track? t) => t != null && current?.id == t.id;
  bool get hasNext => _nextTrack(next: true) != null;

  // Opening ------------------------------------------------------------------------------------------------

  /// Plays [track]. Pass [queue] when it starts a new list, [startAt] to skip the saved place.
  Future<void> play(Track track, {List<Track>? queue, Duration? startAt}) async {
    _savePlace();
    stopRepeating();
    current = track;
    if (queue != null) {
      _inOrder = queue;
      _queue = shuffle ? shuffled(queue, track) : queue;
    }
    _breaks = 0;
    await _start(startAt ?? Duration(seconds: library.placeIn(track)));
  }

  Future<void> _start(Duration from) async {
    final track = current!;
    final turn = ++_turn;
    bool stale() => turn != _turn;
    status = PlayerStatus.loading;
    problem = null;
    length = null;
    _open = false;
    position.value = from;
    _changed();

    Future<bool> open({bool file = false, String? url}) async {
      final kept = file ? downloads.fileFor(track) : null;
      if (file && kept == null) return false;
      try {
        length = await output.open(file: kept, url: url, start: from);
        if (stale()) return true;
        // The saved place can be the very end of the recording: then begin again.
        if (length != null && from >= length! - const Duration(seconds: 2)) await output.seek(Duration.zero);
        fromDevice = file;
        _open = true;
        output.play();
        _changed();
        return true;
      } on OutputReplaced {
        return true;
      } on OutputException {
        return stale();
      }
    }

    final wasKept = downloads.of(track)?.status == DownloadStatus.done;
    if (await open(file: true)) return;
    if (!network.online) return _fail(turn, wasKept || downloads.of(track)?.status == DownloadStatus.missing ? PlayerProblem.missing : PlayerProblem.offline);
    if (await open(url: track.url) || stale()) return;
    if (await open(url: track.url) || stale()) return;
    // The first address failed twice: the same recording is on another server.
    final spare = await content.api.spareAddress(track);
    if (stale()) return;
    if (spare != null && spare != track.url && await open(url: spare)) return;
    _fail(turn, network.online ? PlayerProblem.failed : PlayerProblem.offline);
  }

  void _fail(int turn, PlayerProblem why) {
    if (turn != _turn) return;
    stopRepeating();
    status = PlayerStatus.error;
    problem = why;
    _wentQuiet = DateTime.now();
    _changed();
  }

  /// The connection went in the middle: try again from the same place, then say so.
  void _onBreak() {
    if (!_open || current == null) return;
    _open = false;
    if (++_breaks > 2) return _fail(_turn, network.online ? PlayerProblem.failed : PlayerProblem.offline);
    unawaited(_start(position.value));
  }

  static const _patience = Duration(minutes: 10);
  DateTime? _wentQuiet;

  /// The connection is back: carry on, unless it has been so long that it would startle someone.
  void _onNetwork() {
    if (!network.online || status != PlayerStatus.error || problem != PlayerProblem.offline || _wentQuiet == null) return;
    if (DateTime.now().difference(_wentQuiet!) < _patience) toggle();
  }

  void _onState(OutputState s) {
    if (current == null || !_open) return;
    switch (s) {
      case OutputState.loading:
        status = PlayerStatus.loading;
      case OutputState.playing:
        status = PlayerStatus.playing;
      case OutputState.paused:
        if (_loopWaiting) return;
        status = PlayerStatus.paused;
        _savePlace();
      case OutputState.ended:
        _onEnded();
        return;
    }
    _changed();
  }

  void _onPosition(Duration p) {
    if (!_open || current == null || p == position.value) return;
    position.value = p;
    if (status == PlayerStatus.playing && p > Duration.zero) _breaks = 0;
    if ((p.inSeconds - _savedAt).abs() >= 15) _savePlace();
  }

  void _onEnded() {
    if (_loop != null) return; // the last verse of a surah is being repeated
    final track = current!;
    library.heard(track, 0);
    if (sleepAtEnd) {
      setSleep(null);
      _rest();
    } else if (repeat == Repeat.surah) {
      output.seek(Duration.zero);
      output.play();
    } else if (settings.autoplay && _nextTrack() != null) {
      unawaited(play(_nextTrack()!, startAt: Duration.zero));
    } else {
      _rest();
    }
  }

  /// At the end, ready to be played again from the start.
  void _rest() {
    unawaited(output.pause());
    unawaited(output.seek(Duration.zero));
    position.value = Duration.zero;
    status = PlayerStatus.paused;
    _changed();
  }

  void _savePlace() {
    final track = current;
    if (track == null || !_open) return;
    final seconds = position.value.inSeconds;
    _savedAt = seconds;
    final finished = length != null && seconds >= length!.inSeconds - 2;
    library.heard(track, finished ? 0 : seconds);
  }

  /// The app is being put away.
  void savePlace() => _savePlace();

  void _onSettings() {
    if (settings.rate == _rate) return;
    _rate = settings.rate;
    unawaited(output.setSpeed(_rate));
    _changed();
  }

  // Buttons --------------------------------------------------------------------------------------------------

  void toggle() {
    if (current == null) return;
    if (status == PlayerStatus.error) {
      _breaks = 0;
      unawaited(_start(position.value));
    } else if (isActive) {
      _loopPause?.cancel();
      status = PlayerStatus.paused; // also in the silence between two verses, or while still opening
      if (!_open) {
        _turn++;
        unawaited(output.stop());
      } else {
        unawaited(output.pause());
      }
      _changed();
    } else if (!_open) {
      unawaited(_start(position.value));
    } else {
      status = PlayerStatus.loading;
      if (_loopWaiting) _resumeLoop();
      output.play();
      _changed();
    }
  }

  void pause() {
    if (isActive) toggle();
  }

  void seek(Duration to) {
    stopRepeating();
    final max = length;
    final p = to < Duration.zero ? Duration.zero : (max != null && to > max ? max : to);
    position.value = p;
    if (_open) unawaited(output.seek(p));
    _show();
  }

  bool _canPlay(Track t) => network.online || downloads.isReady(t);

  Track? _nextTrack({bool next = false}) => nextPlayable(_queue, current?.id, next && repeat == Repeat.surah ? Repeat.none : repeat, _canPlay);

  void next() {
    final track = _nextTrack(next: true);
    if (track != null) unawaited(play(track));
  }

  void previous() {
    final track = nextPlayable(_queue.reversed.toList(), current?.id, Repeat.none, _canPlay);
    if (position.value > const Duration(seconds: 3) || track == null) {
      seek(Duration.zero);
    } else {
      unawaited(play(track));
    }
  }

  void cycleRepeat() {
    repeat = Repeat.values[(repeat.index + 1) % Repeat.values.length];
    notifyListeners();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    _queue = shuffle ? shuffled(_inOrder, current) : _inOrder;
    notifyListeners();
  }

  void close() {
    _savePlace();
    stopRepeating();
    setSleep(null);
    _turn++;
    _open = false;
    current = null;
    _queue = _inOrder = const [];
    status = PlayerStatus.idle;
    length = null;
    position.value = Duration.zero;
    unawaited(output.stop());
    _changed();
  }

  // Sleep ------------------------------------------------------------------------------------------------------

  DateTime? sleepAt;
  bool sleepAtEnd = false;
  Timer? _sleep;

  void setSleep(Duration? after, {bool atEnd = false}) {
    _sleep?.cancel();
    sleepAtEnd = atEnd;
    sleepAt = after == null ? null : DateTime.now().add(after);
    if (after != null) {
      _sleep = Timer(after, () {
        setSleep(null);
        pause();
      });
    }
    notifyListeners();
  }

  // Repeating verses ---------------------------------------------------------------------------------------------

  ({List<VerseTime> segments, int each, int rounds, Silence silence})? _loop;
  LoopPlace _at = (index: 0, pass: 1, round: 1);
  LoopState? loop;
  Timer? _loopCheck, _loopPause;
  bool _loopWaiting = false; // in the silence after a verse
  bool _arrived = false;

  /// Repeats verses one after another: each [each] times, then the whole passage [rounds] times.
  Future<void> repeatVerses(Track track, List<VerseTime> segments, {required int each, required int rounds, required Silence silence}) async {
    if (segments.isEmpty) return;
    if (!isCurrent(track) || status == PlayerStatus.error || !_open) {
      await play(track, queue: [track], startAt: Duration(milliseconds: segments.first.start));
      if (!_open || !isCurrent(track)) return;
    } else {
      stopRepeating();
    }
    _loop = (segments: segments, each: each, rounds: rounds, silence: silence);
    _at = (index: 0, pass: 1, round: 1);
    _enterVerse();
    output.play();
    // The player's own ticks are too few to stop between two verses.
    _loopCheck = Timer.periodic(const Duration(milliseconds: 30), (_) => _checkLoop());
  }

  VerseTime get _verse => _loop!.segments[_at.index];

  void _enterVerse() {
    _arrived = false;
    unawaited(output.seek(Duration(milliseconds: _verse.start)));
    loop = (track: current!.id, verse: _verse.verse, pass: _at.pass, each: _loop!.each, round: _at.round, rounds: _loop!.rounds);
    notifyListeners();
  }

  void _checkLoop() {
    if (_loop == null || _loopWaiting || !_open) return;
    final ms = output.position.inMilliseconds;
    // Until the jump to this verse has landed, the clock still shows the place before it.
    if (!_arrived) _arrived = ms >= _verse.start - 300 && ms < _verse.end;
    final atEnd = length != null && ms >= length!.inMilliseconds - 60;
    if (!_arrived || (ms < _verse.end - 30 && !atEnd)) return;
    final spoken = _verse.end - _verse.start;
    final next = nextStep(_at, count: _loop!.segments.length, each: _loop!.each, rounds: _loop!.rounds);
    if (next == null) {
      stopRepeating();
      unawaited(output.pause());
      return;
    }
    _at = next;
    final wait = switch (_loop!.silence) {
      SilenceFor(:final seconds) => Duration(seconds: seconds),
      SilenceLikeVerse() => Duration(milliseconds: (spoken / _rate).round()),
    };
    if (wait == Duration.zero) {
      _enterVerse();
      output.play();
      return;
    }
    _loopWaiting = true;
    unawaited(output.pause());
    _loopPause = Timer(wait, () {
      _resumeLoop();
      output.play();
    });
  }

  void _resumeLoop() {
    _loopPause?.cancel();
    if (!_loopWaiting) return;
    _loopWaiting = false;
    _enterVerse();
  }

  void stopRepeating() {
    _loopCheck?.cancel();
    _loopPause?.cancel();
    if (_loop == null) return;
    _loop = null;
    loop = null;
    final silent = _loopWaiting;
    _loopWaiting = false;
    if (silent && status == PlayerStatus.playing) status = PlayerStatus.paused;
    notifyListeners();
  }

  // Lock screen -----------------------------------------------------------------------------------------------------

  void _changed() {
    notifyListeners();
    _show();
  }

  void _show() {
    final track = current;
    final photo = track == null ? null : content.photoOf(track.reciterId);
    final picture = photo == null ? null : content.photoFile(photo);
    controls?.show(
      track == null
          ? null
          : (
              id: track.id,
              title: content.surah(settings.lang, track.surah)?.name ?? track.name,
              artist: content.reciter(settings.lang, track.reciterId)?.name ?? track.reciterName,
              length: length,
              picture: (picture ?? (content.store.has('content/logo.png') ? content.store.file('content/logo.png') : null))?.uri,
            ),
      playing: isActive || _loopWaiting,
      loading: status == PlayerStatus.loading,
      position: position.value,
      speed: _rate,
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    settings.removeListener(_onSettings);
    network.removeListener(_onNetwork);
    _sleep?.cancel();
    _loopCheck?.cancel();
    _loopPause?.cancel();
    position.dispose();
    super.dispose();
  }
}
