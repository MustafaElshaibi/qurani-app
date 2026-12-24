import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

enum OutputState { loading, playing, paused, ended }

/// The recording couldn't be opened, or stopped arriving.
class OutputException implements Exception {}

/// Something else was opened before this one was ready.
class OutputReplaced implements Exception {}

/// The one thing that makes sound. [Player] decides what plays; this only does it.
abstract interface class AudioOutput {
  Stream<OutputState> get states;

  /// The recording broke off while it was playing.
  Stream<void> get breaks;
  Stream<Duration> get positions;
  Duration get position;

  /// Opens a file or an address and answers how long it is.
  Future<Duration?> open({File? file, String? url, Duration start});
  void play();
  Future<void> pause();
  Future<void> seek(Duration to);
  Future<void> setSpeed(double speed);
  Future<void> stop();
}

class DeviceAudio implements AudioOutput {
  DeviceAudio() {
    AudioSession.instance.then((s) => s.configure(const AudioSessionConfiguration.speech())).ignore();
  }

  final _player = AudioPlayer();

  @override
  late final states = _player.playerStateStream
      .map(
        (s) => switch (s.processingState) {
          ProcessingState.completed => OutputState.ended,
          ProcessingState.ready => s.playing ? OutputState.playing : OutputState.paused,
          ProcessingState.loading || ProcessingState.buffering => s.playing ? OutputState.loading : OutputState.paused,
          ProcessingState.idle => OutputState.paused,
        },
      )
      .distinct()
      .asBroadcastStream();

  @override
  Stream<void> get breaks => _player.errorStream;

  // Often enough for the marked word to keep up with the voice.
  @override
  late final positions = _player.createPositionStream(minPeriod: const Duration(milliseconds: 60), maxPeriod: const Duration(milliseconds: 60)).asBroadcastStream();

  @override
  Duration get position => _player.position;

  @override
  Future<Duration?> open({File? file, String? url, Duration start = Duration.zero}) async {
    try {
      return await _player.setAudioSource(
        file != null ? AudioSource.file(file.path) : AudioSource.uri(Uri.parse(url!)),
        initialPosition: start > Duration.zero ? start : null,
      );
    } on PlayerInterruptedException {
      throw OutputReplaced();
    } on Exception {
      throw OutputException();
    }
  }

  @override
  void play() => _player.play().ignore(); // its future only ends with the recording

  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> seek(Duration to) => _player.seek(to);
  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);
  @override
  Future<void> stop() => _player.stop();
}

typedef NowPlaying = ({String id, String title, String artist, Duration? length, Uri? picture});

/// What the lock screen, the notification, headphones and the car show and ask for.
class MediaControls extends BaseAudioHandler with SeekHandler {
  void Function()? onPlay, onPause, onNext, onPrevious, onStop;
  void Function(Duration)? onSeek;

  NowPlaying? _now;

  static Future<MediaControls> start(String channelName) => AudioService.init(
    builder: MediaControls.new,
    config: AudioServiceConfig(
      androidNotificationChannelId: 'com.elshaibi.qurani.listening',
      androidNotificationChannelName: channelName,
      androidNotificationIcon: 'drawable/ic_notification',
      androidNotificationOngoing: true,
    ),
  );

  void show(NowPlaying? now, {required bool playing, required bool loading, required Duration position, required double speed}) {
    // The picture is loaded again with every media item, so only a new one is passed on.
    final isNew = now != _now;
    _now = now;
    if (now == null) {
      mediaItem.add(null);
      playbackState.add(PlaybackState());
      return;
    }
    if (isNew) mediaItem.add(MediaItem(id: now.id, title: now.title, artist: now.artist, album: 'Qurani', duration: now.length, artUri: now.picture));
    playbackState.add(
      PlaybackState(
        controls: [MediaControl.skipToPrevious, playing ? MediaControl.pause : MediaControl.play, MediaControl.skipToNext],
        systemActions: const {MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: loading ? AudioProcessingState.buffering : AudioProcessingState.ready,
        playing: playing,
        updatePosition: position,
        speed: speed,
      ),
    );
  }

  @override
  Future<void> play() async => onPlay?.call();
  @override
  Future<void> pause() async => onPause?.call();
  @override
  Future<void> skipToNext() async => onNext?.call();
  @override
  Future<void> skipToPrevious() async => onPrevious?.call();
  @override
  Future<void> seek(Duration position) async => onSeek?.call(position);
  @override
  Future<void> stop() async {
    onStop?.call();
    await super.stop();
  }
}
