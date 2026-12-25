import 'dart:async';
import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/player.dart';
import '../../data/settings.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'tracks.dart';

String playerProblem(Words t, PlayerProblem? p) => t(switch (p) {
  PlayerProblem.offline => 'playOffline',
  PlayerProblem.missing => 'playMissing',
  _ => 'playError',
});

class PlayPause extends StatelessWidget {
  const PlayPause({super.key, this.size = 48});
  final double size;
  @override
  Widget build(BuildContext context) {
    final i = context.inks;
    final status = context.select<Player, PlayerStatus>((p) => p.status);
    final on = status == PlayerStatus.playing || status == PlayerStatus.loading;
    return SizedBox.square(
      dimension: size + 8,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (status == PlayerStatus.loading)
            Positioned.fill(
              child: CircularProgressIndicator(strokeWidth: 2.5, color: i.accent, value: context.calm ? 0.7 : null),
            ),
          Semantics(
            button: true,
            label: context.t(
              status == PlayerStatus.error
                  ? 'retry'
                  : on
                  ? 'pause'
                  : 'listen',
            ),
            excludeSemantics: true,
            onTap: context.read<Player>().toggle,
            child: Material(
              color: i.accent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: context.read<Player>().toggle,
                child: SizedBox.square(
                  dimension: size,
                  child: Icon(
                    status == PlayerStatus.error
                        ? Ph.arrowClockwise
                        : on
                        ? Ph.pauseFill
                        : Ph.playFill,
                    color: i.onAccent,
                    size: size * 0.45,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The small player that stays above the tabs.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});
  @override
  Widget build(BuildContext context) {
    final track = context.select<Player, Track?>((p) => p.current);
    if (track == null) return const SizedBox.shrink();
    final i = context.inks, t = context.t, player = context.read<Player>();
    final problem = context.select<Player, PlayerProblem?>((p) => p.status == PlayerStatus.error ? p.problem : null);
    final length = context.select<Player, Duration?>((p) => p.length);
    return Material(
      color: i.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder(
            valueListenable: player.position,
            builder: (_, position, _) => LinearProgressIndicator(
              minHeight: 2,
              value: length == null || length == Duration.zero ? 0 : (position.inMilliseconds / length.inMilliseconds).clamp(0, 1).toDouble(),
              backgroundColor: i.line,
              color: i.accent,
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, end: 4, top: 6, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    label: t('expand'),
                    child: InkWell(
                      key: const ValueKey('mini-player'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => openPlayer(context),
                      child: Row(
                        children: [
                          Avatar(id: track.reciterId, name: context.reciterName(track), size: 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.surahName(track), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.titleMedium),
                                Text(
                                  problem != null ? playerProblem(t, problem) : context.reciterName(track),
                                  maxLines: problem != null ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.type.bodySmall!.copyWith(color: problem != null ? i.danger : i.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const PlayPause(size: 42),
                RoundButton(icon: Ph.x, size: 18, label: t('stop'), color: i.muted, onPressed: player.close),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> openPlayer(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  showDragHandle: false,
  backgroundColor: context.inks.ground,
  shape: const RoundedRectangleBorder(),
  constraints: const BoxConstraints(maxWidth: double.infinity),
  // A sheet that isn't as tall as the screen has no use for the space of the status bar, so Flutter
  // takes it out for all of them. This one reaches the top and needs it back.
  builder: (context) => MediaQuery.fromView(view: View.of(context), child: const FullPlayer()),
);

class FullPlayer extends StatelessWidget {
  const FullPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final track = context.select<Player, Track?>((p) => p.current);
    if (track == null) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height && size.height < 560; // a phone on its side
    final i = context.inks, t = context.t;
    final (status, problem, fromDevice, loop) = context.select<Player, (PlayerStatus, PlayerProblem?, bool, LoopState?)>((p) => (p.status, p.problem, p.fromDevice, p.loop));
    void close() => Navigator.pop(context);
    void go(String to) {
      final router = GoRouter.of(context);
      close();
      router.push(to);
    }

    final ring = min(size.width * 0.8, size.height * (wide ? 0.62 : 0.40)).clamp(140.0, 420.0);
    final picture = StarRing(
      turning: status == PlayerStatus.playing,
      size: ring,
      child: Avatar(id: track.reciterId, name: context.reciterName(track), size: ring * 0.62),
    );
    final names = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => go('/surah/${track.surah}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(context.surahName(track), textAlign: TextAlign.center, style: context.type.displaySmall),
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => go('/reciter/${track.reciterId}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              context.reciterName(track),
              textAlign: TextAlign.center,
              style: context.type.bodyLarge!.copyWith(color: i.muted),
            ),
          ),
        ),
        if (status == PlayerStatus.error)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              playerProblem(t, problem),
              textAlign: TextAlign.center,
              style: context.type.bodyMedium!.copyWith(color: i.danger),
            ),
          )
        else if (loop != null)
          Text(
            t('repeating', {'v': loop.verse, 'a': loop.pass, 'b': loop.each, 'c': loop.round, 'd': loop.rounds}),
            textAlign: TextAlign.center,
            style: context.type.bodySmall!.copyWith(color: i.teal),
          )
        else if (fromDevice)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Ph.checkCircleFill, size: 16, color: i.teal),
              const SizedBox(width: 6),
              Flexible(
                child: Text(t('playingOffline'), style: context.type.bodySmall!.copyWith(color: i.teal)),
              ),
            ],
          ),
      ],
    );
    final below = Column(mainAxisSize: MainAxisSize.min, children: const [SeekBar(), SizedBox(height: 8), Controls()]);

    final theme = Theme.of(context).brightness;
    return AnnotatedRegion(
      value: overlay(theme, bottom: theme),
      child: SizedBox(
        height: size.height,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    RoundButton(icon: Ph.caretDown, label: t('collapse'), onPressed: close),
                    const Spacer(),
                    const SpeedAndSleepButton(),
                    DownloadButton(track),
                    FavoriteButton(track),
                    TrackMenuButton(track, beforeOpen: close),
                  ],
                ),
              ),
              Expanded(
                child: ContentWidth(
                  width: wide ? 900 : 460,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: wide
                      ? Row(
                          children: [
                            picture,
                            const SizedBox(width: 16),
                            Expanded(
                              child: Center(
                                child: SingleChildScrollView(child: Column(children: [names, const SizedBox(height: 8), below])),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            Expanded(
                              child: Center(
                                child: SingleChildScrollView(child: Column(children: [picture, const SizedBox(height: 20), names])),
                              ),
                            ),
                            below,
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SeekBar extends StatefulWidget {
  const SeekBar({super.key});
  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _dragged; // where the finger is, before it lets go

  @override
  Widget build(BuildContext context) {
    final t = context.t, player = context.read<Player>();
    final length = context.select<Player, Duration?>((p) => p.length);
    final max = (length?.inMilliseconds ?? 0).toDouble();
    final time = context.type.labelMedium!.copyWith(color: context.inks.muted, fontFeatures: const [FontFeature.tabularFigures()]);
    return ValueListenableBuilder(
      valueListenable: player.position,
      builder: (context, position, _) {
        final now = (_dragged ?? position.inMilliseconds.toDouble()).clamp(0, max <= 0 ? 1 : max).toDouble();
        return Column(
          children: [
            Slider(
              value: now,
              max: max <= 0 ? 1 : max,
              semanticFormatterCallback: (v) => t.digits(formatTime(v / 1000)),
              onChanged: max <= 0 ? null : (v) => setState(() => _dragged = v),
              onChangeEnd: (v) {
                player.seek(Duration(milliseconds: v.round()));
                setState(() => _dragged = null);
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(t.digits(formatTime(max <= 0 ? position.inSeconds : now / 1000)), style: time),
                  Text(length == null ? '' : t.digits(formatTime(length.inSeconds)), style: time),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class Controls extends StatelessWidget {
  const Controls({super.key});
  @override
  Widget build(BuildContext context) {
    final i = context.inks, t = context.t, player = context.read<Player>();
    final (shuffle, repeat) = context.select<Player, (bool, Repeat)>((p) => (p.shuffle, p.repeat));
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        RoundButton(icon: Ph.shuffle, label: t('shuffle'), selected: shuffle, color: shuffle ? i.accent : i.muted, onPressed: player.toggleShuffle),
        RoundButton(icon: Ph.skipBackFill, label: t('previous'), size: 26, onPressed: player.previous),
        const PlayPause(size: 68),
        RoundButton(icon: Ph.skipForwardFill, label: t('next'), size: 26, onPressed: player.next),
        RoundButton(
          icon: repeat == Repeat.surah ? Ph.repeatOnce : Ph.repeat,
          label: t(switch (repeat) {
            Repeat.none => 'repeatNone',
            Repeat.playlist => 'repeatPlaylist',
            Repeat.surah => 'repeatSurah',
          }),
          selected: repeat != Repeat.none,
          color: repeat == Repeat.none ? i.muted : i.accent,
          onPressed: player.cycleRepeat,
        ),
      ],
    );
  }
}

class SpeedAndSleepButton extends StatelessWidget {
  const SpeedAndSleepButton({super.key});
  @override
  Widget build(BuildContext context) {
    final sleeping = context.select<Player, bool>((p) => p.sleepAt != null || p.sleepAtEnd);
    final rate = context.select<Settings, double>((s) => s.rate);
    return RoundButton(
      icon: sleeping ? Ph.moonStars : Ph.speedometer,
      label: context.t('speedAndSleep'),
      color: sleeping || rate != 1 ? context.inks.accent : context.inks.muted,
      onPressed: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _SpeedAndSleep()),
    );
  }
}

/// "1×", "1.25×"
String speedLabel(Words t, double rate) => '${t.digits(rate == rate.roundToDouble() ? '${rate.round()}' : '$rate')}×';

class _SpeedAndSleep extends StatefulWidget {
  const _SpeedAndSleep();
  @override
  State<_SpeedAndSleep> createState() => _SpeedAndSleepState();
}

class _SpeedAndSleepState extends State<_SpeedAndSleep> {
  static int? _picked; // minutes last chosen, to show which one is running
  late final Timer _tick = Timer.periodic(const Duration(seconds: 10), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _tick; // starts it
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, player = context.watch<Player>(), settings = context.watch<Settings>();
    final left = player.sleepAt?.difference(DateTime.now()).inSeconds;
    Widget title(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(s, style: context.type.titleLarge),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title(t('speed')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in speeds) ChoicePill(label: speedLabel(t, r), selected: settings.rate == r, onTap: () => settings.set({'rate': r})),
            ],
          ),
          const SizedBox(height: 24),
          title(t('sleepTimer')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoicePill(label: t('off'), selected: player.sleepAt == null && !player.sleepAtEnd, onTap: () => player.setSleep(null)),
              for (final m in [15, 30, 45, 60])
                ChoicePill(
                  label: t('minutes', {'n': m}),
                  selected: player.sleepAt != null && _picked == m,
                  onTap: () {
                    _picked = m;
                    player.setSleep(Duration(minutes: m));
                  },
                ),
              ChoicePill(label: t('endOfSurah'), selected: player.sleepAtEnd, onTap: () => player.setSleep(null, atEnd: true)),
            ],
          ),
          if (left != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(t('stopsIn', {'n': max(1, (left / 60).ceil())}), style: context.type.bodySmall!.copyWith(color: context.inks.muted)),
            ),
        ],
      ),
    );
  }
}
