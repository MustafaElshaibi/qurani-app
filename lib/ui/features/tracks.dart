import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/content.dart';
import '../../data/downloader.dart';
import '../../data/downloads.dart';
import '../../data/library.dart';
import '../../data/network.dart';
import '../../data/player.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

/// Names in the language of the interface, whichever language the track was saved in.
extension TrackNames on BuildContext {
  String surahName(Track t) {
    final lang = this.t.lang;
    return select<Content, String>((c) => c.surah(lang, t.surah)?.name ?? t.name);
  }

  String reciterName(Track t) {
    final lang = this.t.lang;
    return select<Content, String>((c) => c.reciter(lang, t.reciterId)?.name ?? t.reciterName);
  }
}

/// Every surah of one recitation, in order.
List<Track> tracksOf(Content content, String lang, Reciter reciter, Moshaf moshaf) => [
  for (final id in moshaf.surahs)
    if (content.surah(lang, id) case final Surah s) Track.build(reciter: reciter, moshaf: moshaf, surah: s),
];

/// The whole recitation a track belongs to, so that "next" goes on to the next surah.
List<Track> queueAround(Content content, String lang, Track track) {
  final reciter = content.reciter(lang, track.reciterId);
  final moshaf = reciter?.moshafs.where((m) => m.id == track.moshafId).firstOrNull ?? (track.moshafId == null ? reciter?.moshafs.firstOrNull : null);
  final all = reciter == null || moshaf == null ? const <Track>[] : tracksOf(content, lang, reciter, moshaf);
  return all.contains(track) ? all : [track];
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton(this.track, {super.key, this.color});
  final Track track;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final on = context.select<Library, bool>((l) => l.isFavorite(track));
    return RoundButton(
      icon: on ? Ph.heartFill : Ph.heart,
      label: context.t(on ? 'removeFavorite' : 'addFavorite'),
      color: on ? context.inks.danger : color ?? context.inks.muted,
      selected: on,
      onPressed: () => context.read<Library>().toggleFavorite(track),
    );
  }
}

/// What a download is doing, in words.
String downloadLine(Words t, Download d, {required bool wifiWait, required bool online}) => switch (d.status) {
  DownloadStatus.waiting => t(wifiWait ? 'waitingWifi' : online ? 'waiting' : 'waitingNetwork'),
  DownloadStatus.running => d.size == null ? t('percent', {'p': (d.progress * 100).floor()}) : t('percentOf', {'p': (d.progress * 100).floor(), 'size': t.size(d.size!)}),
  DownloadStatus.paused => d.progress > 0 ? t('pausedAt', {'p': (d.progress * 100).floor()}) : t('pausedShort'),
  DownloadStatus.done => d.size == null ? t('downloaded') : t.size(d.size!),
  DownloadStatus.failed => t('problem_${(d.problem ?? DownloadProblem.other).name}'),
  DownloadStatus.missing => t('problem_missing'),
};

/// Starts, pauses, continues or removes the download of one recording, whichever fits now.
class DownloadButton extends StatelessWidget {
  const DownloadButton(this.track, {super.key, this.color});
  final Track track;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final d = context.select<Downloads, Download?>((x) => x.of(track));
    final i = context.inks, t = context.t;
    final name = {'name': context.surahName(track)};
    final downloads = context.read<Downloads>();
    final muted = color ?? i.muted;
    switch (d?.status) {
      case null:
        return RoundButton(icon: Ph.downloadSimple, label: t('downloadSurah', name), color: muted, onPressed: () => downloads.add([track]));
      case DownloadStatus.waiting || DownloadStatus.running:
        final running = d!.status == DownloadStatus.running;
        return Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.square(
              dimension: 30,
              child: CircularProgressIndicator(
                value: running ? d.progress : 0,
                strokeWidth: 2.5,
                color: i.teal,
                backgroundColor: i.line,
                semanticsLabel: t('downloading'),
              ),
            ),
            RoundButton(icon: running ? Ph.pauseFill : Ph.hourglass, size: 13, label: t('pauseDownload', name), color: color ?? i.teal, onPressed: () => downloads.pause(track)),
          ],
        );
      case DownloadStatus.paused:
        return RoundButton(icon: Ph.cloudArrowDown, label: t('resumeDownload', name), color: i.teal, onPressed: () => downloads.resume(track));
      case DownloadStatus.done:
        return RoundButton(icon: Ph.checkCircleFill, label: t('downloadedMark', name), color: i.teal, onPressed: () => askRemove(context, [track]));
      case DownloadStatus.failed || DownloadStatus.missing:
        return RoundButton(
          icon: Ph.warningCircle,
          label: t('resumeDownload', name),
          color: i.danger,
          onPressed: () {
            toast(context, downloadLine(context.words, d!, wifiWait: false, online: context.read<Network>().online));
            downloads.resume(track);
          },
        );
    }
  }
}

Future<void> askRemove(BuildContext context, List<Track> tracks, {bool everything = false}) async {
  final t = context.words, downloads = context.read<Downloads>(), content = context.read<Content>();
  final bytes = tracks.fold(0, (n, x) => n + (downloads.isReady(x) ? downloads.of(x)!.size ?? 0 : 0));
  final title = everything
      ? t('removeAllAsk')
      : tracks.length == 1
      ? t('removeDownloadAsk', {'name': content.surah(t.lang, tracks.first.surah)?.name ?? tracks.first.name})
      : t('removeReciterAsk', {'n': tracks.length});
  if (await confirm(context, title: title, body: t('removeBody', {'size': t.size(bytes)}), action: t('remove'), danger: true)) await downloads.remove(tracks);
}

/// Asks before bringing many surahs at once, with an idea of how much room they need.
Future<void> askDownloadAll(BuildContext context, List<Track> tracks, String reciter) async {
  final t = context.words, downloads = context.read<Downloads>(), content = context.read<Content>();
  final need = tracks.where((x) => !downloads.isReady(x) && !(downloads.of(x)?.active ?? false)).toList();
  if (need.isEmpty) return;
  final size = await downloads.estimate(need, content.surahs(t.lang));
  if (!context.mounted) return;
  final ok = await confirm(
    context,
    title: t('downloadAllAsk', {'n': need.length}),
    body: size == null || size == 0 ? t('downloadAllBodyPlain', {'name': reciter}) : t('downloadAllBody', {'name': reciter, 'size': t.size(size)}),
    action: t('download'),
  );
  if (ok) await downloads.add(need);
}

/// Three bars that move while a recitation plays.
class Bars extends StatefulWidget {
  const Bars({super.key, required this.color});
  final Color color;
  @override
  State<Bars> createState() => _BarsState();
}

class _BarsState extends State<Bars> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.calm ? _move.stop() : _move.repeat(reverse: true);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _move,
    builder: (_, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final base in [0.4, 0.9, 0.6])
          Container(
            width: 3,
            height: 6 + 12 * ((base + _move.value) % 1),
            margin: const EdgeInsets.symmetric(horizontal: 1.2),
            decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2)),
          ),
      ],
    ),
  );
}

/// One recitation in a list. [lead] is what stands before the text: a photo or a number.
class TrackRow extends StatelessWidget {
  const TrackRow({super.key, required this.track, required this.queue, required this.title, required this.subtitle, required this.lead, this.showFavorite = true});
  final Track track;
  final List<Track> queue;
  final String title;
  final String subtitle;
  final Widget lead;
  final bool showFavorite;

  @override
  Widget build(BuildContext context) {
    final i = context.inks, t = context.t;
    final (current, active) = context.select<Player, (bool, bool)>((p) => (p.isCurrent(track), p.isCurrent(track) && p.isActive));
    final silent = context.select<Network, bool>((n) => !n.online) && context.select<Downloads, bool>((d) => !d.isReady(track));
    return Opacity(
      opacity: silent && !current ? 0.55 : 1,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: t(active ? 'pauseName' : 'play', {'name': t.join([title, subtitle])}),
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  final player = context.read<Player>();
                  current ? player.toggle() : player.play(track, queue: queue);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      SizedBox.square(
                        dimension: 48,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            lead,
                            if (current)
                              Container(
                                decoration: BoxDecoration(color: i.accent, shape: BoxShape.circle),
                                alignment: Alignment.center,
                                child: active ? Bars(color: i.onAccent) : Icon(Ph.playFill, color: i.onAccent, size: 20),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.titleMedium!.copyWith(color: current ? i.accent : null)),
                            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.bodySmall!.copyWith(color: i.muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (showFavorite) FavoriteButton(track),
          DownloadButton(track),
          TrackMenuButton(track),
        ],
      ),
    );
  }
}

class TrackMenuButton extends StatelessWidget {
  const TrackMenuButton(this.track, {super.key, this.color, this.beforeOpen});
  final Track track;
  final Color? color;

  /// Runs before a page opens from the menu, to close the player that lies over it.
  final VoidCallback? beforeOpen;
  @override
  Widget build(BuildContext context) => RoundButton(
    icon: Ph.dotsThree,
    label: context.t('more', {'name': context.surahName(track)}),
    color: color ?? context.inks.muted,
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TrackMenu(track, beforeOpen),
    ),
  );
}

class _TrackMenu extends StatelessWidget {
  const _TrackMenu(this.track, this.beforeOpen);
  final Track track;
  final VoidCallback? beforeOpen;

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks;
    final playlists = context.watch<Library>().playlists;
    final d = context.select<Downloads, Download?>((x) => x.of(track));
    final downloads = context.read<Downloads>();
    final favorite = context.select<Library, bool>((l) => l.isFavorite(track));

    Widget row(IconData icon, String label, VoidCallback onTap, {Color? color, Widget? trailing}) => ListTile(
      leading: Icon(icon, color: color ?? i.teal),
      title: Text(label, style: context.type.bodyLarge),
      trailing: trailing,
      minTileHeight: 52,
      onTap: onTap,
    );
    void go(String to) {
      final router = GoRouter.of(context);
      Navigator.pop(context);
      beforeOpen?.call();
      router.push(to);
    }

    final (icon, label, act) = switch (d?.status) {
      null => (Ph.downloadSimple, t('download'), () => downloads.add([track])),
      DownloadStatus.waiting || DownloadStatus.running => (Ph.pause, t('pauseDownload', {'name': context.surahName(track)}), () => downloads.pause(track)),
      DownloadStatus.done => (Ph.trash, t('removeDownload'), null),
      _ => (Ph.cloudArrowDown, t('resumeDownload', {'name': context.surahName(track)}), () => downloads.resume(track)),
    };

    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: 12 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.surahName(track), style: context.type.titleLarge),
                Text(t.join([context.reciterName(track), track.moshafName]), style: context.type.bodySmall!.copyWith(color: i.muted)),
              ],
            ),
          ),
          row(icon, label, () async {
            if (act == null) {
              await askRemove(context, [track]);
              if (context.mounted) Navigator.pop(context);
            } else {
              act();
              Navigator.pop(context);
            }
          }),
          row(favorite ? Ph.heartFill : Ph.heart, t(favorite ? 'removeFavorite' : 'addFavorite'), () => context.read<Library>().toggleFavorite(track)),
          row(Ph.bookOpen, t('openSurah'), () => go('/surah/${track.surah}')),
          row(Ph.user, t('openReciter'), () => go('/reciter/${track.reciterId}')),
          const Divider(height: 16),
          Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 0), child: Text(t('addToLibrary'), style: context.type.bodySmall!.copyWith(color: i.muted))),
          for (final p in playlists)
            CheckboxListTile(
              value: p.tracks.contains(track),
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: i.accent,
              checkColor: i.onAccent,
              title: Text(p.name, style: context.type.bodyLarge),
              onChanged: (_) => context.read<Library>().toggleInPlaylist(p.id, track),
            ),
          row(Ph.plus, t('newLibrary'), () async {
            final name = await askName(context, title: t('newLibrary'), action: t('create'));
            if (name != null && context.mounted) context.read<Library>().createPlaylist(name, track);
          }),
        ],
      ),
    );
  }
}
